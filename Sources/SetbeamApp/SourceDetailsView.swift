import AppKit
import SwiftUI
import SetbeamCore

/// Settings for the selected input, shown inside the source popover. Each change applies when made:
/// the name on Return or leaving the field, a transmitter password on Return. A different sound input
/// reconnects the source, so while sharing it asks first because viewers go on Hold.
struct SourceDetailsView: View {
    @ObservedObject var model: SessionModel
    var back: (() -> Void)?
    @State private var name: String
    @State private var password: String
    @State private var pendingAudio: String?
    /// Rejoin was switched on and waits for the transmitter's password or an open-network choice.
    @State private var rejoinPending = false
    @FocusState private var nameFocused: Bool

    init(model: SessionModel, back: (() -> Void)? = nil) {
        self.model = model
        self.back = back
        _name = State(initialValue: model.setup?.name ?? "")
        _password = State(initialValue: model.transmitterWiFiPassword)
    }
    static func values(_ model: SessionModel) -> SourceDetailsDraft {
        SourceDetailsDraft(name: model.setup?.name ?? "", audioID: model.setup?.audioID ?? "",
            remember: model.rememberSetup, screenRate: model.screenFrameRate,
            rejoin: model.transmitterRejoin, password: model.transmitterWiFiPassword,
            openNetwork: model.transmitterOpenNetwork, presenterCursorHighlight: model.presenterCursorHighlight)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let setup = model.setup {
                header(setup)
                if setup.kind.isMacCapture { frameRates(setup) }
                tiles(setup)
                if setup.kind == .accsoon && !setup.sourceWiFi.isEmpty && (rejoinPending || model.transmitterRejoin && !model.transmitterOpenNetwork) {
                    passwordRow
                }
                if let problem = model.rejoinProblem { Text(problem).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                if setup.kind == .network {
                    HStack(spacing: 8) {
                        Text(setup.networkAddress).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        Spacer(minLength: 0)
                        if setup.networkProfile == nil {
                            iconButton("Edit Stream Address", symbol: "pencil") { model.openNetworkSource() }
                        }
                    }
                } else if setup.kind == .incoming {
                    Button("Accsoon SEE Setup…") { model.present(.incoming) }.controlSize(.small)
                }
            }
        }.padding(14).frame(width: 330, alignment: .leading)
            .onChange(of: model.setup?.id) { _, _ in name = model.setup?.name ?? "" }
            .onChange(of: model.transmitterWiFiPassword) { _, value in password = value }
            .onChange(of: nameFocused) { _, focused in if !focused { commitName() } }
            .onDisappear(perform: commitName)
            .confirmationDialog("Reconnect this source and put viewers on Hold?", isPresented: Binding(
                get: { pendingAudio != nil }, set: { if !$0 { pendingAudio = nil } }), titleVisibility: .visible) {
                Button("Change Sound Input") { if let pendingAudio { apply { $0.audioID = pendingAudio } }; pendingAudio = nil }
                Button("Cancel", role: .cancel) { pendingAudio = nil }
            } message: {
                Text("The new sound input reconnects the source. Inspect the picture before resuming sharing.")
            }
    }

    private func header(_ setup: SourceSetup) -> some View {
        HStack(spacing: 8) {
            if let back {
                iconButton("Back to sources", symbol: "chevron.left", action: back)
            }
            HStack(spacing: 8) {
                Image(systemName: FoundSources.symbol(for: setup)).foregroundStyle(.secondary).accessibilityHidden(true)
                if setup.kind == .sample {
                    Text(setup.name).fontWeight(.semibold)
                } else {
                    TextField("Source name", text: $name).textFieldStyle(.plain).fontWeight(.semibold)
                        .focused($nameFocused).onSubmit(commitName).accessibilityLabel("Source name")
                    Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                }
            }.padding(.horizontal, 10).frame(height: 34)
                .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                .help(setup.deviceName.map { "\(setup.kind.detailsTitle) · \($0)" } ?? setup.kind.detailsTitle)
        }
    }

    private func frameRates(_ setup: SourceSetup) -> some View {
        let current = model.screenFrameRate
        let rates: [VideoFrameRate] = [.fps1, .fps15, .fps30, .source] + ([.fps1, .fps15, .fps30, .source].contains(current) ? [] : [current])
        return HStack(spacing: 2) {
            ForEach(rates.sorted { ($0 == .source ? 99 : $0.rawValue) < ($1 == .source ? 99 : $1.rawValue) }, id: \.self) { rate in
                let selected = rate == current
                Button { apply { $0.screenRate = rate } } label: {
                    Group {
                        if rate == .source { Image(systemName: setup.kind == .macWindow ? "macwindow" : "display") }
                        else { Text("\(rate.rawValue)").monospacedDigit() }
                    }.font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(selected ? SetbeamChrome.raised : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }.buttonStyle(ChromeButtonStyle())
                    .help(rate == .source ? (setup.kind == .macWindow ? "Match source, up to 30 fps" : "Match display") : rate.title)
                    .accessibilityLabel(rate == .source ? "Match source" : rate.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Text("fps").font(.caption2).foregroundStyle(.tertiary).frame(width: 30)
        }.padding(2).background(SetbeamChrome.segment, in: RoundedRectangle(cornerRadius: 9))
            .disabled(model.busy)
            .help("Capture frame rate. Applies to this Mac and the shared feed. Viewer frame rate can be lower.")
            .accessibilityElement(children: .contain).accessibilityLabel("Capture frame rate")
    }

    private func tiles(_ setup: SourceSetup) -> some View {
        HStack(spacing: 8) {
            if setup.kind.isMacCapture {
                AudienceToggleTile(title: "Cursor ring", symbol: "circle.dashed", tint: SetbeamChrome.blue,
                    hint: "Adds a ring to your cursor in this source's picture for you and viewers. It updates with the video.",
                    isOn: Binding(get: { model.presenterCursorHighlight }, set: { value in apply { $0.presenterCursorHighlight = value } }))
                    .disabled(!model.state.monitoring || model.busy)
            }
            if setup.kind != .sample { rememberTile(setup) }
            if setup.kind.isMacCapture {
                AudienceToggleTile(title: "No sound", symbol: "speaker.slash", tint: .gray,
                    hint: setup.kind == .macWindow ? "Application windows have no sound." : "Display capture has no sound.",
                    isOn: .constant(false)).disabled(true)
            } else if setup.kind == .capture {
                soundTile(setup)
            } else if setup.kind == .accsoon && !setup.sourceWiFi.isEmpty {
                AudienceToggleTile(title: "Rejoin", symbol: "wifi.circle", tint: SetbeamChrome.blue,
                    hint: "Rejoin \(setup.sourceWiFi) automatically. Off by default. Setbeam never switches networks while viewers depend on Wi-Fi.",
                    isOn: Binding(get: { model.transmitterRejoin || rejoinPending }, set: setRejoin))
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func rememberTile(_ setup: SourceSetup) -> some View {
        AudienceToggleTile(title: "Remember", symbol: "pin", tint: SetbeamChrome.blue,
            hint: "Remember after the picture is confirmed. Sharing always starts off.",
            isOn: Binding(get: { model.rememberSetup }, set: { value in apply { $0.remember = value } }))
            .overlay(alignment: .topTrailing) {
                if model.rememberFailed {
                    Button { model.renameSource(model.setup?.name ?? "", remember: true) } label: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }.buttonStyle(.plain).padding(6).help("Couldn't save this connection. Try again.")
                        .accessibilityLabel("Try saving again")
                } else if model.setupRemembered {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(SetbeamChrome.greenText).padding(6)
                        .help("Saved for next launch").accessibilityLabel("Saved for next launch")
                }
            }
            .overlay(alignment: .topLeading) {
                if let saved = model.provenSetup {
                    Button { model.forgetSetup() } label: {
                        Image(systemName: "trash").font(.system(size: 10)).foregroundStyle(.secondary).padding(7).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Forget \(saved.name)").accessibilityLabel("Forget \(saved.name)")
                }
            }
    }

    private func soundTile(_ setup: SourceSetup) -> some View {
        let devices = model.captureDevices.filter(\.audio)
        let selected = setup.audioID ?? ""
        let available = selected.isEmpty || devices.contains { $0.id == selected }
        return Menu {
            Button { chooseAudio("") } label: { if selected.isEmpty { Label("No sound", systemImage: "checkmark") } else { Text("No sound") } }
            ForEach(devices) { device in
                Button { chooseAudio(device.id) } label: {
                    if device.id == selected { Label(device.name, systemImage: "checkmark") } else { Text(device.name) }
                }
            }
        } label: {
            VStack(spacing: 7) {
                Image(systemName: selected.isEmpty ? "speaker.slash" : available ? "speaker.wave.2" : "exclamationmark.triangle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(selected.isEmpty ? Color.secondary : .white)
                    .frame(width: 32, height: 32)
                    .background(selected.isEmpty ? Color.primary.opacity(0.08) : available ? SetbeamChrome.blue : .orange, in: Circle())
                Text(selected.isEmpty ? "No sound" : devices.first { $0.id == selected }?.name ?? "Disconnected")
                    .font(.system(size: 11, weight: .medium)).lineLimit(1).truncationMode(.middle)
            }.frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).disabled(model.busy)
            .help("Sound input. Uses only the input you choose.")
            .accessibilityLabel("Sound input").accessibilityValue(selected.isEmpty ? "No sound" : devices.first { $0.id == selected }?.name ?? "Disconnected")
    }

    private var passwordRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "key").foregroundStyle(.secondary).accessibilityHidden(true)
            SecureField("Transmitter Wi-Fi password", text: $password).textFieldStyle(.roundedBorder)
                .onSubmit { apply { $0.rejoin = true; $0.openNetwork = false; $0.password = password } }
            iconButton("Open network, no password", symbol: "lock.open") { apply { $0.rejoin = true; $0.openNetwork = true; $0.password = "" } }
        }
    }

    private func iconButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold)).frame(width: 26, height: 26).contentShape(Rectangle())
        }.buttonStyle(ChromeButtonStyle()).foregroundStyle(.secondary).help(title).accessibilityLabel(title)
    }

    private func setRejoin(_ value: Bool) {
        guard value else { rejoinPending = false; apply { $0.rejoin = false }; return }
        if model.transmitterOpenNetwork || !model.transmitterWiFiPassword.isEmpty {
            apply { $0.rejoin = true }
        } else {
            rejoinPending = true
        }
    }

    private func commitName() {
        guard let setup = model.setup, setup.kind != .sample else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { name = setup.name; return }
        if title != setup.name { apply { $0.name = title } }
    }

    private func chooseAudio(_ id: String) {
        guard let setup = model.setup, id != (setup.audioID ?? "") else { return }
        if model.state.sharing { pendingAudio = id } else { apply { $0.audioID = id } }
    }

    /// Applies one change through the same plan the earlier Save used, so each effect is unchanged.
    private func apply(_ change: (inout SourceDetailsDraft) -> Void) {
        guard !model.busy, let setup = model.setup else { return }
        let current = Self.values(model)
        var next = current
        change(&next)
        guard next != current, let plan = next.plan(for: setup, current: current) else { return }
        if let rejoin = plan.rejoin {
            guard model.setTransmitterRejoin(rejoin.enabled, password: rejoin.password, openNetwork: rejoin.openNetwork) else { return }
            rejoinPending = false
        }
        if next.screenRate != current.screenRate || plan.presenterCursorHighlight != nil, let rate = plan.captureRate {
            model.setVideoSettings(quality: model.audienceQuality, frameRate: model.audienceFrameRate,
                                   screenRate: rate, presenterCursorHighlight: plan.presenterCursorHighlight)
        }
        if plan.nameOrRememberChanged { model.renameSource(plan.source.name, remember: plan.remember) }
        if plan.reconnect { model.connect(plan.source, remember: plan.remember) }
    }
}

struct NetworkSourceView: View {
    @ObservedObject var model: SessionModel
    @State private var address: String
    @State private var name: String
    @State private var sourceWiFi: String
    @State private var remember: Bool
    @State private var problem: String?
    @FocusState private var streamFocused: Bool

    init(model: SessionModel) {
        self.model = model
        let current = model.setup?.kind == .network
        _address = State(initialValue: model.savedNetworkURL)
        _remember = State(initialValue: model.rememberSetup)
        _name = State(initialValue: current ? model.setup?.name ?? "Network source" : "Network source")
        _sourceWiFi = State(initialValue: current ? model.setup?.sourceWiFi ?? "" : "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Enter Stream Address").font(.title2.weight(.semibold))
            Text("Receive a computer display, camera, or another output over RTSP.").foregroundStyle(.secondary)
            Form {
                TextField("Source name", text: $name)
                TextField("Stream address", text: $address, prompt: Text("rtsp://source:port/path")).focused($streamFocused).accessibilityLabel("Stream address")
                TextField("Source Wi-Fi", text: $sourceWiFi, prompt: Text("Optional, for reconnect guidance"))
                Toggle("Remember after picture is confirmed", isOn: $remember)
            }
            Text("Use a complete H.264 RTSP address. Saved addresses and credentials stay in Keychain.")
                .font(.caption).foregroundStyle(.secondary)
            if model.state.sharing {
                Label("Connecting puts viewers on Hold. Resume after checking the new picture.", systemImage: "pause.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            HStack {
                Button("Back to Sources") { model.openSources() }.keyboardShortcut("[", modifiers: .command)
                Spacer()
                Button("Cancel") { model.sheet = nil }.keyboardShortcut(.cancelAction)
                Button("Connect", action: connect).buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.busy)
            }
        }.padding(24).frame(width: 480).onAppear { streamFocused = true }.onExitCommand { model.sheet = nil }
    }
    private func connect() {
        do { _ = try VideoSource.network(address).validated() }
        catch { problem = error.localizedDescription; return }
        var setup = model.setup?.kind == .network && model.savedNetworkURL == address ? model.setup! : SourceSetup(kind: .network, name: name)
        setup.name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Network source" : name
        setup.networkAddress = VideoSource.safeAddress(address); setup.sourceWiFi = sourceWiFi
        model.connect(setup, address: address, remember: remember)
    }
}


extension InputKind {
    var detailsTitle: String {
        switch self {
        case .sample: return "Sample feed"
        case .macScreen: return "This Mac's screen"
        case .macWindow: return "Application window"
        case .capture: return "Camera or capture device"
        case .network: return "Network stream"
        case .incoming: return "Incoming stream"
        case .accsoon: return "Wireless transmitter"
        }
    }
}

