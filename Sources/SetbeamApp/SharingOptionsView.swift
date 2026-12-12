import SwiftUI
import SetbeamCore

/// The LIVE menu: Hold and Stop first, then who can join and point, then viewer quality.
/// Network and local address are set once in Settings; People shows the current invitation.
struct AudienceControlsView: View {
    @ObservedObject var model: SessionModel
    var dismiss: () -> Void = {}

    private var sharing: AudiencePresentation { model.audiencePresentation }
    private var draft: Binding<SharingOptionsDraft> {
        Binding(get: { model.sharingDraft ?? SharingOptionsDraft(address: model.localAddressLabel, network: model.networkChoice, quality: model.audienceQuality, frameRate: model.audienceFrameRate) },
                set: { model.sharingDraft = $0 })
    }
    private var outputChanged: Bool { draft.wrappedValue.quality != model.audienceQuality || draft.wrappedValue.frameRate != model.audienceFrameRate }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.state.sharing || model.canStopSharing || model.stoppingSharing { commands }
            if sharing.needsAttention || sharing.isChanging {
                Label(sharing.visibleOutputDetail(pictureConfirmed: model.audiencePreviewPlaying, hasAudio: model.audienceHasAudio),
                      systemImage: sharing.symbol).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            tiles
            output
        }.padding(12).frame(width: 300)
            .onAppear { model.prepareSharingDraft() }
    }

    private var commands: some View {
        HStack(spacing: 8) {
            if model.state.sharing {
                let resume = sharing.primaryTarget == .resume
                bigButton(sharing.primaryTitle, symbol: sharing.primarySymbol,
                          tint: resume ? SetbeamChrome.greenText : SetbeamChrome.amberText,
                          fill: resume ? SetbeamChrome.green : SetbeamChrome.amber, help: sharing.primaryHelp) {
                    model.performAudienceAction(); dismiss()
                }.disabled(!sharing.primaryEnabled)
                if sharing.phase == .failedResume {
                    bigButton("Hold", symbol: "pause.fill", tint: SetbeamChrome.amberText, fill: SetbeamChrome.amber,
                              help: "Keep viewers on Hold") { model.setAudienceHold(true); dismiss() }
                        .disabled(model.busy)
                }
            }
            bigButton("Stop", symbol: "stop.circle", tint: SetbeamChrome.red, fill: SetbeamChrome.red,
                      help: "Stop Sharing. End viewer access. Your local monitor continues.") { model.stopSharing(); dismiss() }
                .disabled(!model.canStopSharing).accessibilityLabel("Stop Sharing")
        }
    }

    private func bigButton(_ title: String, symbol: String, tint: Color, fill: Color, help: String,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(fill.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(ChromeButtonStyle()).help(help).accessibilityHint(help)
    }

    private var tiles: some View {
        HStack(spacing: 8) {
            AudienceToggleTile(title: "Ask first", symbol: "hand.raised", tint: SetbeamChrome.amber, onTint: SetbeamChrome.onAmber,
                               hint: approvalDetail, isOn: Binding(get: { model.viewerApproval }, set: { model.setViewerApproval($0) }))
                .disabled(!model.canChangeViewerApproval)
            PointersTile(model: model)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private var approvalDetail: String {
        if model.applyingViewerApproval { return "Applying the approval setting…" }
        if let host = model.shortAddressHost {
            return "Viewers enter a name and wait for you to admit them, including anyone who types \(host)."
        }
        return "Viewers enter a name and wait for you to admit them."
    }

    private let quickFrameRates = [VideoFrameRate.source, .fps24, .fps25, .fps30]
    private let slowFrameRates = [VideoFrameRate.fps1, .fps5, .fps10, .fps15]

    private var output: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                ForEach([AudienceQuality.light, .balanced, .best], id: \.self) { quality in
                    segment(selected: draft.wrappedValue.quality == quality,
                            title: "\(quality.title) · \(quality.kilobits / 1000) Mbps per viewer", height: 40) {
                        draft.wrappedValue.quality = quality
                    } content: {
                        QualityBars(level: quality.kilobits == 12_000 ? 3 : quality.kilobits == 6_000 ? 2 : 1, scale: 1.4)
                    }
                }
                frameRateMenu
            }.padding(2).background(SetbeamChrome.segment, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityElement(children: .contain).accessibilityLabel("Viewer picture quality")
            if outputChanged {
                HStack(spacing: 8) {
                    if model.state.sharing {
                        Text("Viewers will reconnect.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Button("Apply Output") {
                        let value = draft.wrappedValue
                        model.setVideoSettings(quality: value.quality, frameRate: value.frameRate, screenRate: model.screenFrameRate)
                    }.disabled(model.busy).controlSize(.small).accessibilityLabel("Apply Viewer Output")
                }
            }
        }
    }

    /// Frame rate is infrequent, so it stays one click deeper.
    private var frameRateMenu: some View {
        let selectedRate = draft.wrappedValue.frameRate
        return Menu {
            ForEach(quickFrameRates + slowFrameRates, id: \.self) { rate in
                Button { draft.wrappedValue.frameRate = rate } label: {
                    let title = rate == .source ? "Match source" : rate.title
                    if selectedRate == rate { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        } label: {
            Group {
                if selectedRate == .source { Image(systemName: "ellipsis") }
                else { Text("\(selectedRate.rawValue)").font(.caption.weight(.semibold)).monospacedDigit() }
            }.frame(width: 30, height: 40)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .background(selectedRate == .source ? .clear : SetbeamChrome.raised, in: RoundedRectangle(cornerRadius: 8))
            .help("Viewer frame rate · \(selectedRate == .source ? "Match source" : selectedRate.title)")
            .accessibilityLabel("Viewer frame rate").accessibilityValue(selectedRate.title)
    }

    private func segment<Content: View>(selected: Bool, title: String, height: CGFloat, action: @escaping () -> Void,
                                       @ViewBuilder content: () -> Content) -> some View {
        Button(action: action) {
            content()
                .frame(maxWidth: .infinity, minHeight: height)
                .foregroundStyle(selected ? .primary : .secondary)
                .background(selected ? SetbeamChrome.raised : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }.buttonStyle(ChromeButtonStyle()).help(title).accessibilityLabel(title)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

}

/// A Control Center-style switch. The tile is one accessible toggle with its own hint.
struct AudienceToggleTile: View {
    let title: String
    let symbol: String
    let tint: Color
    var onTint: Color = .white
    let hint: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button { isOn.toggle() } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isOn ? onTint : .secondary)
                    .frame(width: 32, height: 32)
                    .background(isOn ? tint : Color.primary.opacity(0.08), in: Circle())
                Text(title).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                    .foregroundStyle(enabled ? .primary : .secondary)
            }.frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(ChromeButtonStyle())
            .help(hint)
            .accessibilityLabel(title).accessibilityHint(hint)
            .accessibilityValue(isOn ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
    }
}

/// Settings ▸ Network: where viewers connect and the readable local address. Choosing a network
/// applies it; while sharing it asks first, because the change stops sharing and reconnects viewers.
struct NetworkSettingsView: View {
    @ObservedObject var model: SessionModel
    @State private var pendingNetwork: String?
    @State private var addressDraft: String?

    private var preferred: NetworkAddress? { NetworkAddress.preferred(in: model.networks) }
    private var localProblem: LocalAddressName.Problem? {
        guard let addressDraft, case .failure(let problem) = LocalAddressName.validated(addressDraft) else { return nil }
        return problem
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 6) {
                    Text("Viewers join on").font(.title3.weight(.semibold))
                    InfoMark("Viewers' phones and computers must be on this network. Changing it while sharing stops sharing; your local monitor continues. Wi-Fi join-code details are in People.")
                }
                NetworkList {
                    ForEach(model.networks, id: \.interface) { network in
                        networkRow(network.name, symbol: network.wireless ? "wifi" : "cable.connector",
                                   auto: network.interface == preferred?.interface,
                                   selected: isSelected(network), help: network.label) { choose(network) }
                    }
                    if !known(model.networkChoice) {
                        networkRow("\(model.networkChoice) · Unavailable", symbol: "exclamationmark.triangle", auto: false,
                                   selected: true, help: "The saved network is not connected") {}
                    }
                    networkRow("This Mac only", symbol: "lock", auto: false, selected: model.networkChoice == "lo0",
                               help: "Only this Mac can open the viewing link") { request("lo0") }
                }
                NetworkList { address }
            }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(minHeight: 520).disabled(model.busy)
            .confirmationDialog("Change viewing network and stop sharing?", isPresented: Binding(
                get: { pendingNetwork != nil }, set: { if !$0 { pendingNetwork = nil } }), titleVisibility: .visible) {
                Button("Stop Sharing and Change Network", role: .destructive) {
                    if let pendingNetwork { model.changeViewingNetwork(pendingNetwork) }
                    pendingNetwork = nil
                }
                Button("Cancel", role: .cancel) { pendingNetwork = nil }
            } message: {
                Text("Current viewers lose access. Start sharing again to invite them on the new network. Local monitoring continues.")
            }
    }

    private func known(_ choice: String) -> Bool {
        choice == "automatic" || choice == "lo0" || model.networks.contains { $0.interface == choice }
    }
    private func isSelected(_ network: NetworkAddress) -> Bool {
        model.networkChoice == network.interface || model.networkChoice == "automatic" && network.interface == preferred?.interface
    }
    /// The automatically chosen network stays automatic, so it follows the Mac to another network later.
    private func choose(_ network: NetworkAddress) {
        request(network.interface == preferred?.interface ? "automatic" : network.interface)
    }
    private func request(_ choice: String) {
        guard choice != model.networkChoice else { return }
        if model.state.sharing { pendingNetwork = choice } else { model.changeViewingNetwork(choice) }
    }

    private func networkRow(_ title: String, symbol: String, auto: Bool, selected: Bool, help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RowIcon(symbol: symbol, tint: selected ? SetbeamChrome.admit : nil)
                Text(title).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                if auto {
                    Text("AUTO").font(.system(size: 10, weight: .bold)).tracking(0.5).foregroundStyle(SetbeamChrome.blue)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(SetbeamChrome.blue.opacity(0.16), in: RoundedRectangle(cornerRadius: 5))
                        .help("Chosen automatically from this Mac's current connection")
                }
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(SetbeamChrome.greenText)
                    .opacity(selected ? 1 : 0)
            }.frame(height: 44).padding(.horizontal, 12).contentShape(Rectangle())
        }.buttonStyle(.plain).help(help)
            .accessibilityLabel(auto ? "\(title), automatic" : title)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var hostLabel: String { LocalAddressName.host(model.localAddress.activeLabel ?? model.localAddressLabel) }

    /// One editable name, then a labeled switch for each job it can do. The typed address shows its
    /// Ask first requirement before the switch is flipped.
    @ViewBuilder private var address: some View {
        let enabled = model.canInviteOtherDevices
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                RowIcon(symbol: "globe", tint: nil)
                if enabled {
                    HStack(spacing: 2) {
                        TextField("Local address name", text: Binding(get: { addressDraft ?? model.localAddressLabel }, set: { addressDraft = $0 }))
                            .textFieldStyle(.plain).font(.system(.body, design: .monospaced)).fixedSize()
                            .accessibilityLabel("Local address name").onSubmit(applyAddress)
                        Text(".local").font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                    }
                    if addressDraft != nil && addressDraft != model.localAddressLabel {
                        Button(action: applyAddress) { Image(systemName: "checkmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(SetbeamChrome.blue).disabled(localProblem != nil)
                            .help(model.state.sharing ? "Rename. Viewers using the previous name need the new link." : "Rename")
                            .accessibilityLabel("Apply Address")
                    }
                } else {
                    Text(hostLabel).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if model.localAddressStatus.attention && model.localAddressEnabled {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).help(model.localAddressStatus.text)
                        .accessibilityLabel(model.localAddressStatus.text)
                }
            }
            Text(enabled ? "A name on this network that replaces the IP address. It exists only while sharing."
                 : "Unavailable on This Mac only. Choose a viewing network above.")
                .font(.caption).foregroundStyle(.secondary).padding(.leading, 40).fixedSize(horizontal: false, vertical: true)
            if let localProblem {
                Text(localProblem.message).font(.caption).foregroundStyle(.orange).padding(.leading, 40)
            }
        }.padding(.horizontal, 12).padding(.vertical, 10)
        Divider()
        switchRow("Use in viewing links", detail: "Links and codes keep their private code",
                  help: "Viewers on this network can open \(hostLabel) in place of the IP address. QR codes keep the IP address for devices that cannot open .local names.",
                  isOn: Binding(get: { model.localAddressEnabled }, set: { model.setLocalAddress(enabled: $0, label: model.localAddressLabel) }))
            .disabled(!enabled)
        Divider()
        VStack(alignment: .leading, spacing: 6) {
            switchRow("Let viewers type it", detail: typedDetail,
                      help: "Viewers type \(hostLabel.unbrokenHyphens) to ask to join. You admit every request. It never reveals the viewing code.",
                      isOn: Binding(get: { model.shortAddressEnabled }, set: { model.setShortAddress(enabled: $0) }))
                .disabled(!enabled || (!model.viewerApproval && !model.shortAddressEnabled))
            if enabled && !model.viewerApproval {
                HStack(spacing: 8) {
                    Label("Needs Ask first", systemImage: "hand.raised").font(.caption).foregroundStyle(SetbeamChrome.amberText)
                    Button("Turn On Ask First") { model.setViewerApproval(true) }.controlSize(.small)
                        .disabled(!model.canChangeViewerApproval)
                        .help("Every new viewer will need your approval")
                }.padding(.leading, 52).padding(.bottom, 10)
            } else if enabled && model.shortAddressEnabled && model.viewerApproval && model.shortAddressStatus.attention {
                Label(model.shortAddressStatus.text.unbrokenHyphens, systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 52).padding(.trailing, 12).padding(.bottom, 10)
            }
        }
    }

    private var typedDetail: String {
        if model.shortAddressEnabled && !model.localAddressEnabled { return "Waits for the name in viewing links" }
        return "Opens an ask-to-join page"
    }

    private func switchRow(_ title: String, detail: String, help: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }.toggleStyle(.switch).tint(SetbeamChrome.green)
            .padding(.leading, 52).padding(.trailing, 12).frame(minHeight: 48)
            .help(help).accessibilityHint(help)
    }

    private func applyAddress() {
        guard let addressDraft, localProblem == nil else { return }
        model.setLocalAddress(enabled: model.localAddressEnabled, label: addressDraft)
        self.addressDraft = nil
    }
}

/// A grouped list in Settings: one rounded container with rows separated by hairlines.
private struct NetworkList<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)) }
    }
}

private struct RowIcon: View {
    let symbol: String
    let tint: Color?
    var body: some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .medium))
            .foregroundStyle(tint == nil ? Color.secondary : .white)
            .frame(width: 28, height: 28)
            .background(tint ?? Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityHidden(true)
    }
}

/// Explanations live behind ⓘ: hover shows them, a click pins them in a popover.
struct InfoMark: View {
    let text: String
    @State private var shown = false
    init(_ text: String) { self.text = text }
    var body: some View {
        Button { shown.toggle() } label: {
            Image(systemName: "info.circle").foregroundStyle(.secondary).contentShape(Rectangle())
        }.buttonStyle(.plain).help(text).accessibilityLabel("More information").accessibilityHint(text)
            .popover(isPresented: $shown) {
                Text(text).font(.callout).fixedSize(horizontal: false, vertical: true).padding(16).frame(width: 280)
            }
    }
}

/// The text column is hidden from accessibility because the native switch already owns its label and hint.
struct SharingSwitch: View {
    let title: String
    var detail = ""
    var hint: String?
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(enabled ? .primary : .secondary).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(enabled ? .secondary : .tertiary) }
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).fixedSize()
                .accessibilityLabel(title).accessibilityHint(hint ?? detail).help(hint ?? detail)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct QualityBars: View {
    let level: Int
    var scale: CGFloat = 1
    var body: some View {
        HStack(alignment: .bottom, spacing: 2 * scale) {
            ForEach(1...3, id: \.self) { bar in
                RoundedRectangle(cornerRadius: scale)
                    .opacity(bar <= level ? 1 : 0.25)
                    .frame(width: 3 * scale, height: CGFloat(4 + bar * 4) * scale)
            }
        }.accessibilityHidden(true)
    }
}

/// Pointers with their two display choices inside the same tile. The choices appear once
/// viewers may point, so the menu has one pointer control instead of three.
struct PointersTile: View {
    @ObservedObject var model: SessionModel
    private let hint = "Let admitted viewers point at the picture."

    var body: some View {
        let on = model.sharedPointers
        VStack(spacing: 6) {
            Button { model.setSharedPointers(!on) } label: {
                VStack(spacing: 7) {
                    Image(systemName: "cursorarrow").font(.system(size: 15, weight: .medium))
                        .foregroundStyle(on ? .white : .secondary)
                        .frame(width: 32, height: 32)
                        .background(on ? SetbeamChrome.blue : Color.primary.opacity(0.08), in: Circle())
                    Text("Pointers").font(.system(size: 11, weight: .medium)).lineLimit(1)
                }.frame(maxWidth: .infinity).contentShape(Rectangle())
            }.buttonStyle(ChromeButtonStyle()).help(hint)
                .accessibilityLabel("Pointers").accessibilityHint(hint)
                .accessibilityValue(on ? "On" : "Off").accessibilityAddTraits(.isToggle)
            if on {
                HStack(spacing: 6) {
                    option("Show pointers on this Mac", symbol: "eye",
                           hint: "Show viewer pointers on the local monitor and floating preview.",
                           isOn: model.pointersOnThisMac) { model.setPointersOnThisMac(!model.pointersOnThisMac) }
                    if model.setup?.kind == .macScreen {
                        option("Show pointers on the shared display", symbol: "display",
                               hint: "Draw viewer pointers on the shared display without capturing them or taking clicks.",
                               isOn: model.pointersOnSourceDisplay) { model.setPointersOnSourceDisplay(!model.pointersOnSourceDisplay) }
                            .disabled(!model.canShowPointersOnSourceDisplay)
                    }
                }
            }
        }.padding(.vertical, 9).frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
    }

    private func option(_ title: String, symbol: String, hint: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
                .foregroundStyle(isOn ? SetbeamChrome.blue : .secondary)
                .frame(width: 28, height: 22)
                .background(isOn ? SetbeamChrome.blue.opacity(0.2) : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(ChromeButtonStyle()).help(hint)
            .accessibilityLabel(title).accessibilityHint(hint)
            .accessibilityValue(isOn ? "On" : "Off").accessibilityAddTraits(.isToggle)
    }
}
