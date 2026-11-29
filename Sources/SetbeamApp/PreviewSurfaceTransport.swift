import CoreVideo
import Darwin
import Foundation
import IOSurface
import SetbeamCore
import SetbeamPreviewIPC

/// The stdout reader matches a marker with one descriptor on this spawn's
/// private inbox. CVPixelBuffer attachments release tickets on renderer threads.
final class PreviewSurfaceTransport: @unchecked Sendable {
    let inbox: mach_port_t
    let nonce = UInt64.random(in: 1...UInt64.max)
    let childControl: FileHandle
    private let lock = NSLock()
    private let allocations: PreviewBufferAllocations
    private var receiver: SBPreviewReceiver
    private var control: Int32
    private var pending: [UInt64: PreviewBufferAllocation] = [:]
    private var nextTicket: UInt64 = 0
    private var lastImported: UInt64 = 0
    private var enabled = true

    init(allocations: PreviewBufferAllocations) throws {
        let inbox = sb_preview_open_inbox()
        guard inbox != 0 else { throw SetbeamError.runtime("Could not open the private preview inbox.") }
        var sockets: [Int32] = [-1, -1]
        guard sb_preview_socket_pair(&sockets) == 0 else {
            sb_preview_close_inbox(inbox)
            throw SetbeamError.runtime("Could not open the private preview control channel.")
        }
        self.inbox = inbox
        self.allocations = allocations
        childControl = FileHandle(fileDescriptor: sockets[1], closeOnDealloc: true)
        control = sockets[0]
        receiver = SBPreviewReceiver(inbox: inbox, nonce: nonce, supervisor: 0, sender: 0, sender_version: 0)
    }

    // ManagedChild calls this before starting the stdout reader.
    func didSpawn(_ supervisor: pid_t) {
        lock.lock(); defer { lock.unlock() }
        receiver.supervisor = supervisor
        try? childControl.close()
    }

    func grantAvailable() throws {
        lock.lock(); defer { lock.unlock() }
        guard !enabled || control >= 0 else { throw PreviewProtocolError.invalidSurface }
        guard enabled else { return }
        while let allocation = allocations.reserve() {
            nextTicket += 1
            guard sb_preview_control_send(control, UInt64(SBPreviewGrant), nextTicket) else { throw PreviewProtocolError.invalidSurface }
            pending[nextTicket] = allocation
        }
    }

    func disable() {
        lock.lock(); defer { lock.unlock() }
        // The disable marker follows every export on stdout. The helper has
        // already stopped spending its outstanding grants.
        enabled = false
        pending.removeAll()
    }

    func importPicture(_ packet: PreviewPacket) throws -> ImportedPreviewSurface {
        lock.lock(); defer { lock.unlock() }
        let ticket = packet.payload.withUnsafeBytes { UInt64(littleEndian: $0.loadUnaligned(as: UInt64.self)) }
        var right: mach_port_t = 0
        guard enabled, control >= 0, ticket > lastImported, let allocation = pending[ticket],
              sb_preview_receive(&receiver, ticket, &right) else { throw PreviewProtocolError.invalidSurface }
        let format = packet.flags & 1 != 0 ? kCVPixelFormatType_420YpCbCr8BiPlanarFullRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        var unmanaged: Unmanaged<CVPixelBuffer>?
        guard let surface = IOSurfaceLookupFromMachPort(right),
              sb_preview_valid_surface(surface, Int32(packet.width), Int32(packet.height), format),
              CVPixelBufferCreateWithIOSurface(nil, surface, nil, &unmanaged) == kCVReturnSuccess,
              let pixelBuffer = unmanaged?.takeRetainedValue() else {
            sb_preview_release_port(right)
            throw PreviewProtocolError.invalidSurface
        }
        let lease = ImportedPreviewLease(transport: self, allocation: allocation, ticket: ticket, right: right)
        CVBufferSetAttachment(pixelBuffer, "app.setbeam.preview-surface-lease" as CFString, lease, .shouldNotPropagate)
        pending.removeValue(forKey: ticket)
        lastImported = ticket
        return ImportedPreviewSurface(pixelBuffer: pixelBuffer)
    }

    fileprivate func release(ticket: UInt64, right: mach_port_t) {
        sb_preview_release_port(right)
        lock.lock(); defer { lock.unlock() }
        if control >= 0 {
            // One bounded datagram per ticket. Closing the write side on an
            // unexpected send failure prevents this decoder from cycling grants.
            if !sb_preview_control_send(control, UInt64(SBPreviewRelease), ticket) {
                Darwin.close(control)
                control = -1
            }
        }
    }

    /// Retire pending exports after the owning process group has stopped. An
    /// imported buffer has its own lease and can outlive both this close and
    /// the next decoder launch.
    func close() {
        lock.lock(); defer { lock.unlock() }
        guard receiver.inbox != 0 else { return }
        sb_preview_close_inbox(receiver.inbox)
        receiver.inbox = 0
        if control >= 0 { Darwin.close(control); control = -1 }
        try? childControl.close()
        enabled = false
        pending.removeAll()
    }

    deinit { close() }
}

final class ImportedPreviewSurface: Equatable {
    let pixelBuffer: CVPixelBuffer
    init(pixelBuffer: CVPixelBuffer) { self.pixelBuffer = pixelBuffer }
    static func == (lhs: ImportedPreviewSurface, rhs: ImportedPreviewSurface) -> Bool { lhs === rhs }
}

private final class ImportedPreviewLease: NSObject {
    private let transport: PreviewSurfaceTransport
    // Retained through deinit so the release reaches the decoder before the
    // app considers returning the allocation to the shared budget.
    private let allocation: PreviewBufferAllocation
    private let ticket: UInt64
    private let right: mach_port_t

    init(transport: PreviewSurfaceTransport, allocation: PreviewBufferAllocation, ticket: UInt64, right: mach_port_t) {
        self.transport = transport
        self.allocation = allocation
        self.ticket = ticket
        self.right = right
    }

    deinit { transport.release(ticket: ticket, right: right) }
}
