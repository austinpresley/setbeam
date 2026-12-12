import AppKit
import SwiftUI
import SetbeamCore

/// The menu bar panel: the picture first, one big action for the sharing state, the people
/// waiting or watching, the sources this Mac sees, then quick icons. Each control calls the same
/// model action as the main window, so the panel adds no second path for sharing or Hold.
struct MenuBarPanel: View {
    @ObservedObject var model: SessionModel
    @ObservedObject var updater: AppUpdater
    @ObservedObject var player: NativePreview
    @Environment(\.openSettings) private var openSettings
    @State private var panel: NSWindow?
    @State private var pictureHovered = false
    @State private var height: CGFloat = 0

    private var sharing: AudiencePresentation { model.audiencePresentation }
    private var showsSharingRow: Bool { sharing.phase != .privateMonitoring || model.canStopSharing }
    private var showsPeople: Bool { model.state.sharing || !model.pendingViewers.isEmpty }

    var body: some View {
        VStack(spacing: 12) {
            header
            picture
            if showsSharingRow { sharingRow } else if model.setup != nil { goLive }
            if showsPeople { people }
            divider
            sources
            quickActions
            if let result = model.menuBarFrameResult { frameResult(result) }
        }.padding(12).frame(width: MenuBarStyle.width)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0; fit() }
            .background(PanelWindowReader { panel = $0; fit() })
            .task { model.refreshCaptureDevices() }
    }

    /// The menu bar window grows with its content but does not shrink by itself, so the panel
    /// follows the content height with its top edge fixed under the menu bar.
    private func fit() {
        guard let panel, height > 0 else { return }
        let target = panel.frameRect(forContentRect: NSRect(x: 0, y: 0, width: panel.frame.width, height: height)).height
        guard abs(panel.frame.height - target) > 0.5 else { return }
        var frame = panel.frame
        frame.origin.y += frame.height - target
        frame.size.height = target
        panel.setFrame(frame, display: true, animate: false)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if let version = updater.waitingVersion {
                ChromeIconButton("Update available: \(version)", symbol: "arrow.down.circle.fill", size: 28, height: 28, iconSize: 14) {
                    close(); updater.checkForUpdates()
                }.foregroundStyle(SetbeamChrome.blue)
            }
            ChromeIconButton("Open Setbeam", symbol: "macwindow", size: 28, height: 28, iconSize: 14) { openMain() }
            ChromeIconButton("Settings", symbol: "gearshape", size: 28, height: 28, iconSize: 14) {
                close(); NSApp.activate(ignoringOtherApps: true); openSettings()
            }
            ChromeIconButton("Quit Setbeam", symbol: "power", size: 28, height: 28, iconSize: 14,
                             hint: model.state.sharing ? "Quit Setbeam. Asks first, because quitting ends sharing." : "Quit Setbeam") {
                close(); NSApp.terminate(nil)
            }
        }.foregroundStyle(.secondary)
    }

    private var subtitle: String {
        guard let setup = model.setup else { return model.statusLabel }
        return model.localReady ? model.sourceLabel : "\(model.statusLabel) · \(setup.name)"
    }

    // MARK: Picture

    /// The same feed as the main window, drawn by another layer only while the panel is open.
    /// Hold looks the way it does in the main window: desaturated, veiled, with the play control.
    private var picture: some View {
        let held = sharing.confirmedHold
        let action = held || sharing.phase == .sharing
        return ZStack {
            MonitorStyle.stage.contentShape(Rectangle())
                .onTapGesture(count: 2) { openMain() }
                .help(model.setup == nil ? "Choose a source below" : "Double-click to open Setbeam")
            if player.pictureSize != nil {
                PictureView(player: player).saturation(held ? 0.55 : 1).allowsHitTesting(false)
                    .accessibilityLabel(model.setup?.kind == .sample ? "Sample media" : "Live picture")
                if held { Color.black.opacity(0.36).allowsHitTesting(false).accessibilityHidden(true) }
            }
            if !model.localReady || player.pictureSize == nil { pictureStatus }
            if action && player.pictureSize != nil {
                pictureAction.opacity(held || pictureHovered ? 1 : 0)
                    .allowsHitTesting(held || pictureHovered)
            }
        }.frame(width: MenuBarStyle.pictureWidth, height: MenuBarStyle.pictureHeight)
            .clipShape(RoundedRectangle(cornerRadius: MenuBarStyle.corner))
            .overlay { RoundedRectangle(cornerRadius: MenuBarStyle.corner).strokeBorder(.white.opacity(0.08), lineWidth: 1) }
            .overlay(alignment: .topLeading) {
                if model.setup?.kind == .sample {
                    Label("SAMPLE", systemImage: "play.rectangle").font(.system(size: 9, weight: .bold)).tracking(0.6)
                        .foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 4)).padding(8)
                        .accessibilityLabel("Sample media")
                }
            }
            .onHover { pictureHovered = $0 }
            .animation(.easeOut(duration: 0.15), value: pictureHovered)
    }

    @ViewBuilder private var pictureStatus: some View {
        if player.pictureSize != nil { Color.black.opacity(0.6).allowsHitTesting(false) }
        VStack(spacing: 8) {
            if model.setup == nil {
                Image(systemName: "arrow.down.circle").font(.system(size: 26, weight: .light))
            } else if model.busy || model.connectingToPicture || model.state.sourceAvailable {
                ProgressView().controlSize(.small).tint(.white)
            } else {
                Image(systemName: "cable.connector").font(.system(size: 24, weight: .light))
            }
            Text(model.setup == nil ? "Pick a source" : model.recoveryTitle).font(.system(size: 11, weight: .medium))
                .multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 16)
        }.foregroundStyle(.white.opacity(0.7)).allowsHitTesting(false)
            .accessibilityElement(children: .combine)
    }

    private var pictureAction: some View {
        Button { model.performAudienceAction() } label: {
            Image(systemName: sharing.primarySymbol).font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.white).frame(width: 48, height: 48)
                .background(.black.opacity(0.53), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.2), lineWidth: 1) }
                .contentShape(Circle())
        }.buttonStyle(.plain).disabled(!sharing.primaryEnabled)
            .help(sharing.primaryHelp).accessibilityLabel(sharing.primaryTitle)
    }

    // MARK: Sharing

    private var goLive: some View {
        Button { model.startSharing() } label: {
            HStack(spacing: 8) {
                Circle().strokeBorder(model.canShare ? .white : SetbeamChrome.red, lineWidth: 2).frame(width: 12, height: 12)
                Text("Go Live").font(.system(size: 14, weight: .bold))
            }.foregroundStyle(model.canShare ? Color.white : .secondary)
                .frame(maxWidth: .infinity, minHeight: MenuBarStyle.bigButton)
                .background(model.canShare ? SetbeamChrome.red : .primary.opacity(0.06), in: RoundedRectangle(cornerRadius: MenuBarStyle.corner))
                .contentShape(RoundedRectangle(cornerRadius: MenuBarStyle.corner))
        }.buttonStyle(PressStyle()).disabled(!model.canShare)
            .help(model.canShare ? "Start sharing this picture with viewers" : "Go Live is available once the picture is showing")
            .accessibilityHint("Starts sharing. Viewers join from the codes in Setbeam.")
    }

    private var sharingRow: some View {
        HStack(spacing: 8) {
            if model.state.sharing { holdButton }
            else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(sharing.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, minHeight: MenuBarStyle.bigButton)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: MenuBarStyle.corner))
                    .accessibilityElement(children: .combine)
            }
            Button { model.stopSharing() } label: {
                Image(systemName: "stop.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(SetbeamChrome.red)
                    .frame(width: MenuBarStyle.bigButton, height: MenuBarStyle.bigButton)
                    .background(SetbeamChrome.red.opacity(0.14), in: RoundedRectangle(cornerRadius: MenuBarStyle.corner))
                    .contentShape(RoundedRectangle(cornerRadius: MenuBarStyle.corner))
            }.buttonStyle(PressStyle()).disabled(!model.canStopSharing).opacity(model.canStopSharing ? 1 : 0.4)
                .help("Stop Sharing. End viewer access. Your local monitor continues.")
                .accessibilityLabel("Stop Sharing")
        }
    }

    /// Hold while live, Resume while held. The keycaps say the same keys work from any app.
    private var holdButton: some View {
        let resume = sharing.primaryTarget == .resume
        let tint = sharing.needsAttention ? Color.orange : resume ? SetbeamChrome.green : SetbeamChrome.amber
        return Button { model.performAudienceAction() } label: {
            HStack(spacing: 10) {
                Group {
                    if sharing.isChanging { ProgressView().controlSize(.small) }
                    else { Image(systemName: sharing.needsAttention ? "exclamationmark.triangle.fill" : sharing.primarySymbol) }
                }.font(.system(size: 15, weight: .bold)).frame(width: 20)
                Text(holdTitle).font(.system(size: 14, weight: .bold)).lineLimit(1)
                Spacer(minLength: 4)
                if !model.holdShortcut.keycaps.isEmpty && !sharing.isChanging {
                    HStack(spacing: 2) {
                        ForEach(model.holdShortcut.keycaps, id: \.self) { key in
                            Text(key).font(.system(size: 10, weight: .semibold)).frame(minWidth: 16, minHeight: 18)
                                .padding(.horizontal, key.count > 1 ? 4 : 0)
                                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                        }
                    }.foregroundStyle(.secondary).accessibilityHidden(true)
                }
            }.foregroundStyle(resume ? SetbeamChrome.greenText : sharing.needsAttention ? Color.orange : SetbeamChrome.amberText)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: MenuBarStyle.bigButton)
                .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: MenuBarStyle.corner))
                .contentShape(RoundedRectangle(cornerRadius: MenuBarStyle.corner))
        }.buttonStyle(PressStyle()).disabled(!sharing.primaryEnabled)
            .help(model.holdShortcut == .off ? sharing.primaryHelp : "\(sharing.primaryHelp) Works from any app with \(model.holdShortcut.title).")
            .accessibilityLabel(sharing.isChanging ? sharing.title : sharing.primaryTitle)
            .accessibilityHint(model.holdShortcut == .off ? sharing.primaryHelp : "\(sharing.primaryHelp) Shortcut: \(model.holdShortcut.spokenTitle).")
    }

    /// Short words fit beside the keycaps; the accessibility label keeps the full title.
    private var holdTitle: String {
        if sharing.isChanging { return sharing.title }
        switch sharing.phase {
        case .failedHold, .failedResume: return "Retry"
        default: return sharing.primaryTarget == .resume ? "Resume" : "Hold"
        }
    }

    // MARK: People

    private var people: some View {
        VStack(spacing: 6) {
            ForEach(model.pendingViewers.prefix(MenuBarStyle.visibleRequests)) { viewer in
                ViewerRequestRow(model: model, viewer: viewer, framed: true)
            }
            peopleSummary
        }
    }

    private var peopleSummary: some View {
        let joined = model.admittedViewers
        let extraRequests = max(0, model.pendingViewers.count - MenuBarStyle.visibleRequests)
        return Button { show(.viewers) } label: {
            HStack(spacing: 8) {
                if joined.isEmpty {
                    Image(systemName: "qrcode").font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 28, height: 28)
                    Text("Invite").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                } else {
                    HStack(spacing: -8) {
                        ForEach(joined.prefix(MenuBarStyle.visibleAvatars)) { viewer in
                            ViewerAvatar(viewer: viewer, holding: sharing.confirmedHold, size: 22)
                        }
                    }
                    if joined.count > MenuBarStyle.visibleAvatars {
                        Text("+\(joined.count - MenuBarStyle.visibleAvatars)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if extraRequests > 0 {
                    Label("\(extraRequests)", systemImage: "hand.raised.fill").foregroundStyle(SetbeamChrome.amberText)
                }
                Label("\(joined.count)", systemImage: "person.2.fill")
                Label("\(model.verifiedViewers)", systemImage: "play.fill").foregroundStyle(model.verifiedViewers > 0 ? SetbeamChrome.greenText : .secondary)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary)
            }.font(.system(size: 11, weight: .semibold)).monospacedDigit().labelStyle(TightLabel())
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8).frame(minHeight: 40)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(PressStyle())
            .help(joined.isEmpty ? "Show the invitation codes and people" : "\(joined.count) joined · \(model.verifiedViewers) playing · Show people")
            .accessibilityLabel("People")
            .accessibilityValue("\(joined.count) joined, \(model.verifiedViewers) playing\(model.pendingViewers.isEmpty ? "" : ", \(model.pendingViewers.count) waiting")")
    }

    // MARK: Sources

    private var divider: some View { Rectangle().fill(.primary.opacity(0.08)).frame(height: 1) }

    /// Found sources as icons, the current one ringed. Switching while sharing still holds viewers.
    private var sources: some View {
        let tiles = FoundSources.tiles(model, limit: MenuBarStyle.visibleSources, includeCurrent: true)
        return HStack(spacing: 6) {
            ForEach(tiles) { tile in
                Button { tile.action() } label: { MenuBarSourceIcon(tile: tile) }
                    .buttonStyle(PressStyle()).disabled(model.busy && !tile.current)
                    .help(sourceHelp(tile)).accessibilityLabel(tile.accessibilityLabel)
                    .accessibilityAddTraits(tile.current ? .isSelected : [])
            }
            if model.setup?.kind != .sample && tiles.count < MenuBarStyle.visibleSources {
                Button { model.openSample() } label: {
                    MenuBarSourceIcon(tile: FoundSource(id: "sample", name: "Sample", symbol: "play.rectangle", help: "") {})
                }.buttonStyle(PressStyle()).disabled(model.busy)
                    .help(model.state.sharing ? "Play sample media. Switching puts viewers on Hold until you resume." : "Play sample media")
                    .accessibilityLabel("Play sample media")
            }
            Spacer(minLength: 0)
            Button { openMain(); model.openSources() } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                    .frame(width: MenuBarStyle.sourceIcon, height: MenuBarStyle.sourceIcon)
                    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(PressStyle()).disabled(model.busy)
                .help("More sources: windows, wireless and stream addresses").accessibilityLabel("More sources")
        }
    }

    private func sourceHelp(_ tile: FoundSource) -> String {
        if tile.current { return "\(tile.name) · Current source" }
        return model.state.sharing ? "\(tile.help) Switching puts viewers on Hold until you resume." : tile.help
    }

    // MARK: Quick actions

    private var quickActions: some View {
        HStack(spacing: 0) {
            MenuBarToggle(title: model.localMuted ? "Unmute this Mac" : "Mute this Mac",
                          symbol: model.localMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", on: !model.localMuted,
                          hint: "Sound on this Mac only. Viewers are not affected.") { model.toggleLocalSound() }
                .disabled(model.preview == nil)
            Spacer(minLength: 0)
            MenuBarToggle(title: model.pipVisible ? "Hide floating preview" : "Show floating preview",
                          symbol: "pip", on: model.pipVisible, hint: "A small always-on-top picture. Closing it keeps monitoring.") { model.togglePiP() }
                .disabled(model.preview == nil)
            Spacer(minLength: 0)
            // A save icon, so the camera keeps one meaning: attach a frame in chat.
            MenuBarToggle(title: "Save local frame", symbol: "square.and.arrow.down", on: false,
                          hint: "Save the local picture as an image. The result shows here.") { model.saveFrame(fromMenuBar: true) }
                .disabled(model.setup == nil)
            Spacer(minLength: 0)
            MenuBarToggle(title: "Chat", symbol: "bubble.left.and.bubble.right.fill", on: false, badge: model.chatUnreadCount,
                          hint: model.chatUnreadCount > 0 ? "\(model.chatUnreadCount) unread · Show chat" : "Show chat") { show(.chat) }
            Spacer(minLength: 0)
            MenuBarToggle(title: "Join codes", symbol: "qrcode", on: false, hint: "Open the Wi-Fi and Watch codes in their own window") {
                model.showJoinCodeWindow()
            }.disabled(!model.state.sharing && model.wifiSSID.isEmpty)
            Spacer(minLength: 0)
            MenuBarToggle(title: model.copiedLink ? "Link copied" : "Copy viewing link", symbol: model.copiedLink ? "checkmark" : "link",
                          on: model.copiedLink, onTint: SetbeamChrome.admit, hint: "Copy the viewing link") { model.copyLink() }
                .disabled(model.viewingInvitation == nil)
        }
    }

    /// The Save local frame result, shown where the save started.
    private func frameResult(_ result: FrameSaveResult) -> some View {
        HStack(spacing: 8) {
            switch result {
            case .saved(let url):
                Image(systemName: "checkmark.circle.fill").foregroundStyle(SetbeamChrome.greenText).accessibilityHidden(true)
                Text(url.lastPathComponent).font(.caption).lineLimit(1).truncationMode(.middle)
                    .accessibilityLabel("Saved \(url.lastPathComponent)")
                Spacer(minLength: 4)
                Button("Show in Finder") { close(); NSWorkspace.shared.activateFileViewerSelecting([url]) }.controlSize(.small)
            case .noPicture:
                Image(systemName: "exclamationmark.circle").foregroundStyle(SetbeamChrome.amberText).accessibilityHidden(true)
                Text("No picture to save yet").font(.caption)
                Spacer(minLength: 4)
                Button("Try Again") { model.saveFrame(fromMenuBar: true) }.controlSize(.small).disabled(!model.localReady)
            case .writeFailed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(true)
                Text("Couldn't write there").font(.caption)
                Spacer(minLength: 4)
                Button("Choose Another…") { model.saveFrame(fromMenuBar: true) }.controlSize(.small)
            }
            Button { model.menuBarFrameResult = nil } label: { Image(systemName: "xmark").font(.caption2) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Dismiss").accessibilityLabel("Dismiss save result")
        }.padding(.horizontal, 10).frame(minHeight: 32)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityElement(children: .contain).accessibilityLabel("Save local frame result")
    }

    // MARK: Navigation

    private func close() { panel?.close() }
    private func openMain() { close(); model.reopenMonitor() }
    private func show(_ section: SharingSection) { close(); model.reopenMonitor(); model.showSharing(section) }
}

enum MenuBarStyle {
    static let width: CGFloat = 320
    static let pictureWidth: CGFloat = width - 24
    static let pictureHeight: CGFloat = (pictureWidth * 9 / 16).rounded()
    static let corner: CGFloat = 12
    static let bigButton: CGFloat = 44
    static let sourceIcon: CGFloat = 40
    static let toggle: CGFloat = 36
    static let visibleSources = 5
    static let visibleRequests = 2
    static let visibleAvatars = 5
}

/// A found source as one icon. The current source is ringed in green; the last working one has a clock.
private struct MenuBarSourceIcon: View {
    let tile: FoundSource
    var body: some View {
        Image(systemName: tile.artwork ?? tile.symbol).font(.system(size: 16, weight: .regular))
            .foregroundStyle(tile.current ? SetbeamChrome.greenText : .primary.opacity(0.8))
            .frame(width: MenuBarStyle.sourceIcon, height: MenuBarStyle.sourceIcon)
            .background(tile.current ? SetbeamChrome.green.opacity(0.16) : .primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if tile.current { RoundedRectangle(cornerRadius: 10).strokeBorder(SetbeamChrome.green, lineWidth: 1.5) }
            }
            .overlay(alignment: .topTrailing) {
                if tile.last {
                    Image(systemName: "clock.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                        .background(Circle().fill(.background).padding(-1)).offset(x: 3, y: -3)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// A Control Center-style round icon. `on` fills it, like the LIVE menu's tiles.
private struct MenuBarToggle: View {
    let title: String
    let symbol: String
    let on: Bool
    var onTint = SetbeamChrome.blue
    var badge = 0
    let hint: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium))
                .foregroundStyle(on ? Color.white : .primary.opacity(0.85))
                .frame(width: MenuBarStyle.toggle, height: MenuBarStyle.toggle)
                .background(on ? onTint : .primary.opacity(hovered && enabled ? 0.14 : 0.08), in: Circle())
                .overlay(alignment: .topTrailing) {
                    if badge > 0 { ChromeBadge(count: badge).offset(x: 4, y: -3) }
                }
                .contentShape(Circle())
        }.buttonStyle(PressStyle()).opacity(enabled ? 1 : 0.38)
            .onHover { hovered = $0 }
            .help(hint).accessibilityLabel(title).accessibilityHint(hint)
            .accessibilityValue(badge > 0 ? "\(badge) unread" : "")
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.font(.system(size: 9)); configuration.title }
    }
}

/// The panel window, so actions that bring Setbeam forward can close the panel first.
private struct PanelWindowReader: NSViewRepresentable {
    let found: (NSWindow?) -> Void
    func makeNSView(context: Context) -> NSView { Anchor(found: found) }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class Anchor: NSView {
        let found: (NSWindow?) -> Void
        init(found: @escaping (NSWindow?) -> Void) { self.found = found; super.init(frame: .zero) }
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let window = window
            DispatchQueue.main.async { self.found(window) }
        }
    }
}

/// The menu bar icon is the sharing tally: an outlined monitor while private, red while live,
/// amber pause while held, orange while output is unconfirmed. Waiting viewers add an amber count.
enum MenuBarTally {
    enum State: Equatable { case idle, changing, live, held, attention }

    static func state(_ sharing: AudiencePresentation) -> State {
        if sharing.needsAttention { return .attention }
        if sharing.isChanging { return .changing }
        if sharing.confirmedHold { return .held }
        return sharing.phase == .sharing ? .live : .idle
    }

    static func image(_ state: State, requests: Int) -> NSImage {
        if state == .idle && requests == 0 { return idle() }
        let tally = NSSize(width: 26, height: 16)
        let count = requests > 0 ? min(requests, 9) : 0
        let badgeWidth: CGFloat = count > 0 ? 19 : 0
        let image = NSImage(size: NSSize(width: tally.width + badgeWidth, height: tally.height), flipped: false) { _ in
            let body = NSRect(origin: .zero, size: tally).insetBy(dx: 1, dy: 1)
            switch state {
            case .idle, .changing:
                NSColor(white: 0.55, alpha: 1).setFill()
                NSBezierPath(roundedRect: body, xRadius: 5, yRadius: 5).fill()
                NSColor.white.setStroke()
                let ring = NSBezierPath(ovalIn: NSRect(x: 9.75, y: 4.75, width: 6.5, height: 6.5)); ring.lineWidth = 1.5; ring.stroke()
            case .live:
                color(0xd62f25).setFill()
                NSBezierPath(roundedRect: body, xRadius: 5, yRadius: 5).fill()
                NSColor.white.setFill()
                NSBezierPath(ovalIn: NSRect(x: 9, y: 4, width: 8, height: 8)).fill()
            case .held:
                color(0xff9f0a).setFill()
                NSBezierPath(roundedRect: body, xRadius: 5, yRadius: 5).fill()
                color(0x2b1a00).setFill()
                NSBezierPath(roundedRect: NSRect(x: 9, y: 4, width: 3, height: 8), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(roundedRect: NSRect(x: 14, y: 4, width: 3, height: 8), xRadius: 1, yRadius: 1).fill()
            case .attention:
                color(0xf07800).setFill()
                NSBezierPath(roundedRect: body, xRadius: 5, yRadius: 5).fill()
                NSColor.white.setFill()
                NSBezierPath(roundedRect: NSRect(x: 12, y: 6.5, width: 2, height: 6), xRadius: 1, yRadius: 1).fill()
                NSBezierPath(ovalIn: NSRect(x: 12, y: 3, width: 2, height: 2)).fill()
            }
            if count > 0 {
                let badge = NSRect(x: tally.width + 3, y: 0, width: 16, height: 16).insetBy(dx: 0.5, dy: 0.5)
                color(0xff9f0a).setFill()
                NSBezierPath(ovalIn: badge).fill()
                let text = NSAttributedString(string: "\(count)", attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold), .foregroundColor: color(0x2b1a00)])
                let size = text.size()
                text.draw(at: NSPoint(x: badge.midX - size.width / 2, y: badge.midY - size.height / 2))
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = description(state, requests: requests)
        return image
    }

    static func description(_ state: State, requests: Int) -> String {
        let base: String
        switch state {
        case .idle: base = "Setbeam, private"
        case .changing: base = "Setbeam, changing"
        case .live: base = "Setbeam, live"
        case .held: base = "Setbeam, on Hold"
        case .attention: base = "Setbeam, sharing needs attention"
        }
        return requests > 0 ? "\(base), \(requests) waiting to join" : base
    }

    /// A monitor holding the Go Live ring, drawn as a template so it matches the menu bar.
    private static func idle() -> NSImage {
        let image = NSImage(size: NSSize(width: 20, height: 16), flipped: false) { _ in
            NSColor.black.setStroke()
            let screen = NSBezierPath(roundedRect: NSRect(x: 1.75, y: 3.75, width: 16.5, height: 11), xRadius: 2.5, yRadius: 2.5)
            screen.lineWidth = 1.5; screen.stroke()
            let ring = NSBezierPath(ovalIn: NSRect(x: 7.25, y: 6.5, width: 5.5, height: 5.5)); ring.lineWidth = 1.5; ring.stroke()
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 6, y: 0.5, width: 8, height: 1.5), xRadius: 0.75, yRadius: 0.75).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Setbeam, private"
        return image
    }

    private static func color(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}
