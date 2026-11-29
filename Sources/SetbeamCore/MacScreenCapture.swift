import AppKit
import ScreenCaptureKit
import VideoToolbox
import Darwin
import os

public struct MacDisplay: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let width: Int
    public let height: Int
    public let frameRate: Int

    public static func identity(_ display: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(display)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
    public static func connected() -> [MacDisplay] {
        // AppKit display metadata belongs to the main thread, including runtime retries.
        guard Thread.isMainThread else { return DispatchQueue.main.sync { connected() } }
        return NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            let display = CGDirectDisplayID(number.uint32Value)
            guard let id = identity(display), let mode = CGDisplayCopyDisplayMode(display) else { return nil }
            return MacDisplay(id: id, name: screen.localizedName.isEmpty ? "Display" : screen.localizedName, width: mode.pixelWidth, height: mode.pixelHeight,
                              frameRate: max(1, min(60, Int((mode.refreshRate > 0 ? mode.refreshRate : 60).rounded()))))
        }
    }
    public static func resolve(_ id: String, in displays: [MacDisplay]) throws -> MacDisplay {
        guard let display = displays.first(where: { $0.id.caseInsensitiveCompare(id) == .orderedSame }) else {
            throw SetbeamError.unavailable("Reconnect the selected display. Setbeam will wait for that same display.")
        }
        return display
    }
    public static func dimensions(width: Int, height: Int) -> (Int, Int) {
        let scale = min(1, min(3840.0 / Double(width), 2160.0 / Double(height)))
        return (max(2, Int(Double(width) * scale) / 2 * 2), max(2, Int(Double(height) * scale) / 2 * 2))
    }
}

/// The pipe and encoder use fixed dimensions and cadence for one capture.
struct ScreenDisplayMode: Equatable {
    let modeID: Int32
    let width: Int
    let height: Int
    let refreshRate: Double
    let rotation: Double

    static func current(_ id: CGDirectDisplayID, uuid: String) -> Self? {
        guard CGDisplayIsActive(id) != 0, MacDisplay.identity(id)?.caseInsensitiveCompare(uuid) == .orderedSame,
              let mode = CGDisplayCopyDisplayMode(id) else { return nil }
        return Self(modeID: mode.ioDisplayModeID, width: mode.pixelWidth, height: mode.pixelHeight,
                    refreshRate: mode.refreshRate, rotation: CGDisplayRotation(id))
    }

    var frameRate: Int {
        max(1, min(60, Int((refreshRate > 0 ? refreshRate : 60).rounded())))
    }
}

/// Owned by the runtime across source replacements. A replacement waits for the
/// previous stream's startup and stop to finish before opening ScreenCaptureKit.
final class ScreenCaptureRetirement: Sendable {
    private let tail = OSAllocatedUnfairLock(initialState: Task<Void, Never>?.none)

    func enqueue(_ retire: @escaping @Sendable () async -> Void) {
        tail.withLock { task in
            let previous = task
            task = Task.detached {
                await previous?.value
                await retire()
            }
        }
    }

    func wait() async {
        let task = tail.withLock { $0 }
        await task?.value
    }
}

enum ScreenFrameUpdate: Equatable {
    case replace, retain, clear, stop

    init(status: Int?, hasImage: Bool) {
        switch status.flatMap(SCFrameStatus.init(rawValue:)) {
        case .idle: self = .retain
        case .complete where hasImage: self = .replace
        case .stopped: self = .stop
        default: self = .clear
        }
    }
}

enum ScreenCaptureTimerSchedule: Equatable {
    case burst, deadline(Double)
}

struct ScreenFrameCadence {
    static let adaptationEnabled = ProcessInfo.processInfo.environment["SETBEAM_FIXED_SCREEN_CADENCE"] != "1"
    let frameInterval: Double
    private let updateBurst: Double
    private var recentChangeUntil = -Double.infinity
    private(set) var nextAttempt = 0.0
    private var lastSubmission = -Double.infinity

    init(frameRate: Int = 30) {
        frameInterval = 1 / Double(frameRate)
        updateBurst = max(0.25, 2.5 * frameInterval)
    }

    static func adapts(fps: Int) -> Bool {
        adaptationEnabled && fps > 2
    }

    mutating func pictureChanged(at time: Double) {
        // A short run at the configured rate lets the raw H.264 parser release
        // the changed access unit promptly when it sees the next one.
        recentChangeUntil = time + updateBurst
    }

    private var stillDeadline: Double { max(nextAttempt, lastSubmission + 0.5) }

    func shouldSubmit(at time: Double, fixed: Bool) -> Bool {
        fixed || time < recentChangeUntil || time >= stillDeadline
    }

    func timerSchedule(at time: Double, hasPicture: Bool, fixed: Bool, displayCheck: Double?) -> ScreenCaptureTimerSchedule {
        if hasPicture, fixed || time < recentChangeUntil { return .burst }
        return .deadline(min(hasPicture ? stillDeadline : .infinity, displayCheck ?? .infinity))
    }

    mutating func attempted(at time: Double, submitted: Bool) {
        nextAttempt = time + frameInterval
        if submitted { lastSubmission = time }
    }
}

/// ScreenCaptureKit can return complete, full-damage frames for an unchanged window.
/// Compare the visible NV12 bytes because row padding is outside the picture.
enum ScreenPixels {
    static func equal(_ previous: CVPixelBuffer, _ current: CVPixelBuffer) -> Bool {
        let nv12 = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        guard CVPixelBufferGetPixelFormatType(previous) == nv12, CVPixelBufferGetPixelFormatType(current) == nv12,
              CVPixelBufferGetWidth(previous) == CVPixelBufferGetWidth(current),
              CVPixelBufferGetHeight(previous) == CVPixelBufferGetHeight(current),
              CVPixelBufferGetPlaneCount(previous) == 2, CVPixelBufferGetPlaneCount(current) == 2 else { return false }
        guard CVPixelBufferLockBaseAddress(previous, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(previous, .readOnly) }
        guard CVPixelBufferLockBaseAddress(current, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(current, .readOnly) }

        for plane in 0..<2 {
            guard let before = CVPixelBufferGetBaseAddressOfPlane(previous, plane),
                  let after = CVPixelBufferGetBaseAddressOfPlane(current, plane) else { return false }
            let rowBytes = CVPixelBufferGetWidthOfPlane(current, plane) * (plane + 1)
            let rows = CVPixelBufferGetHeightOfPlane(current, plane)
            let beforeStride = CVPixelBufferGetBytesPerRowOfPlane(previous, plane)
            let afterStride = CVPixelBufferGetBytesPerRowOfPlane(current, plane)
            if beforeStride == rowBytes, afterStride == rowBytes {
                guard memcmp(before, after, rowBytes * rows) == 0 else { return false }
            } else {
                for row in 0..<rows {
                    guard memcmp(before + row * beforeStride, after + row * afterStride, rowBytes) == 0 else { return false }
                }
            }
        }
        return true
    }
}

/// One app-attributed capture of a display or a single window. All native windows read the relay, never another SCStream.
public final class MacScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.setbeam.screen")
    private let queueKey = DispatchSpecificKey<Void>()
    private let retirement: ScreenCaptureRetirement
    private let directPreview: DirectScreenPreview?
    let previewGeneration: UUID?
    private var stream: SCStream?
    private var startup: Task<Void, Error>?
    private var retired = false
    private var failure: String?
    private var displayMode: ScreenDisplayMode?
    private var nextDisplayCheck = 0.0
    private var encoder: ScreenEncoder?
    private var writer: VideoPipeWriter?
    private var pixel: CVPixelBuffer?
    private var capturePTS = CMTime.invalid, captureDuration = CMTime.invalid
    private var previewFormat: (width: Int, height: Int, frameRate: Int)?
    private var cadence = ScreenFrameCadence()
    private var adaptiveCadence = false
    private var timer: DispatchSourceTimer?
    private var timerSchedule: ScreenCaptureTimerSchedule?
    private var active = false
    private var cursorSource: PresenterCursorSource?
    private var cursorHighlightEnabled = false
    private var cursorFrame: PresenterCursorFrame?
    private var highlightedPixel: CVPixelBuffer?
    private var cursorCompositor: PresenterCursorHighlight?
    private var encoderTick: UInt64 = 0
    private var windowValidation: (tick: UInt64, frame: PresenterCursorFrame, pixel: CVPixelBuffer, pts: CMTime, duration: CMTime)?

    public override convenience init() { self.init(retirement: ScreenCaptureRetirement()) }

    init(retirement: ScreenCaptureRetirement, directPreview: DirectScreenPreview? = nil) {
        self.retirement = retirement
        self.directPreview = directPreview
        previewGeneration = directPreview.map { _ in UUID() }
        super.init()
        queue.setSpecific(key: queueKey, value: ())
    }

    var lastError: String? { queue.sync { failure } }

    public static func requestPermission() -> Bool { CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() }

    public func start(displayUUID: String, output: FileHandle, frameRate: VideoFrameRate = .source,
                      expectedFramesPerSecond: Int? = nil) async throws {
        try prepareOutput(output)
        await retirement.wait()
        try Task.checkCancellation()
        guard CGPreflightScreenCaptureAccess() else { throw SetbeamError.unavailable("Allow Setbeam in Screen Recording, then retry.") }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first(where: { MacDisplay.identity($0.displayID)?.caseInsensitiveCompare(displayUUID) == .orderedSame }) else {
            throw SetbeamError.unavailable("Reconnect the selected display. Setbeam will wait for that same display.")
        }
        let excluded = content.applications.filter { $0.processID == getpid() || $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        guard !excluded.isEmpty else {
            throw SetbeamError.unavailable("Setbeam could not exclude its own windows. Keep its main window open and retry.")
        }
        let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])
        guard let mode = ScreenDisplayMode.current(display.displayID, uuid: displayUUID) else {
            throw SetbeamError.unavailable("Reconnect the selected display. Setbeam will wait for that same display.")
        }
        let fps = frameRate.captureRate(for: mode.frameRate)
        if let expectedFramesPerSecond, fps != expectedFramesPerSecond {
            throw SetbeamError.unavailable("The selected display changed its refresh rate. Setbeam will reconnect.")
        }
        let (width, height) = MacDisplay.dimensions(width: mode.width, height: mode.height)
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = true
        try await begin(filter: filter, configuration: configuration, width: width, height: height,
                        fps: fps,
                        cursorSource: .display(display.displayID, uuid: displayUUID, excluded: Set(excluded.map(\.processID))),
                        displayMode: mode)
    }

    /// Captures only the exact window, wherever it moves, never the desktop around it. Its pixel
    /// size at start sets the stream size; a later resize is fitted inside without cropping.
    public func start(window identity: MacWindowIdentity, output: FileHandle, frameRate: VideoFrameRate = .source) async throws {
        try prepareOutput(output)
        await retirement.wait()
        try Task.checkCancellation()
        guard CGPreflightScreenCaptureAccess() else { throw SetbeamError.unavailable("Allow Setbeam in Screen Recording, then retry.") }
        // Setbeam's own windows would mirror themselves; the chooser never lists them.
        guard identity.processID != getpid() else { throw SetbeamError.invalidSource("Choose another application's window.") }
        try MacWindowLocator.require(identity)
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        // Re-check after the await: the owner must still be the same process.
        try MacWindowLocator.require(identity)
        guard let window = content.windows.first(where: { $0.windowID == identity.windowID && $0.owningApplication?.processID == identity.processID }) else {
            throw SetbeamError.unavailable(MacWindowLocator.closedMessage)
        }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(max(1, filter.pointPixelScale))
        let (width, height) = MacDisplay.dimensions(width: max(2, Int((filter.contentRect.width * scale).rounded())),
                                                    height: max(2, Int((filter.contentRect.height * scale).rounded())))
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = true
        configuration.scalesToFit = true; configuration.preservesAspectRatio = true
        configuration.captureResolution = .best
        configuration.ignoreShadowsSingleWindow = true; configuration.ignoreGlobalClipSingleWindow = true
        try await begin(filter: filter, configuration: configuration, width: width, height: height,
                        fps: frameRate.captureRate(for: MacWindow.nativeFrameRate),
                        cursorSource: .window(identity))
    }

    func setPresenterCursorHighlight(_ enabled: Bool) {
        queue.sync {
            cursorHighlightEnabled = enabled
            cadence.pictureChanged(at: ProcessInfo.processInfo.systemUptime)
            clearCursorFrame()
            windowValidation = nil
            if !enabled { cursorCompositor = nil }
            scheduleAdaptiveTimer()
        }
    }

    private func clearCursorFrame() {
        cursorFrame = nil
        highlightedPixel = nil
    }

    private func prepareOutput(_ output: FileHandle) throws {
        try queue.sync {
            guard !retired, writer == nil else { throw CancellationError() }
            writer = VideoPipeWriter(output: output, queue: queue) { [weak self] in
                self?.fail("The screen capture pipe stalled, closed, or exceeded its buffer limit.")
            }
        }
    }

    private func begin(filter: SCContentFilter, configuration: SCStreamConfiguration, width: Int, height: Int, fps: Int,
                       cursorSource: PresenterCursorSource, displayMode: ScreenDisplayMode? = nil) async throws {
        try Task.checkCancellation()
        configuration.width = width; configuration.height = height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: Int32(fps))
        configuration.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        configuration.queueDepth = 3; configuration.capturesAudio = false
        let capture = SCStream(filter: filter, configuration: configuration, delegate: self)
        let starting = try queue.sync {
            guard !retired else { throw CancellationError() }
            // At two refreshes per second, a strict one-second limit made
            // VideoToolbox turn every refresh into a keyframe. The frame-count
            // limit still keeps moving pictures at the usual interval.
            adaptiveCadence = ScreenFrameCadence.adapts(fps: fps)
            let keyframeDuration = adaptiveCadence ? 1.65 : 1
            encoder = try ScreenEncoder(width: width, height: height, fps: fps, queue: queue,
                                        keyframeDuration: keyframeDuration, onFailure: { [weak self] error in
                self?.fail(error.localizedDescription)
            }) { [weak self] bytes in
                guard let self, self.active, self.pixel != nil else { return }
                self.writer?.append(bytes)
            }
            try capture.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            stream = capture
            self.cursorSource = cursorSource
            self.displayMode = displayMode
            cadence = ScreenFrameCadence(frameRate: fps)
            if let previewGeneration {
                previewFormat = (width, height, fps)
                directPreview?.begin(previewGeneration)
            }
            active = true
            let clock = DispatchSource.makeTimerSource(queue: queue)
            clock.setEventHandler { [weak self] in self?.encodeLatestFrame() }
            timer = clock
            if adaptiveCadence { scheduleAdaptiveTimer() }
            else { clock.schedule(deadline: .now(), repeating: 1.0 / Double(fps)) }
            clock.resume()
            let task = Task.detached { try await capture.startCapture() }
            startup = task
            return task
        }
        do {
            try await starting.value
            try Task.checkCancellation()
            try queue.sync {
                if let failure { throw SetbeamError.unavailable(failure) }
                guard !retired else { throw CancellationError() }
            }
        } catch {
            stop()
            await retirement.wait()
            throw error
        }
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard active, self.stream === stream, type == .screen else { return }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]]
        let frame = attachments?.first
        let image = sampleBuffer.imageBuffer
        switch ScreenFrameUpdate(status: frame?[.status] as? Int, hasImage: image != nil) {
        case .retain:
            return
        case .replace:
            guard let image, let frame else { return }
            let changed = adaptiveCadence && (cursorHighlightEnabled || (pixel.map { !ScreenPixels.equal($0, image) } ?? true))
            clearCursorFrame()
            pixel = image
            if directPreview != nil {
                capturePTS = sampleBuffer.presentationTimeStamp
                captureDuration = sampleBuffer.duration
            }
            if changed {
                cadence.pictureChanged(at: ProcessInfo.processInfo.systemUptime)
                scheduleAdaptiveTimer()
            }
            if cursorHighlightEnabled { cursorFrame = cursorSource?.sample(frame, image: image) }
        case .clear:
            if pixel != nil {
                pixel = nil
                clearCursorFrame()
                windowValidation = nil
                if let previewGeneration { directPreview?.clear(previewGeneration) }
                // A regained picture starts with a keyframe. Discard old completions.
                encoder?.resetAfterPictureLoss()
                scheduleAdaptiveTimer()
            }
        case .stop:
            fail("The selected screen capture stopped. Setbeam will reconnect.")
        }
    }

    private func scheduleAdaptiveTimer() {
        guard adaptiveCadence, let timer else { return }
        // The display can disconnect while ScreenCaptureKit sends no frames.
        let now = ProcessInfo.processInfo.systemUptime
        let schedule = cadence.timerSchedule(at: now, hasPicture: pixel != nil, fixed: cursorHighlightEnabled,
                                             displayCheck: displayMode == nil ? nil : nextDisplayCheck)
        guard schedule != timerSchedule else { return }
        timerSchedule = schedule
        switch schedule {
        case .burst:
            timer.schedule(deadline: .now() + max(0, cadence.nextAttempt - now), repeating: cadence.frameInterval)
        case .deadline(let time):
            timer.schedule(deadline: time.isFinite ? .now() + max(0, time - now) : .distantFuture)
        }
    }

    private func encodeLatestFrame() {
        guard active else { return }
        if case .deadline = timerSchedule { timerSchedule = nil }
        defer { scheduleAdaptiveTimer() }
        let now = ProcessInfo.processInfo.systemUptime
        if let displayMode, case .display(let id, let uuid, _)? = cursorSource {
            if now >= nextDisplayCheck {
                nextDisplayCheck = now + 0.5
                guard ScreenDisplayMode.current(id, uuid: uuid) == displayMode else {
                    fail("The selected display changed or disconnected. Setbeam will reconnect to that display.")
                    return
                }
            }
        }
        guard let pixel else { return }
        // The presenter ring depends on fresh hit testing even when ScreenCaptureKit is idle.
        guard !adaptiveCadence || cadence.shouldSubmit(at: now, fixed: cursorHighlightEnabled) else { return }
        let accepts = writer?.acceptsRawFrames == true
        if adaptiveCadence { cadence.attempted(at: now, submitted: accepts) }
        guard accepts else { windowValidation = nil; return }
        encoderTick &+= 1
        guard let cursorFrame, let cursorSource else { submit(pixel, uptime: now); return }
        switch cursorSource {
        case .display:
            // Revalidate even when the encoder repeats an idle capture.
            guard cursorSource.permitsDisplayRing(on: cursorFrame) else {
                clearCursorFrame(); submit(pixel, uptime: now); return
            }
            if highlightedPixel == nil { highlightedPixel = highlight(cursorFrame, on: pixel) }
            submit(highlightedPixel ?? pixel, uptime: now)
        case .window(let identity):
            // Main-actor hit testing must not block the capture queue. If it spans
            // a later encoding tick, encode normally and discard the late result.
            guard windowValidation == nil else { submit(pixel, uptime: now); return }
            let tick = encoderTick
            windowValidation = (tick, cursorFrame, pixel, capturePTS, captureDuration)
            Task { @MainActor [weak self] in
                let hit = PresenterCursorSource.windowCursorHit(identity, for: cursorFrame)
                self?.queue.async { [weak self] in self?.finishWindowValidation(tick, hit: hit) }
            }
        }
    }

    private func finishWindowValidation(_ tick: UInt64, hit: CGPoint?) {
        guard let pending = windowValidation, pending.tick == tick else { return }
        windowValidation = nil
        guard active, pixel != nil, tick == encoderTick, writer?.acceptsRawFrames == true else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard let hit, let pointer = CGEvent(source: nil)?.location,
              abs(hit.x - pointer.x) <= 4, abs(hit.y - pointer.y) <= 4,
              pending.frame.acceptsCurrentCursor(pointer, now: CMClockGetTime(CMClockGetHostTimeClock())) else {
            submit(pending.pixel, uptime: now, pts: pending.pts, duration: pending.duration); return
        }
        submit(highlight(pending.frame, on: pending.pixel), uptime: now, pts: pending.pts, duration: pending.duration)
    }

    private func submit(_ picture: CVPixelBuffer, uptime: Double, pts: CMTime? = nil, duration: CMTime? = nil) {
        guard let encoder else { return }
        encoder.encode(picture, uptime: uptime)
        if let previewGeneration, let previewFormat,
           CVPixelBufferGetWidth(picture) == previewFormat.width, CVPixelBufferGetHeight(picture) == previewFormat.height {
            directPreview?.submit(picture, generation: previewGeneration, capturePTS: pts ?? capturePTS,
                                  duration: duration ?? captureDuration, frameRate: previewFormat.frameRate)
        }
    }

    private func highlight(_ frame: PresenterCursorFrame, on pixel: CVPixelBuffer) -> CVPixelBuffer {
        if cursorCompositor == nil {
            cursorCompositor = PresenterCursorHighlight(width: CVPixelBufferGetWidth(pixel), height: CVPixelBufferGetHeight(pixel))
        }
        return cursorCompositor?.draw(frame, on: pixel) ?? pixel
    }
    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        let stopped = ObjectIdentifier(stream)
        let message = error.localizedDescription
        queue.async { [weak self] in
            guard let self, self.active, self.stream.map(ObjectIdentifier.init) == stopped else { return }
            self.fail("Screen capture stopped. \(message)")
        }
    }

    private func fail(_ message: String) {
        guard active else { return }
        failure = message
        clearOutput()
        SessionLog.shared.record("screen.capture.failed", ["error": message])
    }

    private func clearOutput() {
        active = false; timer?.cancel(); timer = nil; timerSchedule = nil; pixel = nil
        if let previewGeneration { directPreview?.retire(previewGeneration) }
        clearCursorFrame(); cursorSource = nil; cursorCompositor = nil
        windowValidation = nil
        writer?.close(); writer = nil; encoder?.invalidate(); encoder = nil
    }

    public func stop() {
        // A weak callback can be the last holder of this object on the capture queue.
        // Move the stream into the retirement task before dropping the queue's reference.
        let retire = {
            self.retired = true
            if let stream = self.stream, let startup = self.startup {
                self.retirement.enqueue { [queue = self.queue] in
                    // The capture queue drops its stream reference before stop can release it.
                    await withCheckedContinuation { continuation in
                        queue.async { continuation.resume() }
                    }
                    _ = try? await startup.value
                    try? await stream.stopCapture()
                }
            }
            self.stream = nil; self.startup = nil
            self.clearOutput()
        }
        if DispatchQueue.getSpecific(key: queueKey) != nil { retire() }
        else { queue.sync(execute: retire) }
    }

    deinit { stop() }
}
