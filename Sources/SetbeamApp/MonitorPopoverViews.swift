import AppKit
import SwiftUI
import SetbeamCore

enum SourcePopoverPage { case sources, details, newScreen, customScreen }

/// The source button opens the sources this Mac sees as pictures, so switching is one click.
/// Switching while sharing still puts viewers on Hold until the operator resumes.
struct MonitorSourcePopover: View {
    @ObservedObject var model: SessionModel
    @Binding var page: SourcePopoverPage
    let show: (AppSheet) -> Void
    let dismiss: () -> Void
    @StateObject private var displayPreviews = DisplaySourcePreviews()

    var body: some View {
        Group {
            switch page {
            case .sources: sources
            case .details: SourceDetailsView(model: model) { page = .sources }.id(model.setup?.id)
            case .newScreen: NewScreenPicker(model: model, back: { page = .sources }, custom: { page = .customScreen }, done: dismiss)
            case .customScreen: CustomScreenView(model: model, back: { page = .newScreen }, done: dismiss)
            }
        }.environment(\.colorScheme, .dark)
            .background(DarkPopoverAppearance().frame(width: 0, height: 0))
    }

    private var tiles: [FoundSource] { FoundSources.tiles(model, limit: 4, includeCurrent: true) }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                RoundIconButton(title: "Stream address", symbol: "link", size: 32) { model.openNetworkSource() }
                if model.setup?.kind != .sample {
                    RoundIconButton(title: "Play sample media", symbol: "play.rectangle", size: 32) { model.openSample(); dismiss() }
                        .disabled(model.busy)
                }
                Spacer(minLength: 8)
                if model.state.sharing { HoldOnSwitchNote() }
                RoundIconButton(title: "Rename session", symbol: "pencil", size: 32) { show(.rename) }
                RoundIconButton(title: "Source settings", symbol: "slider.horizontal.3", size: 32) {
                    model.prepareSourceDetails(); page = .details
                }.disabled(model.setup == nil || model.setup?.kind == .sample || model.busy)
            }.disabled(model.busy && model.setup == nil)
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

struct MonitorSoundPopover: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Sound on this Mac").font(.headline)
            LabeledContent("Input", value: !model.state.sourceAvailable ? "Waiting" : model.sourceHasAudio ? "Audio track received" : "No audio track")
                .accessibilityElement(children: .combine)
            LabeledContent("Local sound", value: model.localMuted ? "Muted" : "Unmuted")
                .accessibilityElement(children: .combine)
            Button(model.localMuted ? "Unmute this Mac" : "Mute this Mac") { model.toggleLocalSound() }
                .frame(maxWidth: .infinity).buttonStyle(.bordered).disabled(model.preview == nil)
            Text("Only affects local monitoring.").font(.caption).foregroundStyle(.secondary)
        }.font(.callout).padding(18).frame(width: 246)
    }
}

struct SessionNameView: View {
    @ObservedObject var model: SessionModel
    @State private var name: String
    init(model: SessionModel) { self.model = model; _name = State(initialValue: model.title) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Rename session").font(.title2.weight(.semibold))
            TextField("Session name", text: $name).textFieldStyle(.roundedBorder).onSubmit(save)
            HStack {
                Button("Cancel") { model.sheet = nil }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save", action: save).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 360)
    }
    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        model.title = trimmed.isEmpty ? "My feed" : trimmed
        model.sheet = nil
    }
}
