import AppKit
import Carbon.HIToolbox
import SwiftUI
import SetbeamCore

/// The system-wide Hold/Resume keys. A few fixed choices keep it predictable and free of
/// Accessibility access: Carbon hot keys deliver only the registered combination.
enum HoldShortcut: String, CaseIterable, Identifiable {
    case controlOptionH, controlOptionSpace, controlOptionCommandH, off
    static let standard = HoldShortcut.controlOptionH
    var id: String { rawValue }

    var keycaps: [String] {
        switch self {
        case .controlOptionH: return ["⌃", "⌥", "H"]
        case .controlOptionSpace: return ["⌃", "⌥", "Space"]
        case .controlOptionCommandH: return ["⌃", "⌥", "⌘", "H"]
        case .off: return []
        }
    }
    var title: String { self == .off ? "Off" : keycaps.joined() }
    var spokenTitle: String {
        switch self {
        case .controlOptionH: return "Control Option H"
        case .controlOptionSpace: return "Control Option Space"
        case .controlOptionCommandH: return "Control Option Command H"
        case .off: return "Off"
        }
    }

    fileprivate var carbon: (key: UInt32, modifiers: UInt32)? {
        let controlOption = UInt32(controlKey | optionKey)
        switch self {
        case .controlOptionH: return (UInt32(kVK_ANSI_H), controlOption)
        case .controlOptionSpace: return (UInt32(kVK_Space), controlOption)
        case .controlOptionCommandH: return (UInt32(kVK_ANSI_H), controlOption | UInt32(cmdKey))
        case .off: return nil
        }
    }
    /// Shown beside the menu item; the menu itself does not need to be open for the keys to work.
    var menuShortcut: KeyboardShortcut? {
        switch self {
        case .controlOptionH: return KeyboardShortcut("h", modifiers: [.control, .option])
        case .controlOptionSpace: return KeyboardShortcut(.space, modifiers: [.control, .option])
        case .controlOptionCommandH: return KeyboardShortcut("h", modifiers: [.control, .option, .command])
        case .off: return nil
        }
    }
}

/// Holds or resumes viewers from any application and confirms the observed result with a brief HUD.
/// It acts only while sharing, through the same path as the Hold button.
@MainActor final class HoldShortcutController {
    static let shared = HoldShortcutController()
    private weak var model: SessionModel?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let hud = HoldHUD()
    private var watch: Timer?

    func start(model: SessionModel) {
        self.model = model
        installHandler()
        register(model.holdShortcut)
    }

    func register(_ shortcut: HoldShortcut) {
        if let hotKey { UnregisterEventHotKey(hotKey); self.hotKey = nil }
        guard let model, let keys = shortcut.carbon else { model?.holdShortcutUnavailable = false; return }
        let id = EventHotKeyID(signature: OSType(0x5342_484C), id: 1) // "SBHL"
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(keys.key, keys.modifiers, id, GetApplicationEventTarget(), 0, &reference)
        if status == noErr { hotKey = reference }
        model.holdShortcutUnavailable = status != noErr
        SessionLog.shared.record("hold.shortcut", ["keys": shortcut.rawValue, "registered": status == noErr ? "yes" : "no"])
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            // Carbon delivers application hot keys on the main thread.
            MainActor.assumeIsolated { HoldShortcutController.shared.pressed() }
            return noErr
        }, 1, &spec, nil, &handler)
    }

    func pressed() {
        guard let model, model.state.sharing else { return }
        let presentation = model.audiencePresentation
        guard presentation.primaryEnabled, let target = presentation.primaryTarget else {
            hud.show(.busy, keys: model.holdShortcut.keycaps)
            return
        }
        hud.show(.pending(target), keys: model.holdShortcut.keycaps)
        model.performAudienceAction()
        follow(target, started: Date())
    }

    /// Shows the result only once the outgoing state is observed, never on request alone.
    private func follow(_ target: AudienceTarget, started: Date) {
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self, let model = self.model else { timer.invalidate(); return }
                let keys = model.holdShortcut.keycaps
                switch HoldHUD.Outcome(target: target, phase: model.audiencePresentation.phase,
                                       elapsed: Date().timeIntervalSince(started)) {
                case .waiting: return
                case .confirmed: self.hud.show(target == .hold ? .held : .live, keys: keys)
                case .problem: self.hud.show(.problem, keys: keys)
                }
                timer.invalidate()
            }
        }
    }
}

/// A non-activating HUD that never takes focus. Display and window capture already exclude
/// Setbeam's own windows, so it is never part of the shared picture.
@MainActor final class HoldHUD {
    enum State: Equatable { case pending(AudienceTarget), held, live, problem, busy }
    enum Outcome: Equatable {
        case waiting, confirmed, problem
        init(target: AudienceTarget, phase: AudiencePresentation.Phase, elapsed: TimeInterval) {
            switch (target, phase) {
            case (.hold, .holding), (.resume, .sharing): self = .confirmed
            case (_, .failedHold), (_, .failedResume), (_, .privateMonitoring), (_, .stopping): self = .problem
            default: self = elapsed > 10 ? .problem : .waiting
            }
        }
    }

    private var panel: NSPanel?
    private var hide: DispatchWorkItem?

    func show(_ state: State, keys: [String]) {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.contentView = NSHostingView(rootView: HoldHUDView(state: state, keys: keys))
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        if let frame = screen?.frame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - 100, y: frame.minY + frame.height * 0.25))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hide?.cancel()
        if case .pending = state { return }
        let work = DispatchWorkItem { [weak panel] in
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.35; panel?.animator().alphaValue = 0 },
                                                 completionHandler: { panel?.orderOut(nil) })
        }
        hide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (state == .problem ? 2.4 : 1.1), execute: work)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.sharingType = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return panel
    }
}

private struct HoldHUDView: View {
    let state: HoldHUD.State
    let keys: [String]

    var body: some View {
        VStack(spacing: 16) {
            symbol.frame(height: 64)
            HStack(spacing: 6) {
                ForEach(keys, id: \.self) { key in
                    Text(key).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 7).frame(minWidth: 28, minHeight: 26)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }.frame(width: 190, height: 190)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30))
            .environment(\.colorScheme, .dark)
            .padding(5)
            .accessibilityElement(children: .ignore).accessibilityLabel(label)
    }

    @ViewBuilder private var symbol: some View {
        switch state {
        case .pending: ProgressView().controlSize(.large).tint(.white)
        case .held: Image(systemName: "pause.fill").font(.system(size: 58, weight: .semibold)).foregroundStyle(SetbeamChrome.amber)
        case .live: Image(systemName: "play.fill").font(.system(size: 54, weight: .semibold)).foregroundStyle(.white)
        case .problem, .busy: Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 50)).foregroundStyle(.orange)
        }
    }

    private var label: String {
        switch state {
        case .pending(let target): return target == .hold ? "Applying Hold" : "Resuming sharing"
        case .held: return "On Hold"
        case .live: return "Sharing"
        case .problem: return "Not confirmed. Open Setbeam."
        case .busy: return "Sharing is changing. Try again shortly."
        }
    }
}

/// The menu bar icon doubles as the sharing tally: amber pause while held, a red dot while live.
enum MenuBarTally {
    static func image(sharing: Bool, held: Bool, requests: Bool) -> NSImage {
        if requests { return symbol("person.badge.clock") }
        guard sharing else { return symbol("rectangle.on.rectangle") }
        let size = NSSize(width: 26, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            let fill = held ? NSColor(srgbRed: 1, green: 0.62, blue: 0.04, alpha: 1) : NSColor(srgbRed: 0.88, green: 0.2, blue: 0.16, alpha: 1)
            fill.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5).fill()
            if held {
                NSColor(white: 0.12, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(x: 9, y: 4, width: 3, height: 8), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: 14, y: 4, width: 3, height: 8), xRadius: 1, yRadius: 1).fill()
            } else {
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: 9, y: 4, width: 8, height: 8)).fill()
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = held ? "Setbeam, on Hold" : "Setbeam, live"
        return image
    }

    private static func symbol(_ name: String) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "Setbeam") ?? NSImage()
        image.isTemplate = true
        return image
    }
}
