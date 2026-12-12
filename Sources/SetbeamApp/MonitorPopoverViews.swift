import AppKit
import SwiftUI
import SetbeamCore

enum SourcePopoverPage { case sources, address, details, newScreen, customScreen }

/// The source button opens the sources this Mac sees as pictures, so switching is one click.
/// Switching while sharing still puts viewers on Hold until the operator resumes.
struct MonitorSourcePopover: View {
    @ObservedObject var model: SessionModel
    @Binding var page: SourcePopoverPage
    let dismiss: () -> Void
    @StateObject private var displayPreviews = DisplaySourcePreviews()

    var body: some View {
        Group {
            switch page {
            case .sources, .address: sources
            case .details: SourceDetailsView(model: model, back: { page = .sources }, editAddress: { page = .address }).id(model.setup?.id)
            case .newScreen: NewScreenPicker(model: model, back: { page = .sources }, custom: { page = .customScreen }, done: dismiss)
            case .customScreen: CustomScreenView(model: model, back: { page = .newScreen }, done: dismiss)
            }
        }.environment(\.colorScheme, .dark)
            .background(DarkPopoverAppearance().frame(width: 0, height: 0))
    }

    private var tiles: [FoundSource] { FoundSources.tiles(model, limit: 4, includeCurrent: true) }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 12) {
            SessionTitleField(model: model, focusRequest: model.renameSessionRequest, showsCaption: true)
            HStack(spacing: 10) {
                ForEach(tiles) { tile in
                    Button { tile.action(); if !tile.current { dismiss() } } label: {
                        FoundSourceTile(tile: tile, previews: displayPreviews, width: 128)
                    }.buttonStyle(SourceTileStyle()).disabled(model.busy && !tile.current)
                        .help(tile.current ? "Current source" : tile.help).accessibilityLabel(tile.accessibilityLabel)
                        .overlay(alignment: .topTrailing) {
                            if let id = tile.madeScreen { RemoveScreenButton { model.removeScreen(id) }.disabled(model.busy) }
                        }
                }
                if VirtualScreens.shared.supported {
                    Button { page = .newScreen } label: { NewScreenTile(width: 128) }
                        .buttonStyle(SourceTileStyle()).disabled(model.busy)
                        .help("Add a screen shaped like a viewer's device").accessibilityLabel("New screen")
                }
            }
            HStack(spacing: 8) {
                ForEach(SourceCategory.allCases) { category in
                    RoundIconButton(title: category.name, symbol: category.symbol, size: 32) { model.openSources(category: category) }
                }
                RoundIconButton(title: "Stream address", symbol: "link", size: 32, selected: page == .address) {
                    if page == .address { page = .sources } else { model.openNetworkSource() }
                }
                if model.setup?.kind != .sample {
                    RoundIconButton(title: "Play sample media", symbol: "play.rectangle", size: 32) { model.openSample(); dismiss() }
                        .disabled(model.busy)
                }
                Spacer(minLength: 8)
                if model.state.sharing { HoldOnSwitchNote() }
                RoundIconButton(title: "Source settings", symbol: "slider.horizontal.3", size: 32) {
                    model.prepareSourceDetails(); page = .details
                }.disabled(model.setup == nil || model.setup?.kind == .sample || model.busy)
            }.disabled(model.busy && model.setup == nil)
            if page == .address {
                StreamAddressEntry(model: model, done: dismiss)
            }
        }.padding(14).frame(minWidth: 420)
            .task { model.refreshCaptureDevices() }
            .task(id: model.screenDisplays.map(\.id)) {
                while !Task.isCancelled {
                    await displayPreviews.refresh(displays: Array(model.screenDisplays.prefix(4)), monitoredDisplayID: nil)
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                }
            }
            .onDisappear { displayPreviews.clear() }
    }
}

/// One field for an RTSP address. Return tries the picture; name, Source Wi-Fi and Remember wait in
/// Source Details. Typing mistakes show before connecting, and the Hold note stays while sharing.
struct StreamAddressEntry: View {
    @ObservedObject var model: SessionModel
    let done: () -> Void
    @State private var address = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                TextField("rtsp://source:port/path", text: $address)
                    .textFieldStyle(.roundedBorder).font(.system(.callout, design: .monospaced))
                    .focused($focused).onSubmit(connect)
                    .accessibilityLabel("Stream address")
                    .accessibilityHint("Press Return to connect")
                Button(action: connect) {
                    Image(systemName: "return").font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 22)
                }.buttonStyle(.borderedProminent).disabled(trimmed.isEmpty || model.busy)
                    .help("Connect (Return)").accessibilityLabel("Connect")
            }
            note
        }.onAppear { address = StreamAddressCheck.withoutCredentials(model.savedNetworkURL); DispatchQueue.main.async { focused = true } }
            .onChange(of: model.streamAddressRequest) { _, _ in address = StreamAddressCheck.withoutCredentials(model.savedNetworkURL); focused = true }
            .onChange(of: address) { _, _ in problem = nil }
    }

    @ViewBuilder private var note: some View {
        if let message = problem ?? StreamAddressCheck.typingProblem(trimmed) {
            Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                .font(.caption).accessibilityLabel("Problem: \(message)")
        } else if model.state.sharing {
            Label("Viewers stay on Hold until you resume", systemImage: "pause.circle.fill")
                .font(.caption).foregroundStyle(SetbeamChrome.amberText)
        } else {
            Label("Saved in Keychain once the picture appears", systemImage: "key")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var trimmed: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func connect() {
        guard !trimmed.isEmpty, !model.busy else { return }
        if let message = StreamAddressCheck.problem(trimmed) { problem = message; return }
        let resolved = StreamAddressCheck.carryingCredentials(trimmed, from: model.savedNetworkURL)
        model.connectStreamAddress(resolved, keepingSetup: resolved == model.editableNetworkAddress)
        done()
    }
}

/// Address checks shown next to the field, before any connection is tried.
enum StreamAddressCheck {
    /// A scheme that is clearly not RTSP, caught while typing.
    static func typingProblem(_ address: String) -> String? {
        guard let range = address.range(of: "://") else { return nil }
        let scheme = address[..<range.lowerBound].lowercased()
        return ["rtsp", "rtsps"].contains(scheme) ? nil : "Starts with rtsp://"
    }
    /// The address without its user name and password, for showing or editing on screen.
    static func withoutCredentials(_ address: String) -> String {
        guard var components = URLComponents(string: address), components.user != nil || components.password != nil else { return address }
        components.user = nil; components.password = nil
        return components.string ?? VideoSource.safeAddress(address)
    }
    /// Puts the original credentials back when the edited address still names the same host and port
    /// and the operator did not type new credentials.
    static func carryingCredentials(_ edited: String, from original: String) -> String {
        guard var next = URLComponents(string: edited), next.user == nil, next.password == nil,
              let previous = URLComponents(string: original), previous.user != nil,
              next.host?.lowercased() == previous.host?.lowercased(), next.port == previous.port else { return edited }
        next.percentEncodedUser = previous.percentEncodedUser; next.percentEncodedPassword = previous.percentEncodedPassword
        return next.string ?? edited
    }
    static func problem(_ address: String) -> String? {
        if let typing = typingProblem(address) { return typing }
        if !address.contains("://") { return "Starts with rtsp://" }
        do { _ = try VideoSource.network(address).validated(); return nil }
        catch { return "Include the host and stream path, such as rtsp://host:8554/stream" }
    }
}

/// The session title, edited where it is shown. Return keeps the new name; Esc puts the old one back.
struct SessionTitleField: View {
    @ObservedObject var model: SessionModel
    var focusRequest = 0
    var showsCaption = false
    var font: Font = .system(size: 15, weight: .semibold)
    var centered = false
    @State private var editing = false
    @State private var draft = ""
    @State private var hovering = false
    @FocusState private var fieldFocused: Bool
    @FocusState private var buttonFocused: Bool

    var body: some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            if editing {
                HStack(spacing: 6) {
                    TextField("Session name", text: $draft).textFieldStyle(.roundedBorder).font(font)
                        .focused($fieldFocused).onSubmit(commit)
                        .accessibilityLabel("Session name")
                        .accessibilityHint("Return keeps the new name. Escape puts the old one back.")
                    Text("↩ esc").font(.caption2.monospaced()).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                if showsCaption {
                    Text("Session name · shown to viewers · separate from the source name")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Button(action: begin) {
                    HStack(spacing: 8) {
                        Text(model.title).font(font).lineLimit(2).multilineTextAlignment(centered ? .center : .leading)
                        Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                            .opacity(hovering || buttonFocused ? 1 : 0)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).focused($buttonFocused).onHover { hovering = $0 }
                    .help("Rename session · shown to viewers")
                    .accessibilityLabel("Session name, \(model.title)").accessibilityHint("Rename the session")
            }
        }.onEscapeWhileEditing(editing, perform: cancel)
            .onChange(of: focusRequest) { _, _ in model.renameSessionPending = false; begin() }
            .onAppear { if focusRequest != 0 && model.renameSessionPending { model.renameSessionPending = false; begin() } }
            .onChange(of: fieldFocused) { _, focused in if !focused && editing { commit() } }
    }

    private func begin() {
        draft = model.title; editing = true
        DispatchQueue.main.async { fieldFocused = true }
    }
    private func commit() {
        guard editing else { return }
        editing = false
        model.setSessionTitle(draft)
    }
    private func cancel() {
        draft = model.title; editing = false
    }
}

/// Source pictures sit on the dark stage, so their popover stays dark in either appearance.
private struct DarkPopoverAppearance: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Anchor() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
