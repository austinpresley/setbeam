import AppKit
import ScreenCaptureKit
import SwiftUI
import SetbeamCore

/// The four Screen Recording states Setbeam can show. The chooser, Settings and the monitor read the same
/// value and offer the same action, so the requirement reads the same wherever it appears.
enum ScreenRecordingState: Equatable {
    /// Setbeam has not asked yet. The action shows macOS's own request.
    case notAsked
    /// macOS reports no access after a request. The action opens Privacy & Security.
    case off
    /// macOS now lists Setbeam as allowed, but this running copy still has no access until it reopens.
    case reopen
    case on

    var label: String {
        switch self {
        case .notAsked: return "Not asked"
        case .off: return "Off"
        case .reopen: return "Reopen"
        case .on: return "On"
        }
    }
    var actionTitle: String? {
        switch self {
        case .notAsked: return "Allow…"
        case .off: return "Open System Settings"
        case .reopen, .on: return nil
        }
    }
    static let name = "Screen Recording"
    static let symbol = "rectangle.dashed.badge.record"
    static let purpose = "Lets Setbeam capture the display or window you choose."
    static let reopenDetail = "Quit and reopen Setbeam to finish turning this on."

    /// Decides the state from what macOS reports. `probeSucceeded` is a live ScreenCaptureKit listing,
    /// which succeeds once access is granted even when this process's cached check has not caught up.
    static func resolve(preflight: Bool, requested: Bool, probeSucceeded: Bool) -> ScreenRecordingState {
        if preflight { return .on }
        if !requested { return .notAsked }
        return probeSucceeded ? .reopen : .off
    }
}

@MainActor final class ScreenRecordingAccess: ObservableObject {
    @Published private(set) var state: ScreenRecordingState = .notAsked
    private let defaults: UserDefaults
    private var probing = false
    static let requestedKey = "screenRecordingRequested"
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!

    init(defaults: UserDefaults) {
        self.defaults = defaults
        state = ScreenRecordingState.resolve(preflight: CGPreflightScreenCaptureAccess(), requested: requested, probeSucceeded: false)
    }

    private var requested: Bool { defaults.bool(forKey: Self.requestedKey) }

    /// Records that Setbeam asked macOS, from any path that called the system request.
    func noteRequested() {
        if !requested { defaults.set(true, forKey: Self.requestedKey) }
        refresh()
    }

    func refresh() {
        let preflight = CGPreflightScreenCaptureAccess()
        let next = ScreenRecordingState.resolve(preflight: preflight, requested: requested, probeSucceeded: state == .reopen)
        if next != state { state = next }
        // Only probe after a request, so the probe can never be the first thing to ask macOS.
        guard state == .off, !probing else { return }
        probing = true
        Task {
            let succeeded = (try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)) != nil
            probing = false
            let resolved = ScreenRecordingState.resolve(preflight: CGPreflightScreenCaptureAccess(), requested: requested, probeSucceeded: succeeded)
            if resolved != state { state = resolved }
        }
    }

    func performAction() {
        switch state {
        case .notAsked:
            _ = MacScreenCapture.requestPermission()
            noteRequested()
        case .off:
            NSWorkspace.shared.open(Self.settingsURL)
        case .reopen, .on: break
        }
    }
}

/// One row used in the chooser, Settings and the monitor. Only the surrounding layout differs.
struct ScreenRecordingStatusRow: View {
    @ObservedObject var access: ScreenRecordingAccess
    var showsPurpose = true
    var prominent = true
    var retry: (() -> Void)?

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: ScreenRecordingState.symbol).font(.system(size: 18))
                .foregroundStyle(.secondary).frame(width: 36, height: 36)
                .background(.primary.opacity(0.07), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(ScreenRecordingState.name).font(.callout.weight(.semibold))
                    ScreenRecordingBadge(state: access.state)
                }
                if access.state == .reopen {
                    Text(ScreenRecordingState.reopenDetail).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if showsPurpose {
                    Text(ScreenRecordingState.purpose).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let title = access.state.actionTitle {
                Button(title) { access.performAction() }
                    .buttonStyle(ProminenceButtonStyle(prominent: prominent))
                    .help(access.state == .notAsked ? "macOS shows its own request" : "Open Privacy & Security › Screen & System Audio Recording")
            }
            if let retry, access.state != .notAsked {
                Button(action: retry) { Image(systemName: "arrow.clockwise") }
                    .help("Try this source again").accessibilityLabel("Retry Now")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(ScreenRecordingState.name), \(access.state.label)")
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in access.refresh() }
        .task { access.refresh() }
    }
}

struct ScreenRecordingBadge: View {
    let state: ScreenRecordingState
    var body: some View {
        let tint: Color = switch state {
        case .on: SetbeamChrome.greenText
        case .off: .orange
        case .reopen: SetbeamChrome.amberText
        case .notAsked: .secondary
        }
        Label(state.label, systemImage: state == .on ? "checkmark" : state == .off ? "xmark" : state == .reopen ? "arrow.clockwise" : "circle.dashed")
            .labelStyle(.titleAndIcon).font(.caption2.weight(.semibold)).foregroundStyle(tint)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(tint.opacity(0.14), in: Capsule())
            .accessibilityHidden(true)
    }
}

private struct ProminenceButtonStyle: PrimitiveButtonStyle {
    let prominent: Bool
    func makeBody(configuration: Configuration) -> some View {
        if prominent { Button(configuration).buttonStyle(.borderedProminent) }
        else { Button(configuration).buttonStyle(.bordered) }
    }
}
