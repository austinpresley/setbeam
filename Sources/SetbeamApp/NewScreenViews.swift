import SwiftUI
import SetbeamCore

/// The dashed tile after the found sources. It opens the device presets.
struct NewScreenTile: View {
    var width: CGFloat = 128
    private var height: CGFloat { (width * 112 / 196).rounded() }

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "plus").font(.system(size: width < 160 ? 16 : 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: width < 160 ? 34 : 40, height: width < 160 ? 34 : 40)
                .background(.white.opacity(0.1), in: Circle())
                .frame(width: width, height: height)
            HStack(spacing: 8) {
                Image(systemName: "plus.rectangle.on.rectangle").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
                Text("New screen").font(.system(size: width < 160 ? 12 : 13, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }.padding(.horizontal, width < 160 ? 9 : 12).frame(width: width, height: width < 160 ? 32 : 40)
        }.overlay {
            RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.28), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        }.contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// Removes a screen Setbeam added. Shown on that screen's source tile.
struct RemoveScreenButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "eject.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 22, height: 22).background(.black.opacity(0.62), in: Circle())
                .contentShape(Circle())
        }.buttonStyle(.plain).padding(6).help("Remove screen").accessibilityLabel("Remove screen")
    }
}

/// While sharing, switching source holds viewers until the operator resumes.
struct HoldOnSwitchNote: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "pause.fill"); Image(systemName: "arrow.right"); Image(systemName: "play.fill")
        }.font(.system(size: 9, weight: .bold)).foregroundStyle(SetbeamChrome.amberText)
            .padding(.horizontal, 9).frame(height: 24)
            .background(SetbeamChrome.amber.opacity(0.18), in: Capsule())
            .help("Switching puts viewers on Hold. Resume after checking the new picture.")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Switching puts viewers on Hold until you resume")
    }
}

/// Device presets drawn at their true shape. One click adds the screen and selects it.
struct NewScreenPicker: View {
    @ObservedObject var model: SessionModel
    let back: () -> Void
    let custom: () -> Void
    let done: () -> Void
    @State private var orientation = VirtualScreenOrientation.landscape

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                PageBackButton(action: back)
                Label("New screen", systemImage: "plus.rectangle.on.rectangle").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 8)
                if model.state.sharing { HoldOnSwitchNote() }
                Picker("Orientation", selection: $orientation) {
                    Image(systemName: "rectangle").help("Landscape").accessibilityLabel("Landscape").tag(VirtualScreenOrientation.landscape)
                    Image(systemName: "rectangle.portrait").help("Portrait").accessibilityLabel("Portrait").tag(VirtualScreenOrientation.portrait)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if !viewerScreens.isEmpty {
                HStack(spacing: 8) {
                    ForEach(viewerScreens, id: \.viewer.id) { item in
                        Button { model.createScreen(item.spec); done() } label: {
                            HStack(spacing: 6) {
                                ViewerAvatar(viewer: item.viewer, size: 24)
                                Text(item.viewer.displayName).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                                Image(systemName: item.spec.symbol).font(.system(size: 13)).foregroundStyle(.secondary)
                            }.padding(.leading, 2).padding(.trailing, 12).frame(height: 36)
                                .background(.white.opacity(0.07), in: Capsule())
                                .overlay { Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1) }
                                .contentShape(Capsule())
                        }.buttonStyle(.plain)
                            .help("A screen shaped like \(item.viewer.displayName)'s: \(item.spec.summary)")
                            .accessibilityLabel("New screen shaped like \(item.viewer.displayName)'s, \(item.spec.name)")
                    }
                }
            }
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow { preset(.iPad11); preset(.iPad13); preset(.macBook) }
                GridRow {
                    preset(.iPhone); preset(.tv)
                    Button(action: custom) {
                        PresetTileLabel(name: "Custom") {
                            Image(systemName: "slider.horizontal.3").font(.system(size: 24, weight: .light)).foregroundStyle(.white.opacity(0.7))
                        }
                    }.buttonStyle(SourceTileStyle()).help("Choose a size").accessibilityLabel("New screen of a custom size")
                }
            }
        }.padding(14).frame(width: 450).disabled(model.busy)
    }

    /// Admitted viewers whose page reported its screen, as a one-click match.
    private var viewerScreens: [(viewer: ViewerActivity, spec: VirtualScreenSpec)] {
        Array(model.viewers.compactMap { viewer in
            guard viewer.admission == .admitted, let screen = viewer.screen, let spec = VirtualScreenSpec.matching(screen) else { return nil }
            return (viewer, spec)
        }.prefix(4))
    }

    private func preset(_ preset: VirtualScreenPreset) -> some View {
        let spec = preset.spec(orientation)
        return Button { model.createScreen(spec); done() } label: {
            PresetTileLabel(name: preset.name) { DeviceShape(spec: spec) }
        }.buttonStyle(SourceTileStyle()).help(spec.summary)
            .accessibilityLabel("New \(preset.name) screen, \(spec.pixelWidth) by \(spec.pixelHeight) pixels")
    }
}

/// A size typed by the operator, for devices without a preset.
struct CustomScreenView: View {
    @ObservedObject var model: SessionModel
    let back: () -> Void
    let done: () -> Void
    @State private var width = 2752
    @State private var height = 2064
    @State private var retina = true
    @State private var keepRatio = true
    @FocusState private var focused: Bool

    private var spec: Result<VirtualScreenSpec, Error> { Result { try VirtualScreenSpec.custom(width: width, height: height, hiDPI: retina) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                PageBackButton(action: back)
                Label("Custom", systemImage: "slider.horizontal.3").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 8)
                if model.state.sharing { HoldOnSwitchNote() }
            }
            Group {
                if case .success(let spec) = spec { DeviceShape(spec: spec, box: CGSize(width: 170, height: 120)) }
                else { Image(systemName: "exclamationmark.triangle").font(.system(size: 28)).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity).frame(height: 150).background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
            HStack(spacing: 8) {
                field("Width", value: Binding(get: { width }, set: { set(width: $0) })).focused($focused)
                Text("×").foregroundStyle(.secondary)
                field("Height", value: Binding(get: { height }, set: { set(height: $0) }))
                Spacer(minLength: 8)
                toggle("lock", on: $keepRatio, title: "Keep shape")
                toggle("sparkles.rectangle.stack", on: $retina, title: "Retina: sharper text at twice the pixels per point")
            }
            if case .failure(let error) = spec {
                Text(error.localizedDescription).font(.caption).foregroundStyle(.red)
            }
            Button {
                if case .success(let spec) = spec { model.createScreen(spec); done() }
            } label: {
                Label("Create", systemImage: "plus").frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                .disabled(model.busy || (try? spec.get()) == nil)
        }.padding(14).frame(width: 360).onAppear { focused = true }
    }

    private func set(width new: Int) {
        if keepRatio, width > 0 { height = Int((Double(new) * Double(height) / Double(width)).rounded()) }
        width = new
    }
    private func set(height new: Int) {
        if keepRatio, height > 0 { width = Int((Double(new) * Double(width) / Double(height)).rounded()) }
        height = new
    }

    private func field(_ title: String, value: Binding<Int>) -> some View {
        TextField(title, value: value, format: .number.grouping(.never))
            .font(.system(size: 15, weight: .semibold, design: .monospaced)).multilineTextAlignment(.center)
            .textFieldStyle(.roundedBorder).frame(width: 88).accessibilityLabel("\(title) in pixels")
    }

    private func toggle(_ symbol: String, on: Binding<Bool>, title: String) -> some View {
        Toggle(isOn: on) { Image(systemName: symbol) }.toggleStyle(.button).help(title).accessibilityLabel(title)
    }
}

struct PageBackButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28)
                .background(.white.opacity(0.08), in: Circle()).contentShape(Circle())
        }.buttonStyle(.plain).help("Back").accessibilityLabel("Back").keyboardShortcut(.cancelAction)
    }
}

private struct PresetTileLabel<Art: View>: View {
    let name: String
    @ViewBuilder let art: Art
    var body: some View {
        VStack(spacing: 8) {
            art.frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
        }.padding(.top, 12).padding(.bottom, 10).frame(width: 132, height: 124)
            .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// The device outline at the screen's exact aspect ratio.
struct DeviceShape: View {
    let spec: VirtualScreenSpec
    var box = CGSize(width: 92, height: 60)

    private var screen: CGSize {
        let scale = min(box.width / CGFloat(spec.pixelWidth), box.height / CGFloat(spec.pixelHeight))
        return CGSize(width: (CGFloat(spec.pixelWidth) * scale).rounded(), height: (CGFloat(spec.pixelHeight) * scale).rounded())
    }

    var body: some View {
        let fill = LinearGradient(colors: [Color(red: 0.17, green: 0.29, blue: 0.53), Color(red: 0.42, green: 0.26, blue: 0.66),
                                           Color(red: 0.75, green: 0.40, blue: 0.56)], startPoint: .topLeading, endPoint: .bottomTrailing)
        let bezel: CGFloat = spec.preset == .tv ? 3 : spec.preset == .iPhone ? 4 : 5
        let radius: CGFloat = spec.preset == .iPhone ? 11 : spec.preset?.rawValue.hasPrefix("iPad") == true ? 9 : 4
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: max(1, radius - bezel)).fill(fill)
                .frame(width: screen.width, height: screen.height)
                .padding(bezel)
                .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: radius))
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(0.4), lineWidth: 1.5) }
            if spec.preset == .macBook {
                UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4).fill(.white.opacity(0.4))
                    .frame(width: screen.width + bezel * 2 + 20, height: 5)
            } else if spec.preset == .tv {
                Rectangle().fill(.white.opacity(0.4)).frame(width: 18, height: 6)
            }
        }.accessibilityHidden(true)
    }
}

/// Shown over a screen Setbeam just added: nobody can see it, so windows go there through the
/// window's green button or by dragging past the edge of a display.
struct MoveWindowsHint: View {
    let screenName: String
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Color(red: 0.16, green: 0.78, blue: 0.25)).frame(width: 14, height: 14).accessibilityHidden(true)
            Text("Move windows here").font(.system(size: 12.5, weight: .medium))
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).frame(width: 24, height: 24).contentShape(Circle())
            }.buttonStyle(.plain).foregroundStyle(.secondary).help("Hide").accessibilityLabel("Hide hint")
        }.padding(.leading, 14).padding(.trailing, 8).frame(height: 40)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5) }
            .environment(\.colorScheme, .dark)
            .help("Hold the pointer over a window's green button and choose Move to \(screenName), or drag a window past the edge of your screen.")
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Move windows here. Use a window's green button and choose Move to \(screenName).")
    }
}
