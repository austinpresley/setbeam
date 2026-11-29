import Foundation
import Darwin

/// A bounded video pipe that drains on writability, independently of capture cadence.
/// Append and close run on the supplied capture queue. Failure closes the owned pipe.
final class VideoPipeWriter {
    private let output: FileHandle
    private let queue: DispatchQueue
    private let maximumPendingBytes: Int
    private let onFailure: () -> Void
    private var pending = Data()
    private var consumed = 0
    private var pressure: (since: DispatchTime, writable: DispatchSourceWrite, deadline: DispatchSourceTimer)?
    private var closed = false

    init(output: FileHandle, queue: DispatchQueue, maximumPendingBytes: Int = 8 * 1024 * 1024,
         onFailure: @escaping () -> Void) {
        self.output = output; self.queue = queue; self.maximumPendingBytes = maximumPendingBytes; self.onFailure = onFailure
        let fd = output.fileDescriptor
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        _ = fcntl(fd, F_SETNOSIGPIPE, 1)
    }

    /// Check on the capture queue before submitting raw frames to the encoder.
    /// Encoded completions still append in order while submissions are gated.
    var acceptsRawFrames: Bool {
        guard !closed else { return false }
        guard let pressure else { return true }
        return .now() < pressure.since + .milliseconds(67)
    }

    func append(_ bytes: Data) {
        guard !closed else { return }
        let remaining = pending.count - consumed
        guard bytes.count <= maximumPendingBytes - remaining else { fail(); return }
        if remaining == 0 {
            // The encoded access unit already owns its bytes.
            pending = bytes
            consumed = 0
        } else {
            if consumed > 0 {
                // Copy only the unsent tail. Data.removeFirst would retain the
                // consumed allocation and let repeated appends grow indefinitely.
                pending = pending.withUnsafeBytes { Data(bytes: $0.baseAddress!.advanced(by: consumed), count: remaining) }
                consumed = 0
            }
            pending.append(bytes)
        }
        drain()
    }
    private func drain() {
        guard !closed else { return }
        while consumed < pending.count {
            let count = pending.withUnsafeBytes { Darwin.write(output.fileDescriptor, $0.baseAddress!.advanced(by: consumed), $0.count - consumed) }
            if count > 0 { consumed += count }
            else if count < 0 && errno == EINTR { continue }
            else if count < 0 && errno == EAGAIN {
                if pressure == nil { waitForWritable() }
                return
            } else { fail(); return }
        }
        pending = Data(); consumed = 0
        clearPressure()
    }

    private func waitForWritable() {
        let since = DispatchTime.now()
        let writable = DispatchSource.makeWriteSource(fileDescriptor: output.fileDescriptor, queue: queue)
        writable.setEventHandler { [weak self] in self?.drain() }
        let deadline = DispatchSource.makeTimerSource(queue: queue)
        deadline.schedule(deadline: since + .seconds(1))
        deadline.setEventHandler { [weak self] in
            guard let self, self.pressure?.since == since else { return }
            // Writability and the deadline can become ready together.
            self.drain()
            if self.pressure?.since == since { self.fail() }
        }
        pressure = (since, writable, deadline)
        writable.resume()
        deadline.resume()
    }

    private func clearPressure() {
        guard let pressure else { return }
        self.pressure = nil
        pressure.writable.cancel()
        pressure.deadline.cancel()
    }
    private func fail() { close(); onFailure() }
    func close() {
        guard !closed else { return }
        closed = true
        clearPressure()
        pending = Data(); consumed = 0
        try? output.close()
    }
    deinit { close() }
}
