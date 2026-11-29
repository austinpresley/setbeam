import AppKit
import AVFoundation
import Combine
import Darwin
import SetbeamCore
import SetbeamPreviewIPC

/// One local picture feed serves the main and floating windows.
@MainActor final class NativePreview: ObservableObject {
    @Published private(set) var pictureSize: NSSize?
    private let frames = CurrentValueSubject<PreviewPicture?, Never>(nil)
    var pictures: AnyPublisher<PreviewPicture?, Never> { frames.eraseToAnyPublisher() }
    var picture: PreviewPicture? { frames.value }
    private var decoder: ManagedChild?
    private var surfaceTransport: PreviewSurfaceTransport?
    private let retirementQueue = DispatchQueue(label: "app.setbeam.preview-retirement")
    private var playback: PreviewPlayback?
    private var url: String?
    private var softwareFallbackURL: String?
    private var surfaceFallbackURL: String?
    private var directory: URL?
    // Observe this separately from the publisher revision. An automatic restart can
    // replace the decoder while the publisher and viewer link are still the same.
    @Published private(set) var decoderGeneration: UUID?
    private var pictureGeneration: UUID?
    private var lastFrameAt = Date.distantPast
    private var decoderStartedAt = Date.distantPast
    private var nextRetry = Date.distantPast
    private var soundRequestedAt: Date?
    private var soundFailureReported = false
    private var sourceReady = false
    var readyScreenPreviewGeneration: UUID?
    var directScreen: DirectScreenPlayback?
    private var watchdog: Task<Void, Never>?
    /// Decoder recovery must not reset the budget while old renderers retain buffers.
    private let pictureAllocations = PreviewBufferAllocations(limit: PreviewPicturePool.maximumBuffers)
    private let audioEnabled: Bool
    private let width: Int
    private let frameRate: Int
    private let tools: URL
    init(audioEnabled: Bool = true, width: Int = 0, frameRate: Int = 0, tools: URL = AppAssets.runtimePaths.tools) {
        self.tools = tools
        self.audioEnabled = audioEnabled; self.width = width; self.frameRate = frameRate
    }
    var onPlaybackState: ((Bool, String?) -> Void)?
    var onSoundUnavailable: ((String) -> Void)?
    var decoderProcessID: pid_t { decoder?.processID ?? 0 }
    var diagnostics: PreviewPlaybackStats { playback?.snapshot() ?? directScreen?.stats ?? PreviewPlaybackStats() }
    var muted = true {
        didSet {
            guard oldValue != muted else { return }
            soundRequestedAt = muted ? nil : Date(); soundFailureReported = false
            playback?.setMuted(muted)
        }
    }

    func start(url: String) throws {
        stop()
        try startRelay(url: url)
        startWatchdog()
    }

    func startRelay(url: String) throws {
        if softwareFallbackURL != url { softwareFallbackURL = nil }
        if surfaceFallbackURL != url { surfaceFallbackURL = nil }
        let run = FileManager.default.temporaryDirectory.appendingPathComponent("Setbeam-preview-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: run, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        directory = run; self.url = url
        do { try startDecoder(url: url, directory: run) }
        catch { stopRelay(); throw error }
    }

    func startWatchdog() {
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 250_000_000)
                guard !Task.isCancelled, let self else { return }
                self.observeHealth()
            }
        }
    }

    func freshPicture(for generation: UUID) -> PreviewPicture? {
        guard decoderGeneration == generation, pictureGeneration == generation, pictureIsFresh(stats: diagnostics) else { return nil }
        return picture
    }

    private func pictureIsFresh(stats: PreviewPlaybackStats) -> Bool {
        picture != nil && Date().timeIntervalSince(lastFrameAt) < PreviewPlaybackTiming.freshnessInterval(sourceFPS: stats.sourceFPS)
    }

    private func startDecoder(url: String, directory: URL) throws {
        decoderGeneration = nil
        playback?.stop(); playback = nil
        decoder?.stop(timeout: 0); decoder = nil
        surfaceTransport?.close(); surfaceTransport = nil
        lastFrameAt = .distantPast; pictureGeneration = nil; decoderStartedAt = Date()
        soundRequestedAt = muted ? nil : Date(); soundFailureReported = false
        let current = UUID()
        let onFrame: @MainActor @Sendable (PreviewPicture) -> Void = { [weak self] frame in
            guard let self, self.decoderGeneration == current else { return }
            self.pictureGeneration = current
            self.lastFrameAt = Date()
            self.setPicture(frame)
        }
        var arguments = [url]
        if softwareFallbackURL != url { arguments.append("--videotoolbox") }
        if !audioEnabled { arguments.append("--silent") }
        if width > 0 { arguments += ["--width", String(width)] }
        if frameRate > 0 { arguments += ["--fps", String(frameRate)] }

        func launch(_ transport: PreviewSurfaceTransport?) throws {
            let output = PreviewPlayback(audioEnabled: audioEnabled, muted: muted,
                allocations: pictureAllocations, surfaceTransport: transport, onFrame: onFrame)
            let options = transport.map { ["--iosurface", String($0.nonce)] } ?? []
            do {
                try transport?.grantAvailable()
                decoder = try ManagedChild(name: "Native playback", executable: tools.appendingPathComponent("setbeam-preview"),
                    arguments: arguments + options, directory: directory, onOutput: { output.consume($0) },
                    standardInput: transport?.childControl, readLargeOutput: true, previewInbox: transport?.inbox ?? 0,
                    onSpawn: { transport?.didSpawn($0) })
            } catch {
                output.stop()
                transport?.close()
                throw error
            }
            playback = output
            surfaceTransport = transport
        }

        if ProcessInfo.processInfo.environment["SETBEAM_PREVIEW_IOSURFACE"] == "1",
           surfaceFallbackURL != url, softwareFallbackURL != url {
            do { try launch(PreviewSurfaceTransport(allocations: pictureAllocations)) }
            catch {
                surfaceFallbackURL = url
                SessionLog.shared.record("native.playback.raw-preview-retry")
                try launch(nil)
            }
        } else {
            try launch(nil)
        }
        decoderGeneration = current
    }
    /// Upstream availability is an observation. Decoder recovery runs on our own watchdog.
    func checkHealth(sourceAvailable: Bool, screenGeneration: UUID? = nil) {
        sourceReady = sourceAvailable
        readyScreenPreviewGeneration = screenGeneration
        observeHealth()
    }
    private func observeHealth() {
        if observeDirectScreenHealth() {
            reportSoundProblem(stats: diagnostics, playing: picture != nil)
            return
        }
        let stats = diagnostics
        let playing = pictureIsFresh(stats: stats)
        onPlaybackState?(playing, playing ? nil : stats.error ?? decoder?.recentError)
        reportSoundProblem(stats: stats, playing: playing)
        writeTelemetry(stats: stats, playing: playing)
        if sourceReady, (decoder?.isRunning != true || Date().timeIntervalSince(max(lastFrameAt, decoderStartedAt, stats.surfaceDemandAt)) > 8 || stats.error != nil),
           Date() >= nextRetry {
            // RTSP setup can race the first publication of the private path.
            // That exit gives no evidence about the decoder or transport.
            let waitingForRelay = decoder?.terminationStatus == (Int32(EX_TEMPFAIL) << 8)
            if !waitingForRelay {
                if let url, surfaceTransport != nil, !stats.surfaceDisabled {
                    surfaceFallbackURL = url
                    SessionLog.shared.record("native.playback.raw-preview-retry")
                } else if let url, softwareFallbackURL != url {
                    softwareFallbackURL = url
                    SessionLog.shared.record("native.playback.software-retry")
                }
            }
            retry()
        }
    }

    private func reportSoundProblem(stats: PreviewPlaybackStats, playing: Bool) {
        guard audioEnabled, !muted, playing, !soundFailureReported else { return }
        let timedOut = soundRequestedAt.map { Date().timeIntervalSince($0) > 4 } ?? false
        let message: String?
        if stats.hasAudio == false { message = "This input did not provide local sound. Video monitoring continues." }
        else if let error = stats.audioError { message = error }
        else if timedOut && !stats.audioRendering { message = "The audio device did not respond. Check the Mac's sound output and try again. Video monitoring continues." }
        else { message = nil }
        if let message { soundFailureReported = true; onSoundUnavailable?(message) }
    }

    func writeTelemetry(stats: PreviewPlaybackStats, playing: Bool) {
        let args = CommandLine.arguments
        guard audioEnabled, let index = args.firstIndex(of: "--native-preview-file"), index + 1 < args.count else { return }
        let floating = NSApp.windows.first { $0.title == "Setbeam Preview" }
        let visibleLayers = NSApp.windows.flatMap { window in
            window.contentView.map { Self.layerTelemetry(in: $0, window: window) } ?? []
        }
        let direct = directScreen?.usingRelay == false
        let value: [String: Any] = ["visibleLayers": visibleLayers, "playing": playing, "ready": playing ? 4 : 0, "time": stats.presentedPTS,
            "frames": stats.publishedFrames, "publishedFrames": stats.publishedFrames, "decodedFrames": stats.decodedFrames,
            "renderer": direct ? "native-direct-screen-nv12" : "native-timestamped-nv12",
            "decoderRunning": decoder?.isRunning ?? false, "decoderProcessID": decoderProcessID, "muted": muted, "audioOpening": !muted && !stats.audioRendering,
            "audioSamplesScheduled": stats.audioSamplesScheduled, "audioRendering": stats.audioRendering,
            "audioClockPTS": stats.audioClockPTS, "lastScheduledAudioPTS": stats.audioPTS,
            "audioVideoClockShared": !direct, "videoPTS": stats.presentedPTS, "playbackClockPTS": stats.clockPTS,
            "videoClockErrorMilliseconds": stats.videoClockError * 1000,
            "width": stats.width, "height": stats.height, "sourceFPS": stats.sourceFPS,
            "videoQueueFrames": stats.videoQueueFrames, "videoQueueBytes": stats.videoQueueBytes,
            "audioQueuePackets": stats.audioQueuePackets, "droppedVideoFrames": stats.droppedVideoFrames,
            "droppedAudioPackets": stats.droppedAudioPackets, "droppedPresentationFrames": stats.droppedPresentationFrames, "clockResets": stats.clockResets,
            "importedSurfaceFrames": stats.importedSurfaces, "surfaceDemandFrames": stats.surfaceDemandFrames,
            "surfaceDisabled": stats.surfaceDisabled,
            "floatingVisible": floating?.isVisible ?? false, "floatingAboveNormal": (floating?.level.rawValue ?? 0) > NSWindow.Level.normal.rawValue]
        if let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) {
            let destination = URL(fileURLWithPath: args[index+1]); try? data.write(to: destination, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
        }
    }
    private static func layerTelemetry(in view: NSView, window: NSWindow) -> [[String: Any]] {
        if let layer = view as? PictureLayerView, layer.isVisibleForPlayback {
            return [["layer": String(describing: ObjectIdentifier(layer)), "window": window.windowNumber,
                "floating": window.title == "Setbeam Preview", "acceptedFrames": layer.acceptedFrames]]
        }
        return view.subviews.flatMap { layerTelemetry(in: $0, window: window) }
    }

    func retry() {
        guard let url, let directory else { return }
        nextRetry = Date().addingTimeInterval(3)
        do { try startDecoder(url: url, directory: directory) }
        catch { onPlaybackState?(false, Redaction.text(error.localizedDescription)) }
    }
    func stop(retireInBackground: Bool = false) {
        watchdog?.cancel(); watchdog = nil
        directScreen?.updates?.cancel(); directScreen = nil
        sourceReady = false; readyScreenPreviewGeneration = nil
        stopRelay(retireInBackground: retireInBackground)
        setPicture(nil)
    }

    func setPicture(_ picture: PreviewPicture?) {
        frames.send(picture)
        if pictureSize != picture?.size { pictureSize = picture?.size }
    }

    func stopRelay(retireInBackground: Bool = false) {
        decoderGeneration = nil; pictureGeneration = nil
        nextRetry = .distantPast
        let retiredDecoder = decoder, retiredDirectory = directory, retiredTransport = surfaceTransport
        surfaceTransport = nil
        playback?.stop(); playback = nil; decoder = nil
        directory = nil; url = nil; lastFrameAt = .distantPast
        let retire: @Sendable () -> Void = {
            retiredDecoder?.stop()
            retiredTransport?.close()
            if let retiredDirectory { try? FileManager.default.removeItem(at: retiredDirectory) }
        }
        if retireInBackground { retirementQueue.async(execute: retire) }
        else { retire() }
    }

    func waitForRetirement() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            retirementQueue.async { continuation.resume() }
        }
    }
}

struct PreviewPlaybackStats {
    var decodedFrames = 0, publishedFrames = 0, width = 0, height = 0
    // The probe's historical counter denotes publication to the UI actor.
    var presentedFrames: Int { publishedFrames }
    var videoQueueFrames = 0, videoQueueBytes = 0, audioQueuePackets = 0
    var droppedVideoFrames = 0, droppedAudioPackets = 0, droppedPresentationFrames = 0, audioSamplesScheduled = 0, clockResets = 0
    var presentedPTS = 0.0, audioPTS = 0.0, audioClockPTS = 0.0, clockPTS = 0.0, videoClockError = 0.0, sourceFPS = 0.0
    var importedSurfaces = 0, surfaceDemandFrames = 0, surfaceDisabled = false
    var surfaceDemandAt = Date.distantPast
    var hasAudio: Bool?, audioRendering = false
    var error: String?, audioError: String?
}

/// The pipe reader only parses and places data in bounded inboxes. Native audio
/// startup has its own queue, so a slow output device cannot block picture delivery.
private final class PreviewPlayback: @unchecked Sendable {
    private static let audioLeadTime = 0.25
    private let parser = PreviewPacketParser()
    private let pipeLock = NSLock()
    // The pipe lock covers this value until the parser delivers the complete packet.
    private var recordAudioEpoch: UInt64?
    private var surfaceDisabled = false
    private let lock = NSLock()
    private var inbox = PreviewInbox()
    private var stats = PreviewPlaybackStats()
    private var stopped = false, muted: Bool, audioBusy = false
    private var audioAppliedEpoch: UInt64?
    private var nextAudioStatusCheck = DispatchTime.now()
    private var readyPicture: (image: PreviewPicture, pts: Double, width: Int, height: Int)?
    private var deferredFrame: PreviewPacket?
    // One handoff stays pending across the main callback and any deferred copy.
    private var deliveryPending = false
    private let pictures: PreviewPicturePool
    private let surfaceTransport: PreviewSurfaceTransport?
    private let audioEnabled: Bool
    private let synchronizer = AVSampleBufferRenderSynchronizer()
    private var audioRenderer: AVSampleBufferAudioRenderer?
    private let videoQueue = DispatchQueue(label: "app.setbeam.preview-picture", qos: .userInteractive)
    private let audioQueue = DispatchQueue(label: "app.setbeam.preview-sound", qos: .userInitiated)
    private let timer: DispatchSourceTimer
    private var anchor: (media: CMTime, host: CMTime)?
    private var audioClockPaused = false
    private let onFrame: @MainActor @Sendable (PreviewPicture) -> Void

    init(audioEnabled: Bool, muted: Bool, allocations: PreviewBufferAllocations, surfaceTransport: PreviewSurfaceTransport? = nil,
         onFrame: @escaping @MainActor @Sendable (PreviewPicture) -> Void) {
        self.audioEnabled = audioEnabled; self.muted = muted; self.onFrame = onFrame
        pictures = PreviewPicturePool(allocations: allocations)
        self.surfaceTransport = surfaceTransport
        synchronizer.delaysRateChangeUntilHasSufficientMediaData = false
        timer = DispatchSource.makeTimerSource(queue: videoQueue)
        if audioEnabled && !muted {
            timer.schedule(deadline: .now(), repeating: .milliseconds(8), leeway: .milliseconds(1))
        } else {
            timer.schedule(deadline: .distantFuture)
        }
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.resume()
    }
    func consume(_ data: Data) {
        // FileHandle delivers one stdout stream. Packet assembly uses its own lock;
        // only transferring a complete record needs the playback lock.
        pipeLock.lock(); defer { pipeLock.unlock() }
        do {
            try parser.consume(data, beganRecord: {
                lock.lock()
                recordAudioEpoch = muted || stopped ? nil : inbox.audioEpoch
                lock.unlock()
            }) { record in
                guard let packet = try resolve(record) else { return }
                lock.lock(); defer { lock.unlock() }
                guard !stopped, packet.kind != .audio || recordAudioEpoch == inbox.audioEpoch else { return }
                if packet.surface != nil { stats.importedSurfaces += 1 }
                let epoch = inbox.audioEpoch
                inbox.append(packet)
                if epoch != inbox.audioEpoch {
                    discardPendingPictures()
                    pauseAudioClock()
                    clearAudioStatus()
                }
                // A new picture can change the deadline or require a new clock anchor.
                if (!audioEnabled || muted), packet.kind == .video || packet.kind == .surfaceStatus {
                    timer.schedule(deadline: .now())
                }
            }
        } catch {
            lock.lock()
            if !stopped { stats.error = "The local playback decoder sent invalid media. Reconnecting." }
            lock.unlock()
        }
    }

    // Called only by the stdout reader. Keep Mach receives and buffer wrapping
    // outside the scheduling lock.
    private func resolve(_ packet: PreviewPacket) throws -> PreviewPacket? {
        switch packet.kind {
        case .surface:
            guard let surfaceTransport, !surfaceDisabled else { throw PreviewProtocolError.invalidSurface }
            let imported = try surfaceTransport.importPicture(packet)
            try surfaceTransport.grantAvailable()
            return packet.importing(imported)
        case .surfaceStatus:
            guard let surfaceTransport, !surfaceDisabled else { throw PreviewProtocolError.invalidSurface }
            if packet.flags == UInt32(SBPreviewDisabled) {
                surfaceTransport.disable()
                surfaceDisabled = true
            } else {
                try surfaceTransport.grantAvailable()
            }
            lock.lock(); defer { lock.unlock() }
            if surfaceDisabled {
                stats.surfaceDisabled = true
                stats.surfaceDemandAt = .distantPast
            } else {
                stats.surfaceDemandFrames += 1
                stats.surfaceDemandAt = Date()
            }
            return surfaceDisabled ? nil : packet
        case .video:
            guard surfaceTransport == nil || surfaceDisabled else { throw PreviewProtocolError.invalidSurface }
            return packet
        case .audio, .streams:
            return packet
        }
    }

    func setMuted(_ value: Bool) {
        lock.lock(); defer { lock.unlock() }
        guard !stopped else { return }
        muted = value
        inbox.invalidateAudio()
        if value { pauseAudioClock() }
        clearAudioStatus()
        if !value { stats.audioError = nil }
        if audioEnabled {
            if muted { timer.schedule(deadline: .now()) }
            else { timer.schedule(deadline: .now(), repeating: .milliseconds(8), leeway: .milliseconds(1)) }
        }
    }

    private func clearAudioStatus() {
        stats.audioRendering = false
        stats.audioPTS = 0
    }

    private func discardPendingPictures() {
        // Keep the queued handoff available to deliver from the next clock anchor.
        if readyPicture != nil { stats.droppedPresentationFrames += 1 }
        if deferredFrame != nil { stats.droppedPresentationFrames += 1 }
        readyPicture = nil
        deferredFrame = nil
    }

    // Keep advancing video on the host clock while the old audio renderer is
    // paused. Its queued PCM must be flushed before applying a new clock anchor.
    private func pauseAudioClock() {
        guard audioEnabled, anchor != nil, !audioClockPaused else { return }
        synchronizer.setRate(0, time: .invalid)
        audioClockPaused = true
    }

    private func playbackTime() -> Double {
        guard let anchor else { return 0 }
        let elapsed = CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()), anchor.host)
        return CMTimeGetSeconds(CMTimeAdd(anchor.media, elapsed))
    }

    func snapshot() -> PreviewPlaybackStats {
        lock.lock(); defer { lock.unlock() }
        var result = stats
        result.videoQueueFrames = inbox.video.count; result.videoQueueBytes = inbox.videoBytes
        result.audioQueuePackets = inbox.audio.count; result.droppedVideoFrames = inbox.droppedVideo
        result.droppedAudioPackets = inbox.droppedAudio; result.decodedFrames = inbox.decodedFrames
        result.clockPTS = playbackTime()
        if stats.audioRendering {
            let time = CMTimeGetSeconds(synchronizer.currentTime())
            if time.isFinite { result.audioClockPTS = time }
        }
        result.hasAudio = inbox.hasAudio
        result.sourceFPS = inbox.sourceFrameDuration > 0 ? 1 / inbox.sourceFrameDuration : 0
        return result
    }
    private func tick() {
        lock.lock()
        guard !stopped else { lock.unlock(); return }
        let clock = playbackTime()
        if PreviewPlaybackTiming.needsAnchor(inbox, anchored: anchor != nil, clock: clock), let latest = inbox.video.last {
            if anchor != nil {
                discardPendingPictures()
                pauseAudioClock()
                inbox.invalidateAudio()
                clearAudioStatus()
            }
            // Probing can deliver a burst. Anchor both tracks to the newest
            // available picture so the burst does not leave monitoring behind.
            let host = CMClockGetTime(CMClockGetHostTimeClock())
            let delay = CMTime(seconds: PreviewPlaybackTiming.playoutDelay(for: latest), preferredTimescale: 1_000_000)
            let next = (media: CMTime(value: latest.timestamp, timescale: 1_000_000), host: CMTimeAdd(host, delay))
            anchor = next
            if !audioClockPaused { synchronizer.setRate(1, time: next.media, atHostTime: next.host) }
            inbox.acknowledgeDiscontinuity()
            stats.clockResets += 1
        }
        let now = playbackTime()
        var frame = anchor != nil ? inbox.takeVideo(at: now) : nil
        if deliveryPending, let due = frame {
            if deferredFrame != nil { stats.droppedPresentationFrames += 1 }
            deferredFrame = due
            frame = nil
        }
        // Silent or muted playback wakes on arrival and at the next picture's deadline.
        // Rearm under the same lock as consume so an arrival cannot lose its wakeup.
        if (!audioEnabled || muted), let delay = PreviewPlaybackTiming.nextVideoWakeDelay(inbox, clock: now) {
            timer.schedule(deadline: .now() + delay, leeway: .milliseconds(1))
        }
        let shouldAudio = audioEnabled && !audioBusy &&
            (audioAppliedEpoch != inbox.audioEpoch || anchor != nil && !muted &&
                ((inbox.audio.first?.seconds ?? .infinity) <= now + Self.audioLeadTime ||
                    DispatchTime.now() >= nextAudioStatusCheck))
        if shouldAudio {
            audioBusy = true
            // The renderer can change status even when it has no PCM to enqueue.
            nextAudioStatusCheck = .now() + .milliseconds(250)
        }
        lock.unlock()
        if shouldAudio { audioQueue.async { [weak self] in self?.renderAudio() } }
        if let frame { copyForDelivery(frame, preferDeferred: true) }
    }

    private func copyForDelivery(_ frame: PreviewPacket, preferDeferred: Bool) {
        let image = pictures.makePicture(frame)
        lock.lock()
        guard !stopped else { lock.unlock(); return }
        guard let image, !inbox.discontinuity else {
            stats.droppedPresentationFrames += 1
            deliveryPending = false
            lock.unlock()
            return
        }
        readyPicture = (image, frame.seconds, frame.width, frame.height)
        deliveryPending = true
        lock.unlock()
        DispatchQueue.main.async { [weak self] in self?.deliverPicture(preferDeferred: preferDeferred) }
    }

    @MainActor private func deliverPicture(preferDeferred: Bool) {
        lock.lock()
        guard !stopped else { lock.unlock(); return }
        let hasDeferred = deferredFrame != nil
        // Refresh an immediate copy after a stall. Publish a requested copy on
        // its return so an ongoing backlog cannot keep postponing delivery.
        let picture = preferDeferred && hasDeferred ? nil : readyPicture
        if let picture {
            stats.publishedFrames += 1; stats.presentedPTS = picture.pts
            stats.width = picture.width; stats.height = picture.height
            stats.videoClockError = playbackTime() - picture.pts
        } else if readyPicture != nil {
            stats.droppedPresentationFrames += 1
        }
        readyPicture = nil
        deliveryPending = hasDeferred
        lock.unlock()
        if let picture { onFrame(picture.image) }
        // This wakeup also delivers the last due packet when the source goes still.
        if hasDeferred { videoQueue.async { [weak self] in self?.copyDeferredFrame() } }
    }

    private func copyDeferredFrame() {
        lock.lock()
        let frame = deferredFrame
        deferredFrame = nil
        if frame == nil { deliveryPending = false }
        lock.unlock()
        if let frame { copyForDelivery(frame, preferDeferred: false) }
    }

    private func renderAudio() {
        lock.lock()
        let epoch = inbox.audioEpoch
        let reset = audioAppliedEpoch != epoch
        let eligible = !stopped && !muted && anchor != nil && !inbox.discontinuity
        lock.unlock()
        defer {
            lock.lock(); defer { lock.unlock() }
            audioBusy = false
            // An epoch change can arrive while the audio queue is busy. Muting
            // removes the repeating timer, so explicitly retry the pending flush.
            if !stopped, muted, audioAppliedEpoch != inbox.audioEpoch { timer.schedule(deadline: .now()) }
        }

        if reset {
            audioRenderer?.isMuted = true
            audioRenderer?.flush()
            if let renderer = audioRenderer, renderer.status == .failed {
                synchronizer.removeRenderer(renderer, at: .invalid, completionHandler: nil)
                audioRenderer = nil
            }
            lock.lock()
            if !stopped, epoch == inbox.audioEpoch {
                audioAppliedEpoch = epoch
                if audioClockPaused, !inbox.discontinuity, let anchor {
                    let host = CMClockGetTime(CMClockGetHostTimeClock())
                    // AVFoundation expects the scheduled host time to be current or future.
                    let resumeHost = CMTimeMaximum(host, anchor.host)
                    let resumePTS = CMTimeAdd(anchor.media, CMTimeSubtract(resumeHost, anchor.host))
                    synchronizer.setRate(1, time: resumePTS, atHostTime: resumeHost)
                    audioClockPaused = false
                }
            }
            lock.unlock()
        }
        guard eligible else { return }
        if audioRenderer == nil {
            lock.lock()
            let hasPackets = !inbox.audio.isEmpty && epoch == inbox.audioEpoch && !stopped
            lock.unlock()
            guard hasPackets else { return }
            let renderer = AVSampleBufferAudioRenderer()
            renderer.isMuted = true
            synchronizer.addRenderer(renderer)
            audioRenderer = renderer
        }
        guard let renderer = audioRenderer else { return }
        var scheduled = false
        for _ in 0..<PreviewInbox.maximumAudioPackets {
            guard renderer.isReadyForMoreMediaData else { break }
            lock.lock()
            let now = playbackTime()
            let offer = !stopped && epoch == inbox.audioEpoch
                ? inbox.offerAudio(through: now + Self.audioLeadTime, staleBefore: now - 0.04) : nil
            lock.unlock()
            guard let offer else { break }
            let buffer = makeAudioBuffer(offer.packet)
            guard renderer.isReadyForMoreMediaData else { break }

            // Check again after allocation. A reset, mute, or queue eviction may have
            // superseded the packet. Only the final submission shares the epoch lock.
            lock.lock()
            let currentTime = playbackTime()
            if !stopped, epoch == inbox.audioEpoch,
               inbox.finishAudio(offer, staleBefore: currentTime - 0.04, dropped: buffer == nil), let buffer {
                renderer.enqueue(buffer)
                stats.audioSamplesScheduled += offer.packet.payload.count / 8
                stats.audioPTS = offer.packet.seconds
                scheduled = true
            }
            lock.unlock()
        }
        let status = renderer.status
        let rendererMuted = renderer.isMuted
        lock.lock()
        let current = !stopped && epoch == inbox.audioEpoch
        if current {
            if scheduled && rendererMuted { renderer.isMuted = false }
            stats.audioRendering = (!rendererMuted || scheduled) && status == .rendering
            if status == .failed { stats.audioError = "Local sound could not start. Check the Mac's sound output and try again. Video monitoring continues." }
        }
        lock.unlock()
    }
    private func makeAudioBuffer(_ packet: PreviewPacket) -> CMSampleBuffer? {
        var description = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 8, mFramesPerPacket: 1,
            mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(allocator: kCFAllocatorDefault, asbd: &description, layoutSize: 0,
            layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format) == noErr, let format else { return nil }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: packet.payload.count,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0, dataLength: packet.payload.count,
            flags: 0, blockBufferOut: &block) == kCMBlockBufferNoErr, let block else { return nil }
        let copied = packet.payload.withUnsafeBytes { bytes in
            CMBlockBufferReplaceDataBytes(with: bytes.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: packet.payload.count)
        }
        guard copied == kCMBlockBufferNoErr else { return nil }
        var sample: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: block,
            formatDescription: format, sampleCount: packet.payload.count / 8,
            presentationTimeStamp: CMTime(value: packet.timestamp, timescale: 1_000_000), packetDescriptions: nil,
            sampleBufferOut: &sample) == noErr else { return nil }
        return sample
    }
    func stop() {
        lock.lock()
        stopped = true; discardPendingPictures(); inbox.clearMedia(); timer.cancel()
        lock.unlock()
        videoQueue.async { [self] in synchronizer.setRate(0, time: .invalid) }
        audioQueue.async { [self] in
            guard let renderer = audioRenderer else { return }
            renderer.isMuted = true
            renderer.flush()
            synchronizer.removeRenderer(renderer, at: .invalid, completionHandler: nil)
            audioRenderer = nil
        }
    }
    deinit { timer.cancel() }
}
