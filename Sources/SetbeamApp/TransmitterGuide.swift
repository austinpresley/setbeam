import AppKit
import SwiftUI
import SetbeamCore

/// Transmitter models Setbeam has a connection route for. A card is a starting point, not a compatibility claim;
/// `docs/hardware-tests.md` records what each route has physically passed.
enum TransmitterModel: String, CaseIterable, Identifiable {
    case cineViewMaster4K, pyroH
    var id: String { rawValue }
    var brand: String { self == .cineViewMaster4K ? "Accsoon" : "Hollyland" }
    var name: String { self == .cineViewMaster4K ? "CineView Master 4K" : "Pyro H" }
    var artwork: String { self == .cineViewMaster4K ? "accsoon.master" : "hollyland.pyro" }
    /// The recorded physical evidence, in one line.
    var evidence: String {
        physicallyTested ? "Physically tested with a 1080p60 computer display on firmware 3.30." : "Physical Pyro H test pending."
    }
    var physicallyTested: Bool { self == .cineViewMaster4K }
    var route: String { physicallyTested ? "Direct Wi-Fi" : "Direct Wi-Fi RTSP" }
    var evidenceLabel: String { physicallyTested ? "Firmware 3.30 tested" : "Hardware test pending" }
}

/// The two ways a CineView Master 4K reaches Setbeam. Each keeps its own recorded evidence.
enum TransmitterRoute: String, CaseIterable, Identifiable {
    case direct, see
    var id: String { rawValue }
    var title: String { self == .direct ? "Direct" : "Accsoon SEE" }
    var physicallyTested: Bool { self == .direct }
    var evidenceLabel: String { physicallyTested ? "Tested" : "Untested" }
}

/// One model card in Choose a source. Choosing it opens that model's guided connection.
struct TransmitterCard: View {
    let transmitter: TransmitterModel
    let status: String
    let found: Bool
    let selected: Bool
    let open: () -> Void
    static let height: CGFloat = 220

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                HardwareArtwork(symbol: transmitter.artwork, size: 92, showsBackground: false)
                    .frame(maxWidth: .infinity, minHeight: 116)
                    .background(SetbeamChrome.artwork)
                VStack(alignment: .leading, spacing: 4) {
                    Text(transmitter.name).font(.callout.weight(.semibold)).lineLimit(2)
                    Text(transmitter.brand).font(.caption).foregroundStyle(.secondary)
                    Text(transmitter.route).font(.caption).foregroundStyle(.secondary)
                    Label(transmitter.evidenceLabel, systemImage: transmitter.physicallyTested ? "checkmark.shield" : "flask")
                        .font(.caption)
                        .foregroundStyle(transmitter.physicallyTested ? SetbeamChrome.blueText : SetbeamChrome.amberText)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(status, systemImage: "wifi")
                        .font(.caption).foregroundStyle(found ? SetbeamChrome.greenText : .secondary)
                }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }.frame(minHeight: Self.height, alignment: .top)
                .background(SetbeamChrome.raised).clipShape(RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(TransmitterCardStyle(selected: selected))
            .help("Set up \(transmitter.brand) \(transmitter.name). \(transmitter.route). \(transmitter.evidence) \(status).")
            .accessibilityLabel("Set up \(transmitter.brand) \(transmitter.name)")
            .accessibilityValue("\(transmitter.route). \(transmitter.evidence) \(status).")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct TransmitterCardStyle: ButtonStyle {
    let selected: Bool

    func makeBody(configuration: Configuration) -> some View {
        Card(configuration: configuration, selected: selected)
    }

    private struct Card: View {
        let configuration: Configuration
        let selected: Bool
        @State private var hovering = false
        @Environment(\.isFocused) private var focused

        var body: some View {
            let highlighted = selected || hovering || focused || configuration.isPressed
            configuration.label.overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(highlighted ? SetbeamChrome.blue : SetbeamChrome.line, lineWidth: highlighted ? 2 : 1)
                    .allowsHitTesting(false)
            }.onHover { hovering = $0 }
        }
    }
}

/// Guided connection for one transmitter model, shown inside Choose a source so discovery keeps running.
/// The CineView guide switches between the tested direct route and the untested Accsoon SEE route in place.
struct TransmitterGuideView: View {
    @ObservedObject var model: SessionModel
    @ObservedObject var browser: SourceBrowser
    let transmitter: TransmitterModel
    let back: () -> Void
    @State private var route: TransmitterRoute
    @AccessibilityFocusState private var guideHeadingFocused: Bool

    init(model: SessionModel, browser: SourceBrowser, transmitter: TransmitterModel, route: TransmitterRoute = .direct, back: @escaping () -> Void) {
        self.model = model; self.browser = browser; self.transmitter = transmitter; self.back = back
        _route = State(initialValue: transmitter == .cineViewMaster4K ? route : .direct)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button(action: back) { Label("Wireless transmitters", systemImage: "chevron.left") }.buttonStyle(.link)
                .keyboardShortcut("[", modifiers: .command).help("Return to wireless transmitters (⌘[)")
            HStack(alignment: .center, spacing: 12) {
                HardwareArtwork(symbol: transmitter.artwork, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(transmitter.brand) \(transmitter.name)").font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($guideHeadingFocused)
                    Text(route == .see ? "Accsoon SEE app on an iPhone or iPad, then RTMP to this Mac. Not tested with hardware."
                         : "\(transmitter.route). \(transmitter.evidence)").font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if transmitter == .cineViewMaster4K { routeSwitch }
            if route == .see {
                SEERouteSteps(model: model)
            } else {
                directRoute
            }
        }.task { guideHeadingFocused = true }
    }

    /// Two segments, each carrying its own evidence mark, so the tested route never lends its mark to the other.
    private var routeSwitch: some View {
        HStack(spacing: 2) {
            ForEach(TransmitterRoute.allCases) { item in
                let selected = item == route
                Button { route = item } label: {
                    HStack(spacing: 6) {
                        Text(item.title).font(.callout.weight(.medium))
                        Label(item.evidenceLabel, systemImage: item.physicallyTested ? "checkmark.shield" : "flask")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(item.physicallyTested ? SetbeamChrome.blueText : SetbeamChrome.amberText)
                    }.frame(maxWidth: .infinity, minHeight: 30)
                        .foregroundStyle(selected ? .primary : .secondary)
                        .background(selected ? SetbeamChrome.raised : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }.buttonStyle(ChromeButtonStyle())
                    .help(item.physicallyTested ? "Direct Wi-Fi. \(transmitter.evidence)" : "Accsoon SEE route. Not tested with CineView hardware.")
                    .accessibilityLabel("\(item.title) route, \(item.physicallyTested ? "physically tested" : "not tested with hardware")")
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(2).background(SetbeamChrome.segment, in: RoundedRectangle(cornerRadius: 9))
            .frame(maxWidth: 420)
            .accessibilityElement(children: .contain).accessibilityLabel("Connection route")
    }

    private var directRoute: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                step(1, "Connect the source", transmitter == .cineViewMaster4K
                     ? "Connect a computer display or camera to the transmitter's HDMI or SDI input, then power it on."
                     : "Connect a computer display or camera to the transmitter's HDMI input, then power it on.")
                if transmitter == .cineViewMaster4K {
                    step(2, "Join the transmitter's Wi-Fi", "Join the 5 GHz network shown on its display, usually Accsoon_ and four characters. Wi-Fi stays under your control.")
                } else {
                    step(2, "Join the transmitter's Wi-Fi", "Join the Pyro H transmitter's Wi-Fi on this Mac. Wi-Fi stays under your control.")
                    step(3, "Close other viewers", "Quit HollyView and other apps watching this transmitter. It may allow only one viewer at a time.")
                }
            }
            Button("Open Wi-Fi Settings") { model.openWiFiSettings() }.buttonStyle(.link)
            VStack(alignment: .leading, spacing: 8) {
                Text("On this Mac's Wi-Fi").font(.headline)
                if transmitter == .cineViewMaster4K { cineViewDevices } else { pyroHDevices }
            }
            if transmitter != .cineViewMaster4K {
                Text("Setbeam reads the stream the Pyro H transmitter offers on its own Wi-Fi. Use Stream address in Choose a source for another address.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var cineViewDevices: some View {
        let recognized = model.wirelessDevices.filter(\.recognized)
        if let current = model.setup, current.kind == .accsoon, model.state.monitoring {
            GuideRow(title: current.deviceName ?? current.name, detail: "Current source", symbol: transmitter.artwork) { model.sheet = nil }
        }
        ForEach(recognized.filter { $0.id != model.setup?.wirelessUID || !model.state.monitoring }) { device in
            GuideRow(title: device.name, detail: device.videoAvailable ? "\(device.wifiName) · Ready to connect" : "\(device.wifiName) · Waiting for a source picture",
                     symbol: transmitter.artwork) { model.connectWireless(device) }
        }
        ForEach(model.wirelessDevices.filter { !$0.recognized }) { device in
            HStack(alignment: .top, spacing: 12) {
                HardwareArtwork(symbol: "antenna.radiowaves.left.and.right")
                VStack(alignment: .leading, spacing: 4) {
                    Text(device.wifiName.isEmpty ? "Accsoon transmitter found" : device.wifiName).font(.callout.weight(.medium))
                    Text(device.productID == nil ? "Checking the transmitter model. You can choose another input while Setbeam checks." : "This transmitter model has not been verified. Choose a verified transmitter or a capture input.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }.padding(.vertical, 8).accessibilityElement(children: .combine)
        }
        if model.wirelessDevices.isEmpty && !(model.setup?.kind == .accsoon && model.state.monitoring) {
            if let problem = model.wirelessDiscoveryProblem {
                Text(problem).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Label("Looking for a CineView Master 4K…", systemImage: "antenna.radiowaves.left.and.right").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var pyroHDevices: some View {
        if let current = model.setup, current.networkProfile == .pyroH, model.state.monitoring {
            GuideRow(title: current.name, detail: "Current source", symbol: transmitter.artwork) { model.sheet = nil }
        } else {
            ForEach(browser.pyroHSources) { device in
                GuideRow(title: device.network.interface == "lo0" ? "Pyro H test stream" : "Hollyland Pyro H",
                         detail: "RTSP stream found. Confirm the transmitter model.", symbol: transmitter.artwork) { model.connectPyroH(device) }
            }
            switch browser.pyroHSearchState {
            case .looking: Label("Looking for Pyro H…", systemImage: "antenna.radiowaves.left.and.right").font(.caption).foregroundStyle(.secondary)
            case .noWiFi: note("This Mac isn't on a Wi-Fi network yet. Join the transmitter's Wi-Fi to search.")
            case .unverifiedWiFi:
                note("Join the Pyro H's Wi-Fi. If Setbeam still can't verify the network, allow Location access in Privacy & Security → Location Services.")
                Button("Allow Location Access") { model.requestPyroHLocation() }.buttonStyle(.link)
            case .unavailable: note("No Pyro H stream found on this Wi-Fi. Join the transmitter's Wi-Fi, close HollyView, and check that the transmitter is on. Setbeam keeps looking.")
            case .monitoring: note("Pyro H discovery pauses while a network source is monitored, because the transmitter may allow one viewer.")
            case .found: EmptyView()
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary).frame(width: 20, alignment: .trailing)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.callout.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }
}

/// The Accsoon SEE route as three steps in the same guide. The Wi-Fi step stays ticked once this Mac
/// is on the transmitter's network, the server and hidden key sit beside the step that uses them,
/// and the guide closes itself once this Mac confirms a picture.
private struct SEERouteSteps: View {
    @ObservedObject var model: SessionModel
    @State private var copied: String?
    @State private var confirmed = false

    private var receiving: Bool { model.setup?.kind == .incoming && model.state.monitoring }
    private var wifiName: String? {
        if let name = model.transmitterWiFiName, name.lowercased().hasPrefix("accsoon") { return name }
        return model.wirelessDevices.first(where: \.recognized)?.wifiName
    }
    /// Evidence that this Mac is on the transmitter's Wi-Fi: its name, or a recognized transmitter on it.
    private var wifiJoined: Bool { wifiName != nil || model.isOnSourceWiFi == true }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            stepRow(1, done: wifiJoined, title: "Join the transmitter's Wi-Fi",
                    detail: wifiJoined ? (wifiName ?? "Joined") : "The 5 GHz network on its display, usually Accsoon_ and four characters") {
                if !wifiJoined {
                    Button("Open Wi-Fi Settings") { model.openWiFiSettings() }.controlSize(.small)
                }
            }
            stepRow(2, done: model.localReady && receiving, title: "Open the picture in SEE", detail: "Choose CineView Master 4K and start monitoring") { EmptyView() }
            stepRow(3, done: model.localReady && receiving, title: "Push Stream › RTMP", detail: receiving ? "Paste these into SEE, then start streaming" : "Setbeam makes a private server and key for SEE") {
                EmptyView()
            }
            Group {
                if receiving && !model.incomingServer.isEmpty { destination }
                else { start }
            }.padding(.leading, 36)
            status.padding(.leading, 36)
        }
        .onChange(of: model.localReady) { _, ready in
            guard ready, receiving, !confirmed else { return }
            confirmed = true
            AccessibilityNotification.Announcement("Picture confirmed. Closing the guide.").post()
            Task { try? await Task.sleep(nanoseconds: 1_200_000_000); if model.sheet == .connection && receiving && model.localReady { model.sheet = nil } }
        }
        .task {
            // Choosing the SEE route is the request to receive from SEE. While sharing, switching asks first below.
            if !receiving && !model.state.sharing && !model.busy { model.prepareAccsoon(keepChooser: true) }
        }
    }

    @ViewBuilder private var start: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button("Receive from SEE") { model.prepareAccsoon(keepChooser: true) }.disabled(model.busy)
            if model.state.sharing {
                Label("Viewers stay on Hold until you resume", systemImage: "pause.circle.fill")
                    .font(.caption).foregroundStyle(SetbeamChrome.amberText)
            }
            if let error = model.error, model.setup?.kind == .incoming {
                Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var destination: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(model.incomingServer).font(.system(.callout, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                    .textSelection(.enabled)
                Text("Server").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                copyButton("Copy server", key: "server", value: model.incomingServer)
            }
            HStack(spacing: 8) {
                Text(String(repeating: "•", count: 12)).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                    .accessibilityLabel("Private stream key, hidden")
                Text("Key").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                copyButton("Copy stream key", key: "key", value: model.incomingStreamKey)
            }
            if IncomingDestination.isLocalOnly(model.incomingServer) {
                Text("Works on this Mac only until it joins the transmitter's network.").font(.caption).foregroundStyle(.secondary)
            }
        }.padding(10).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder private var status: some View {
        if confirmed || (receiving && model.localReady) {
            Label("Picture confirmed", systemImage: "checkmark.circle.fill").foregroundStyle(SetbeamChrome.greenText).font(.callout)
        } else if receiving {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for picture…").font(.callout).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine)
        }
    }

    private func copyButton(_ title: String, key: String, value: String) -> some View {
        Button {
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(value, forType: .string)
            copied = key
            Task { try? await Task.sleep(nanoseconds: 2_000_000_000); if copied == key { copied = nil } }
        } label: {
            Image(systemName: copied == key ? "checkmark" : "doc.on.doc").frame(width: 18)
        }.help(copied == key ? "Copied" : title).accessibilityLabel(copied == key ? "Copied" : title)
            .disabled(value.isEmpty)
    }

    private func stepRow<Trailing: View>(_ number: Int, done: Bool, title: String, detail: String,
                                         @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle().fill(done ? SetbeamChrome.green.opacity(0.18) : Color.primary.opacity(0.07))
                if done { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(SetbeamChrome.greenText) }
                else { Text("\(number)").font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(.secondary) }
            }.frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.callout.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.accessibilityElement(children: .combine)
                .accessibilityLabel("Step \(number), \(title). \(detail)").accessibilityValue(done ? "Done" : "")
            Spacer(minLength: 8)
            trailing()
        }
    }
}

/// A connect action in a transmitter guide, styled like the rows in Choose a source.
private struct GuideRow: View {
    let title: String
    let detail: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HardwareArtwork(symbol: symbol)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.callout.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.padding(12).contentShape(Rectangle())
        }.buttonStyle(.plain).background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityLabel("\(title). \(detail)")
    }
}
