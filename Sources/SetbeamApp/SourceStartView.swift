import SwiftUI
import SetbeamCore

/// The empty monitor offers the sources this Mac already sees, so the first click picks a picture
/// rather than a category. Display thumbnails appear only when Screen Recording is already allowed;
/// cameras and transmitters show device art, and no camera opens before it is chosen.
struct SourceStartView: View {
    @ObservedObject var model: SessionModel
    @StateObject private var displayPreviews = DisplaySourcePreviews()
    @State private var page = SourcePopoverPage.sources

    private static let maxTiles = 4

    var body: some View {
        switch page {
        case .newScreen:
            NewScreenPicker(model: model, back: { page = .sources }, custom: { page = .customScreen }, done: { page = .sources })
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        case .customScreen:
            CustomScreenView(model: model, back: { page = .newScreen }, done: { page = .sources })
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16))
        case .sources, .details, .address: sources
        }
    }

    private var sources: some View {
        VStack(spacing: 28) {
            HStack(spacing: 16) {
                ForEach(tiles) { tile in
                    Button(action: tile.action) { FoundSourceTile(tile: tile, previews: displayPreviews) }
                        .buttonStyle(SourceTileStyle())
                        .help(tile.help).accessibilityLabel(tile.accessibilityLabel)
                        .overlay(alignment: .topTrailing) {
                            if let id = tile.madeScreen { RemoveScreenButton { model.removeScreen(id) }.disabled(model.busy) }
                        }
                }
                if VirtualScreens.shared.supported {
                    Button { page = .newScreen } label: { NewScreenTile(width: 196) }
                        .buttonStyle(SourceTileStyle())
                        .help("Add a screen shaped like a viewer's device").accessibilityLabel("New screen")
                }
            }
            HStack(spacing: 10) {
                ForEach(SourceCategory.allCases) { category in
                    roundButton(category.name, symbol: category.symbol) { model.openSources(category: category) }
                }
                roundButton("Stream address", symbol: "link") { model.openNetworkSource() }
                Button { model.openSample() } label: { SetbeamChipLabel("Sample", symbol: "play.rectangle") }
                    .buttonStyle(.plain).padding(.leading, 6)
                    .help("Monitor labeled sample media").accessibilityLabel("Play sample media")
            }
            if page == .address {
                StreamAddressEntry(model: model) { page = .sources }.frame(maxWidth: 460)
            }
        }.padding(16).disabled(model.busy)
            .onChange(of: model.streamAddressRequest) { _, _ in if model.setup == nil { page = .address } }
            .task { model.refreshCaptureDevices() }
            .task(id: model.screenDisplays.map(\.id)) {
                while !Task.isCancelled {
                    await displayPreviews.refresh(displays: Array(model.screenDisplays.prefix(Self.maxTiles)), monitoredDisplayID: nil)
                    do { try await Task.sleep(for: .seconds(3)) } catch { return }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
                model.refreshCaptureDevices()
            }
            .onDisappear { displayPreviews.clear() }
    }

    private var tiles: [FoundSource] { FoundSources.tiles(model, limit: Self.maxTiles - (VirtualScreens.shared.supported ? 1 : 0)) }

    private func roundButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        RoundIconButton(title: title, symbol: symbol, action: action)
    }
}

struct FoundSource: Identifiable {
    let id: String
    let name: String
    let symbol: String
    var display: MacDisplay?
    var artwork: String?
    var last = false
    var current = false
    /// The display ID of a screen Setbeam added, which the tile can remove.
    var madeScreen: String?
    let help: String
    let action: () -> Void

    var accessibilityLabel: String {
        current ? "\(name), current source" : last ? "Reconnect to \(name), last working source" : "Monitor \(name)"
    }
}

/// The sources this Mac already sees, shared by the empty stage and the source switcher.
/// Identity comes from the source setup, never from labels or tile positions.
@MainActor enum FoundSources {
    static func tiles(_ model: SessionModel, limit: Int, includeCurrent: Bool = false) -> [FoundSource] {
        let current = includeCurrent ? model.setup : nil
        var result: [FoundSource] = []
        let saved = model.provenSetup.flatMap { $0.kind == .sample ? nil : $0 }
        let previous = includeCurrent ? model.previousSourceSetup : nil
        func isCurrent(_ setup: SourceSetup) -> Bool { current.map { SourceChooserSelection.matches($0, setup) } ?? false }
        if let current, ![InputKind.macScreen, .capture].contains(current.kind) {
            result.append(FoundSource(id: "current", name: current.name, symbol: symbol(for: current), artwork: symbol(for: current),
                                      current: true, help: current.name) {})
        }
        // A saved display or camera is marked in place; other saved routes get their own tile.
        if let saved, ![InputKind.macScreen, .capture].contains(saved.kind), !isCurrent(saved) {
            result.append(FoundSource(id: "saved", name: saved.name, symbol: symbol(for: saved), artwork: symbol(for: saved),
                                      last: true, help: "Reconnect to \(saved.name)") { model.restore(saved) })
        }
        if let previous, ![InputKind.macScreen, .capture].contains(previous.kind), !isCurrent(previous),
           saved.map({ !SourceChooserSelection.matches($0, previous) }) ?? true {
            result.append(FoundSource(id: "previous", name: previous.name, symbol: symbol(for: previous), artwork: symbol(for: previous),
                                      last: true, help: "Return to \(previous.name)") { model.returnToPreviousSource() })
        }
        for display in model.screenDisplays {
            let made = VirtualScreens.shared.spec(for: display.id)
            let name = made?.name ?? display.name
            let setup = SourceSetup(kind: .macScreen, name: "This Mac's screen · \(name)", videoID: display.id, deviceName: display.name)
            let last = saved.map { SourceChooserSelection.matches($0, setup) } ?? false
            let now = isCurrent(setup)
            result.append(FoundSource(id: "display-\(display.id)", name: name, symbol: made?.symbol ?? "display", display: display, last: last && !now,
                                      current: now, madeScreen: made == nil ? nil : display.id,
                                      help: made.map { "Monitor the \($0.name) screen Setbeam added (\($0.summary)). No audio." }
                                        ?? "Monitor \(display.name), the entire display. No audio.") {
                guard !now else { return }
                if let saved, last { model.restore(saved) } else { model.connect(setup) }
            })
        }
        for device in model.captureDevices where !device.audio {
            let setup = SourceSetup(kind: .capture, name: device.name, videoID: device.id, deviceName: device.name)
            let last = saved.map { $0.kind == .capture && $0.videoID == device.id } ?? false
            let now = current.map { $0.kind == .capture && $0.videoID == device.id } ?? false
            let art = device.builtIn ? "video" : "externaldrive.connected.to.line.below"
            result.append(FoundSource(id: "capture-\(device.id)", name: device.name, symbol: "video", artwork: art, last: last && !now,
                                      current: now, help: "Monitor \(device.name)") {
                guard !now else { return }
                if let saved, last { model.restore(saved) } else { model.connect(setup) }
            })
        }
        // Keep the current and last working sources in view even when more sources are connected.
        for flag in [\FoundSource.last, \FoundSource.current] {
            if let index = result.firstIndex(where: { $0[keyPath: flag] }), index >= limit {
                let tile = result.remove(at: index); result.insert(tile, at: 0)
            }
        }
        return Array(result.prefix(limit))
    }

    static func symbol(for setup: SourceSetup) -> String {
        switch setup.kind {
        case .accsoon, .network, .incoming: return "antenna.radiowaves.left.and.right"
        case .macWindow: return "macwindow"
        case .capture: return "video"
        case .macScreen: return VirtualScreens.shared.spec(for: setup.videoID)?.symbol ?? "display"
        case .sample: return "play.rectangle"
        }
    }
}

struct FoundSourceTile: View {
    let tile: FoundSource
    @ObservedObject var previews: DisplaySourcePreviews
    var width: CGFloat = 196
    private var height: CGFloat { (width * 112 / 196).rounded() }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color.white.opacity(0.06)
                if let display = tile.display, let image = previews.images[display.id] {
                    Image(decorative: image, scale: 2).resizable().scaledToFill()
                } else {
                    Image(systemName: tile.display == nil ? tile.artwork ?? tile.symbol : previews.permissionGranted ? "display" : "lock.display")
                        .font(.system(size: width < 160 ? 28 : 38, weight: .light)).foregroundStyle(.white.opacity(0.7))
                }
            }.frame(width: width, height: height).clipped()
                .overlay(alignment: .topLeading) {
                    if tile.current {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.black)
                            .frame(width: 22, height: 22).background(SetbeamChrome.green, in: Circle())
                            .padding(6).help("Current source")
                    } else if tile.last {
                        Image(systemName: "clock").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(.black.opacity(0.62), in: Circle())
                            .padding(8).help("Last working source")
                    }
                }
            HStack(spacing: 8) {
                Image(systemName: tile.symbol).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
                Text(tile.name).font(.system(size: width < 160 ? 12 : 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }.padding(.horizontal, width < 160 ? 9 : 12).frame(width: width, height: width < 160 ? 32 : 40)
        }.clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay {
                if tile.current { RoundedRectangle(cornerRadius: 14).strokeBorder(SetbeamChrome.green, lineWidth: 2) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct SourceTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Tile(configuration: configuration)
    }

    private struct Tile: View {
        let configuration: Configuration
        @Environment(\.isFocused) private var focused
        @State private var hovered = false
        var body: some View {
            configuration.label.foregroundStyle(.white.opacity(0.93))
                .background(.white.opacity(configuration.isPressed ? 0.16 : hovered ? 0.12 : 0.08),
                            in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(hovered || focused ? SetbeamChrome.blue : .white.opacity(0.13), lineWidth: hovered || focused ? 2 : 1)
                }
                .onHover { hovered = $0 }
        }
    }
}

private struct SetbeamChipLabel: View {
    let title: String
    let symbol: String

    init(_ title: String, symbol: String) {
        self.title = title; self.symbol = symbol
    }

    var body: some View {
        Label(title, systemImage: symbol).font(.caption.weight(.medium)).lineLimit(1)
            .foregroundStyle(.white.opacity(0.88)).padding(.horizontal, 12).frame(height: 32)
            .background(.white.opacity(0.08), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.13), lineWidth: 1) }
    }
}

/// A circular icon button on the dark stage and in the source switcher.
struct RoundIconButton: View {
    let title: String
    let symbol: String
    var size: CGFloat = 36
    var selected = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size * 0.42)).foregroundStyle(.white.opacity(selected ? 1 : 0.88))
                .frame(width: size, height: size)
                .background(selected ? SetbeamChrome.blue : .white.opacity(0.08), in: Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.13), lineWidth: 1) }
                .contentShape(Circle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
