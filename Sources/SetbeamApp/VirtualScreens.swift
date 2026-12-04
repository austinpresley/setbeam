import AppKit
import SetbeamCore
import SetbeamVirtualDisplay

/// The screens Setbeam adds to this Mac. Each lives as long as its `SBVirtualScreen`; macOS
/// removes it when Setbeam releases it or exits, and moves its windows to the remaining displays.
/// Once added, a screen is an ordinary display source: capture, preview and sharing are unchanged.
@MainActor final class VirtualScreens: ObservableObject {
    static let shared = VirtualScreens()

    struct Hosted: Identifiable {
        let id: String
        let spec: VirtualScreenSpec
        let screen: SBVirtualScreen
    }

    @Published private(set) var screens: [Hosted] = []
    let supported = SBVirtualScreen.isSupported()
    private var windowObserver: NSObjectProtocol?

    private init() {
        // Nobody can see one of these screens, so Setbeam's own windows never stay on it.
        windowObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeScreenNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? NSWindow else { return }
            MainActor.assumeIsolated { VirtualScreens.shared.keepVisible(window) }
        }
    }

    func spec(for displayID: String?) -> VirtualScreenSpec? {
        guard let displayID else { return nil }
        return screens.first { $0.id.caseInsensitiveCompare(displayID) == .orderedSame }?.spec
    }

    /// Adds the screen, or returns the one already made for this spec, and waits until AppKit lists it.
    func create(_ spec: VirtualScreenSpec) async throws -> String {
        if let existing = screens.first(where: { $0.spec == spec }) { return existing.id }
        let size = spec.sizeInMillimeters
        let failed = SetbeamError.unavailable("This Mac could not add a screen. Choose another source.")
        guard supported,
              let screen = SBVirtualScreen(name: spec.systemName, vendorID: VirtualScreenSpec.vendorID, productID: spec.productID,
                                           serial: spec.serial, pixelsWide: UInt(spec.pixelWidth), pixelsHigh: UInt(spec.pixelHeight),
                                           hiDPI: spec.hiDPI, sizeInMillimeters: CGSize(width: size.width, height: size.height)) else {
            SessionLog.shared.record("screen.add.failed", ["step": supported ? SBVirtualScreen.lastFailure() : "unsupported"])
            throw failed
        }
        // macOS registers the display, and then AppKit lists it, shortly after creation.
        var id: String?
        for _ in 0..<40 {
            id = MacDisplay.identity(screen.displayID)
            if let id, MacDisplay.connected().contains(where: { $0.id == id }) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let id, MacDisplay.connected().contains(where: { $0.id == id }) else {
            SessionLog.shared.record("screen.add.failed", ["step": id == nil ? "identity" : "listing"])
            throw SetbeamError.unavailable("The new screen did not appear. Try again, or choose another source.")
        }
        screens.append(Hosted(id: id, spec: spec, screen: screen))
        SessionLog.shared.record("screen.added", ["pixels": "\(spec.pixelWidth)x\(spec.pixelHeight)"])
        keepMenuBar(off: screen.displayID)
        return id
    }

    func remove(_ id: String) {
        guard screens.contains(where: { $0.id == id }) else { return }
        screens.removeAll { $0.id == id }
        SessionLog.shared.record("screen.removed")
    }

    private func isHosted(_ screen: NSScreen?) -> Bool {
        guard let number = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return false }
        return screens.contains { $0.screen.displayID == CGDirectDisplayID(number.uint32Value) }
    }

    /// Moves a titled Setbeam window back to a screen someone can see. Borderless panels, such as
    /// the shared display pointers, may belong on the selected screen and stay where they are.
    private func keepVisible(_ window: NSWindow) {
        guard window.styleMask.contains(.titled), isHosted(window.screen),
              let visible = NSScreen.screens.first(where: { !isHosted($0) }) else { return }
        let area = visible.visibleFrame
        var frame = window.frame
        frame.size = CGSize(width: min(frame.width, area.width), height: min(frame.height, area.height))
        frame.origin = CGPoint(x: area.midX - frame.width / 2, y: area.midY - frame.height / 2)
        window.setFrame(frame, display: true)
    }

    /// A new display can become the main display, taking the menu bar and Dock where nobody sees
    /// them. With another display attached, that one stays main. A Mac without a monitor keeps
    /// the new screen as its only display.
    private func keepMenuBar(off display: CGDirectDisplayID) {
        guard CGDisplayIsMain(display) != 0 else { return }
        var count: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return }
        let hosted = Set(screens.map(\.screen.displayID))
        guard let other = ids.prefix(Int(count)).first(where: { !hosted.contains($0) }) else { return }
        let shift = CGDisplayBounds(other).origin
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return }
        for id in ids.prefix(Int(count)) {
            let origin = CGDisplayBounds(id).origin
            CGConfigureDisplayOrigin(config, id, Int32(origin.x - shift.x), Int32(origin.y - shift.y))
        }
        if CGCompleteDisplayConfiguration(config, .forSession) != .success { CGCancelDisplayConfiguration(config) }
    }
}

extension VirtualScreenSpec {
    var symbol: String {
        switch preset {
        case .iPad11, .iPad13: orientation == .portrait ? "ipad" : "ipad.landscape"
        case .macBook: "laptopcomputer"
        case .iPhone: orientation == .portrait ? "iphone" : "iphone.landscape"
        case .tv: "tv"
        case nil: "rectangle.dashed"
        }
    }
}
