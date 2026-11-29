import CoreMedia
import Foundation
import VideoToolbox

/// Keeps every picture within what VideoPipeWriter and MediaMTX accept, 8 MiB each. An oversized picture
/// is withheld with the pictures that depend on it, and the encoder restarts with a higher minimum QP so
/// its next keyframe fits. VideoToolbox's data-rate limits do not bound a single keyframe. The floor steps
/// back down only when a keyframe is small enough that the lower floor still leaves room.
struct KeyframeBudget: Equatable {
    static let limit = 6 * 1024 * 1024
    static let firstFloor = 20, step = 6, highestFloor = 51
    enum Action: Equatable { case send, withhold, oversize, restart(minimumQP: Int?, sending: Bool) }
    private(set) var minimumQP: Int?
    private(set) var awaitingKeyframe = false

    mutating func observe(bytes: Int, keyframe: Bool) -> Action {
        if bytes > Self.limit {
            guard minimumQP != Self.highestFloor else { return .oversize }
            awaitingKeyframe = true
            minimumQP = min(Self.highestFloor, minimumQP.map { $0 + Self.step } ?? Self.firstFloor)
            return .restart(minimumQP: minimumQP, sending: false)
        }
        if awaitingKeyframe {
            guard keyframe else { return .withhold }
            awaitingKeyframe = false
        }
        // One step changes a detailed keyframe by roughly a quarter, so half the limit leaves room.
        if keyframe, let floor = minimumQP, bytes * 2 <= Self.limit {
            minimumQP = floor - Self.step >= Self.firstFloor ? floor - Self.step : nil
            return .restart(minimumQP: minimumQP, sending: true)
        }
        return .send
    }
}

/// The monitoring-quality VideoToolbox encode of screen pictures into the Annex B access units the
/// screen pipe carries. Every keyframe repeats its parameter sets so a reader can join at any keyframe.
/// `encode` and `invalidate` run on the supplied queue; access units are delivered on that queue.
final class ScreenEncoder: @unchecked Sendable {
    private let width: Int, height: Int, fps: Int
    private let keyframeDuration: Double
    private let queue: DispatchQueue
    private let deliver: (Data) -> Void
    private let onFailure: (Error) -> Void
    private var consecutiveFailures = 0
    private var session: VTCompressionSession?
    private var generation = 1
    private var budget = KeyframeBudget()
    private var frame: Int64 = 0
    private var firstUptime: Double?

    init(width: Int, height: Int, fps: Int, queue: DispatchQueue, keyframeDuration: Double = 1,
         onFailure: @escaping (Error) -> Void = { _ in }, deliver: @escaping (Data) -> Void) throws {
        self.width = width; self.height = height; self.fps = fps; self.queue = queue; self.deliver = deliver
        self.onFailure = onFailure; self.keyframeDuration = keyframeDuration
        session = try makeSession(minimumQP: nil)
    }

    func encode(_ pixel: CVPixelBuffer, uptime: Double? = nil) {
        guard let session else { return }
        let timestamp: CMTime
        if let uptime {
            let start = firstUptime ?? uptime
            firstUptime = start
            timestamp = CMTime(seconds: uptime - start, preferredTimescale: 90_000)
        } else {
            timestamp = CMTime(value: frame, timescale: Int32(fps))
        }
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: pixel, presentationTimeStamp: timestamp,
            duration: CMTime(value: 1, timescale: Int32(fps)), frameProperties: nil,
            sourceFrameRefcon: UnsafeMutableRawPointer(bitPattern: generation), infoFlagsOut: nil)
        frame += 1
        if status != noErr { noteFailure("Could not submit a screen frame (\(status)).") }
    }
    /// Waits for pictures already submitted. Tests and shutdown use it; capture does not.
    func flush() { if let session { VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid) } }
    func invalidate() {
        if let session { VTCompressionSessionInvalidate(session) }
        session = nil
    }
    deinit { invalidate() }

    private func makeSession(minimumQP: Int?) throws -> VTCompressionSession {
        var created: VTCompressionSession?
        let result = VTCompressionSessionCreate(allocator: nil, width: Int32(width), height: Int32(height), codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil, imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: { context, source, status, flags, sample in
                guard let context else { return }
                Unmanaged<ScreenEncoder>.fromOpaque(context).takeUnretainedValue()
                    .encoded(sample, status: status, dropped: flags.contains(.frameDropped), generation: Int(bitPattern: source))
            }, refcon: Unmanaged.passUnretained(self).toOpaque(), compressionSessionOut: &created)
        guard result == noErr, let created else { throw SetbeamError.runtime("Could not prepare screen encoding (\(result)).") }
        var properties: [(CFString, CFTypeRef)] = [
            (kVTCompressionPropertyKey_RealTime, kCFBooleanTrue as CFTypeRef),
            (kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse as CFTypeRef),
            (kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_Baseline_AutoLevel as CFTypeRef),
            (kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: max(40_000_000, width * height * fps / 3))),
            (kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: fps)),
            (kVTCompressionPropertyKey_MaxKeyFrameInterval, NSNumber(value: fps)),
            (kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, NSNumber(value: keyframeDuration))
        ]
        if let minimumQP { properties.append((kVTCompressionPropertyKey_MinAllowedFrameQP, NSNumber(value: minimumQP))) }
        for (key, value) in properties {
            let status = VTSessionSetProperty(created, key: key, value: value)
            guard status == noErr else { VTCompressionSessionInvalidate(created); throw SetbeamError.runtime("Could not configure screen encoding (\(status)).") }
        }
        let prepared = VTCompressionSessionPrepareToEncodeFrames(created)
        guard prepared == noErr else {
            VTCompressionSessionInvalidate(created)
            throw SetbeamError.runtime("Could not prepare screen encoder frames (\(prepared)).")
        }
        return created
    }

    private func encoded(_ sample: CMSampleBuffer?, status: OSStatus, dropped: Bool, generation: Int) {
        let unit = status == noErr && !dropped ? sample.flatMap(Self.annexB) : nil
        queue.async { [weak self] in
            guard let self, self.session != nil, generation == self.generation else { return }
            guard let unit else {
                self.noteFailure(dropped && status == noErr ? "The screen encoder dropped a frame." :
                                 "Could not encode a screen frame (\(status)).")
                return
            }
            self.consecutiveFailures = 0
            switch self.budget.observe(bytes: unit.bytes.count, keyframe: unit.keyframe) {
            case .send: self.deliver(unit.bytes)
            case .withhold: break
            case .oversize:
                self.fail(SetbeamError.runtime("A screen picture exceeded the encoder's frame limit."))
            case .restart(let minimumQP, let sending):
                if sending { self.deliver(unit.bytes) }
                // Delivering may synchronously close the pipe and invalidate the encoder.
                guard self.session != nil else { return }
                self.restart(minimumQP: minimumQP)
                SessionLog.shared.record("screen.encoder", ["minimumQP": minimumQP ?? 0, "pictureBytes": unit.bytes.count, "restarted": self.session != nil])
            }
        }
    }

    private func noteFailure(_ message: String) {
        consecutiveFailures += 1
        if consecutiveFailures >= 3 { fail(SetbeamError.runtime(message)) }
    }

    private func fail(_ error: Error) {
        invalidate()
        onFailure(error)
    }

    func resetAfterPictureLoss() {
        guard session != nil else { return }
        restart(minimumQP: budget.minimumQP)
    }

    /// A new session begins with a keyframe. Pictures still arriving from the old one are ignored.
    private func restart(minimumQP: Int?) {
        invalidate()
        generation += 1
        do { session = try makeSession(minimumQP: minimumQP) }
        catch { fail(error) }
    }

    static func annexB(_ sample: CMSampleBuffer) -> (bytes: Data, keyframe: Bool)? {
        guard let format = sample.formatDescription, let block = sample.dataBuffer else { return nil }
        var bytes = Data()
        let start: [UInt8] = [0, 0, 0, 1]
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let keyframe = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
        // Repeat parameter sets so every keyframe is independently joinable.
        if keyframe {
            for index in 0..<2 {
                var pointer: UnsafePointer<UInt8>?; var size = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(format, parameterSetIndex: index, parameterSetPointerOut: &pointer, parameterSetSizeOut: &size, parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr, let pointer {
                    bytes.append(contentsOf: start); bytes.append(pointer, count: size)
                }
            }
        }
        let length = CMBlockBufferGetDataLength(block)
        guard length > 4 else { return nil }
        let pictureStart = bytes.count
        bytes.reserveCapacity(pictureStart + length)
        var contiguousLength = 0
        var pointer: UnsafeMutablePointer<Int8>?
        if CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: &contiguousLength,
            totalLengthOut: nil, dataPointerOut: &pointer) == noErr, let pointer, contiguousLength == length {
            withExtendedLifetime(block) {
                bytes.append(UnsafeRawPointer(pointer).assumingMemoryBound(to: UInt8.self), count: length)
            }
        } else {
            bytes.count += length
            let copied = bytes.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length,
                    destination: buffer.baseAddress!.advanced(by: pictureStart))
            }
            guard copied == noErr else { return nil }
        }
        // Both prefixes are four bytes. Rewrite them in the owned output so
        // each NAL payload only moves once, even for a long keyframe.
        let valid = bytes.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
            var offset = pictureStart
            while buffer.count - offset >= 4 {
                let count = Int(UInt32(bigEndian: buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
                guard count > 0, count <= buffer.count - offset - 4 else { return false }
                buffer[offset] = 0; buffer[offset + 1] = 0; buffer[offset + 2] = 0; buffer[offset + 3] = 1
                offset += 4 + count
            }
            return offset == buffer.count
        }
        guard valid else { return nil }
        return (bytes, keyframe)
    }
}
