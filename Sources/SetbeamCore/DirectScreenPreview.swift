import CoreMedia
import Foundation
import os

/// The capture queue lends its selected picture only for the duration of a copy.
/// Consumers share the newest immutable app-owned picture.
public final class DirectScreenPreview: Sendable {
    public struct Frame: @unchecked Sendable {
        // Core Video's Swift type is non-Sendable. The pool cannot reuse this buffer
        // while a frame or renderer retains it, and consumers only read it.
        public let pixelBuffer: CVPixelBuffer
        public let capturePTS: CMTime
        public let duration: CMTime
        public let submittedAt: ContinuousClock.Instant
        public let frameRate: Int
        public let sequence: UInt64
    }

    public struct Snapshot: Sendable {
        public fileprivate(set) var generation: UUID?
        public fileprivate(set) var epoch: UInt64 = 0
        public fileprivate(set) var changedAt = ContinuousClock.now
        public fileprivate(set) var frame: Frame?
    }

    private struct State {
        var snapshot = Snapshot()
        var sequence: UInt64 = 0
        var observers: [UUID: AsyncStream<Void>.Continuation] = [:]
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let copies = OSAllocatedUnfairLock(initialState: ScreenPreviewCopies())

    public var snapshot: Snapshot { state.withLock { $0.snapshot } }

    /// Wakeups carry no pixel buffers. A delayed consumer reads the current epoch
    /// and newest picture even if a clear and another submission arrived together.
    public func updates() -> AsyncStream<Void> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { $0.observers[id] = nil }
        }
        state.withLock { $0.observers[id] = continuation }
        continuation.yield()
        return stream
    }

    func begin(_ generation: UUID) { reset(to: generation) }

    func clear(_ generation: UUID) { reset(to: generation, ifCurrent: generation) }

    func retire(_ generation: UUID) {
        guard reset(to: nil, ifCurrent: generation) else { return }
        copies.withLock { pool in
            guard state.withLock({ $0.snapshot.generation == nil }) else { return }
            pool.retire()
        }
    }

    @discardableResult private func reset(to generation: UUID?, ifCurrent expected: UUID? = nil) -> Bool {
        let observers = state.withLock { state -> [AsyncStream<Void>.Continuation]? in
            guard expected == nil || state.snapshot.generation == expected else { return nil }
            state.snapshot = Snapshot(generation: generation, epoch: state.snapshot.epoch &+ 1)
            return Array(state.observers.values)
        }
        guard let observers else { return false }
        for observer in observers { observer.yield() }
        return true
    }

    func submit(_ source: CVPixelBuffer, generation: UUID, capturePTS: CMTime, duration: CMTime, frameRate: Int) {
        let submittedAt = ContinuousClock.now
        let epoch = state.withLock { $0.snapshot.generation == generation ? $0.snapshot.epoch : nil }
        // Both locks execute synchronously on this capture queue. The borrowed
        // buffer stays inside the copy call and only Frame crosses queues.
        guard let epoch, let pixel = copies.withLockUnchecked({ $0.copy(source) }) else { return }
        let observers = state.withLockUnchecked { state -> [AsyncStream<Void>.Continuation] in
            guard state.snapshot.epoch == epoch else { return [] }
            state.sequence &+= 1
            state.snapshot.frame = Frame(pixelBuffer: pixel, capturePTS: capturePTS, duration: duration,
                                         submittedAt: submittedAt, frameRate: frameRate, sequence: state.sequence)
            return Array(state.observers.values)
        }
        for observer in observers { observer.yield() }
    }
}

/// Accessed only under the copy lock, which is independent of delivery and health.
private struct ScreenPreviewCopies {
    private struct Format: Equatable {
        let width: Int, height: Int
        let type: OSType
    }

    private static let limit = 3
    private static let thresholds = (1...limit).map { [kCVPixelBufferPoolAllocationThresholdKey: $0] as CFDictionary }
    private static let leaseKey = "app.setbeam.direct-screen-preview-buffer" as CFString
    private static let squarePixels = [kCVImageBufferPixelAspectRatioHorizontalSpacingKey: 1,
                                       kCVImageBufferPixelAspectRatioVerticalSpacingKey: 1] as CFDictionary
    private var format: Format?
    private var pool: CVPixelBufferPool?
    private var allocations = OSAllocatedUnfairLock(initialState: 0)
    private var retiredAllocations: [OSAllocatedUnfairLock<Int>] = []

    /// Drop cached surfaces when leaving Mac capture. Any held pictures still
    /// count toward the next pool's capacity until their consumers release them.
    mutating func retire() {
        guard let pool else { return }
        CVPixelBufferPoolFlush(pool, .excessBuffers)
        self.pool = nil; format = nil
        retiredAllocations.append(allocations)
        allocations = OSAllocatedUnfairLock(initialState: 0)
        retiredAllocations.removeAll { $0.withLock { $0 == 0 } }
    }

    mutating func copy(_ source: CVPixelBuffer) -> CVPixelBuffer? {
        let format = Format(width: CVPixelBufferGetWidth(source), height: CVPixelBufferGetHeight(source),
                            type: CVPixelBufferGetPixelFormatType(source))
        guard format.type == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange ||
              format.type == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
              format.width.isMultiple(of: 2), format.height.isMultiple(of: 2),
              CVPixelBufferGetPlaneCount(source) == 2 else { return nil }

        if pool == nil || self.format != format {
            retire()
            self.format = format
            let attributes: [CFString: Any] = [kCVPixelBufferWidthKey: format.width, kCVPixelBufferHeightKey: format.height,
                kCVPixelBufferPixelFormatTypeKey: format.type, kCVPixelBufferIOSurfacePropertiesKey: [:]]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        }
        let available = Self.limit - retiredAllocations.reduce(0) { count, retired in count + retired.withLock { $0 } }
        guard available > 0, let pool else { return nil }
        var result: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, Self.thresholds[available - 1], &result) == kCVReturnSuccess,
              let result else { return nil }
        if CVBufferCopyAttachment(result, Self.leaseKey, nil) == nil {
            CVBufferSetAttachment(result, Self.leaseKey, ScreenPreviewCopyLease(allocations), .shouldNotPropagate)
        }
        guard Self.copyPlanes(from: source, to: result, width: format.width) else { return nil }
        // ScreenEncoder signals a full square-pixel raster. The native relay reader
        // uses BT.601 for its unspecified matrix and supplies no primaries or transfer.
        CVBufferSetAttachment(result, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_601_4, .shouldPropagate)
        CVBufferSetAttachment(result, kCVImageBufferPixelAspectRatioKey, Self.squarePixels, .shouldPropagate)
        return result
    }

    private static func copyPlanes(from source: CVPixelBuffer, to target: CVPixelBuffer, width: Int) -> Bool {
        guard CVPixelBufferLockBaseAddress(source, .readOnly) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }
        guard CVPixelBufferLockBaseAddress(target, []) == kCVReturnSuccess else { return false }
        defer { CVPixelBufferUnlockBaseAddress(target, []) }
        for plane in 0..<2 {
            let sourceStride = CVPixelBufferGetBytesPerRowOfPlane(source, plane)
            let targetStride = CVPixelBufferGetBytesPerRowOfPlane(target, plane)
            let rows = CVPixelBufferGetHeightOfPlane(source, plane)
            guard let read = CVPixelBufferGetBaseAddressOfPlane(source, plane),
                  let write = CVPixelBufferGetBaseAddressOfPlane(target, plane),
                  sourceStride >= width, targetStride >= width, CVPixelBufferGetHeightOfPlane(target, plane) == rows else { return false }
            if sourceStride == width && targetStride == width {
                memcpy(write, read, width * rows)
            } else {
                for row in 0..<rows {
                    memcpy(write.advanced(by: row * targetStride), read.advanced(by: row * sourceStride), width)
                }
            }
        }
        return true
    }
}

private final class ScreenPreviewCopyLease: NSObject {
    private let allocations: OSAllocatedUnfairLock<Int>
    init(_ allocations: OSAllocatedUnfairLock<Int>) {
        self.allocations = allocations
        allocations.withLock { $0 += 1 }
    }
    deinit { allocations.withLock { $0 -= 1 } }
}
