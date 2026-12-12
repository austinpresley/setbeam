import AppKit
import SwiftUI
import SetbeamCore

struct SharingPanel: View {
    @ObservedObject var model: SessionModel
    var detached = false
    @AccessibilityFocusState private var focusedTab: SharingSection?
    var body: some View {
        VStack(spacing: 0) {
            if detached {
                HStack { Spacer(); SharingTally(model: model) }.padding(12).background(SetbeamChrome.toolbar)
                Divider()
            }
            tabs
            Divider()
            if detached, let error = model.error {
                Label(error, systemImage: "exclamationmark.circle").font(.caption)
                    .padding(8).foregroundStyle(SetbeamChrome.amberText)
            }
            if model.sharingSection == .chat {
                SessionChatView(model: model).frame(maxHeight: .infinity).layoutPriority(1)
            }
            else {
            ScrollViewReader { scroll in
                ScrollView {
                    Group {
                        switch model.sharingSection ?? .viewers {
                        case .viewers: SharingPeopleView(model: model) { focusedTab = .viewers }
                        case .chat: EmptyView()
                        }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).id("sharing-top")
                }
                .onChange(of: model.sharingSection) { _, _ in scroll.scrollTo("sharing-top", anchor: .top) }
            }
            }
        }.frame(minWidth: SharingPanelLayout.width, maxWidth: .infinity, maxHeight: .infinity)
            .background(SetbeamChrome.panel)
            .accessibilityElement(children: .contain).accessibilityLabel("Sharing")
            .accessibilityIdentifier("sharingPanel")
            .task(id: model.sharingFocusRequest) {
                guard detached == model.sharingInWindow else { return }
                focusedTab = model.sharingSection ?? .viewers
            }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(SharingSection.allCases) { section in
                    let badge = section == .viewers ? model.pendingViewers.count : section == .chat ? model.chatUnreadCount : 0
                    let selected = section == (model.sharingSection ?? .viewers)
                    Button { model.showSharing(section) } label: {
                        Image(systemName: section.symbol).font(.system(size: 16))
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .foregroundStyle(selected ? .primary : .secondary)
                            .background(selected ? SetbeamChrome.raised : .clear, in: RoundedRectangle(cornerRadius: 6))
                            .shadow(color: selected ? .black.opacity(0.13) : .clear, radius: 1, y: 1)
                            .contentShape(Rectangle())
                            .overlay(alignment: .topTrailing) {
                                if badge > 0 {
                                    ChromeBadge(count: badge, color: section == .viewers ? SetbeamChrome.amber : SetbeamChrome.red,
                                                foreground: section == .viewers ? SetbeamChrome.onAmber : .white)
                                        .padding(.trailing, 2)
                                }
                            }
                    }.buttonStyle(ChromeButtonStyle())
                        .help(section.rawValue).accessibilityLabel(section.rawValue)
                        .accessibilityValue(badge == 0 ? "" : "\(badge) \(section == .viewers ? "waiting" : "unread")")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityFocused($focusedTab, equals: section)
                }
            }.padding(2).background(SetbeamChrome.segment, in: RoundedRectangle(cornerRadius: 8))
            if !detached {
                ChromeIconButton("Open Sharing in a separate window", symbol: "arrow.up.right.square", size: 28) { model.showSharingInWindow() }
                ChromeIconButton("Close Sharing panel", symbol: "xmark", size: 28) { model.closeSharing() }
            }
        }.padding(.horizontal, 12).padding(.vertical, 12)
    }

}

struct SharingWindowView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        SharingPanel(model: model, detached: true)
            .frame(minWidth: 320, idealWidth: 360, minHeight: 400, idealHeight: 640)
            .background(SharingWindowLifecycle(model: model).frame(width: 0, height: 0))
            .toolbar {
                ToolbarItem { Button { model.dockSharing() } label: { Label("Show Sharing beside the monitor", systemImage: "rectangle.righthalf.inset.filled") }
                    .help("Show Sharing beside the monitor").disabled(!model.sharingCanDock) }
            }
    }
}

/// One home for bringing people in and seeing who is there. The codes are large while nobody
/// has joined; once requests or viewers appear the same invitation collapses to a card whose chevron
/// opens the same tools in place. An address problem stays pinned on the card above the requests.
struct SharingPeopleView: View {
    @ObservedObject var model: SessionModel
    var returnAccessibilityFocus: () -> Void = {}

    private var nobodyYet: Bool { model.admittedViewers.isEmpty && model.pendingViewers.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if nobodyYet {
                SharingInviteView(model: model)
            } else {
                CompactInvitationCard(model: model)
            }
            if model.state.sharing && model.canInviteOtherDevices && !(model.setupCheck.passed && !nobodyYet) {
                Divider()
                ReadinessStrip(model: model)
            }
            if !nobodyYet {
                SharingViewersView(model: model, returnAccessibilityFocus: returnAccessibilityFocus)
            }
        }
    }
}

/// The full invitation, collapsed. The chevron opens Wi-Fi, address and print in place and stays open
/// while more people arrive.
struct CompactInvitationCard: View {
    @ObservedObject var model: SessionModel
    @State private var printProblem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { model.showJoinCodes() } label: {
                    Group {
                        if let url = model.viewingInvitation?.ipURL {
                            QRView(payload: url.absoluteString, size: 52, inset: 4)
                        } else {
                            Image(systemName: "qrcode").font(.system(size: 26)).foregroundStyle(.secondary)
                                .frame(width: 52, height: 52)
                                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }.buttonStyle(.plain).disabled((model.viewingInvitation == nil && model.wifiSSID.isEmpty))
                    .help("Enlarge codes").accessibilityLabel("Enlarge viewing QR code")
                VStack(alignment: .leading, spacing: 4) {
                    SessionTitleField(model: model, font: .callout.weight(.semibold))
                    if !model.canInviteOtherDevices {
                        Button { model.showViewingNetwork() } label: { Label("Choose Network…", systemImage: "lock") }
                            .buttonStyle(.link).lineLimit(1)
                            .help("This Mac only. Choose a viewing network in Settings")
                            .accessibilityLabel("This Mac only. Choose Network…")
                    } else if !model.wifiSSID.isEmpty {
                        Label(model.wifiSSID, systemImage: "wifi").lineLimit(1).foregroundStyle(.secondary).help(model.wifiSSID)
                    } else {
                        Label(model.viewingInvitation == nil ? "Waiting" : "Watch", systemImage: "play.rectangle")
                            .foregroundStyle(.secondary).lineLimit(1).help(model.viewingInvitation == nil ? model.viewingCodeStatus : "Watch the feed")
                    }
                }.font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                ChromeIconButton(model.copiedLink ? "Link copied" : "Copy link", symbol: model.copiedLink ? "checkmark" : "doc.on.doc", size: 28,
                                 hint: model.copiedLink ? "Link copied" : model.copyLinkHelp) { model.copyLink() }
                    .disabled(model.viewingInvitation == nil).foregroundStyle(.secondary)
                ChromeIconButton("Invitation tools", symbol: model.invitationToolsExpanded ? "chevron.up" : "chevron.down", size: 28,
                                 selected: model.invitationToolsExpanded,
                                 hint: model.invitationToolsExpanded ? "Hide Wi-Fi, address and print" : "Show Wi-Fi, address and print",
                                 value: model.invitationToolsExpanded ? "Expanded" : "Collapsed") {
                    model.invitationToolsExpanded.toggle()
                }.foregroundStyle(.secondary)
            }
            // Open tools carry the same fix on the address row, so the pinned line shows only while collapsed.
            if model.invitationToolsExpanded { tools } else { InvitationAddressAlert(model: model) }
        }.padding(10)
            .background(SetbeamChrome.raised, in: RoundedRectangle(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(SetbeamChrome.line, lineWidth: 1).allowsHitTesting(false) }
            .accessibilityElement(children: .contain).accessibilityLabel("Invitation")
    }

    /// The same tools as the full invitation: session title, Wi-Fi, address and the codes.
    private var tools: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            ViewingWiFiRow(model: model)
            if model.state.sharing && (model.localAddressEnabled || model.shortAddressEnabled) && model.canInviteOtherDevices {
                InvitationAddressView(model: model)
            }
            HStack(spacing: 8) {
                Label("Codes", systemImage: "qrcode").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                ChromeIconButton("Enlarge codes", symbol: "arrow.up.left.and.arrow.down.right", size: 28) { model.showJoinCodes() }
                    .disabled(model.viewingInvitation == nil && model.wifiSSID.isEmpty).foregroundStyle(.secondary)
                ChromeIconButton("Print codes", symbol: "printer", size: 28) { printCodes() }
                    .disabled(!JoinCodeExporter.canExport(model: model)).foregroundStyle(.secondary)
            }
            if let printProblem { Text(printProblem).font(.caption).foregroundStyle(SetbeamChrome.amberText) }
        }
    }

    private func printCodes() {
        do {
            let snapshot = try JoinCodeExporter.snapshot(model: model)
            printProblem = nil
            try JoinCodeExporter.print(snapshot, model: model)
        } catch { printProblem = error.localizedDescription }
    }
}

/// A current address problem, pinned where the next invitation happens. It offers the inline fix or
/// the IP address link, so the operator can still invite the next person.
struct InvitationAddressAlert: View {
    @ObservedObject var model: SessionModel

    var body: some View {
        if model.state.sharing && model.canInviteOtherDevices && (model.localAddressEnabled || model.shortAddressEnabled) {
            if let requirement = model.shortAddressRequirement {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(SetbeamChrome.amberText).accessibilityHidden(true)
                    ShortAddressSetupAction(model: model, requirement: requirement)
                }.font(.caption)
            } else if model.localAddressStatus.attention || model.shortAddressStatus.attention {
                let text = model.localAddressStatus.attention ? model.localAddressStatus.text : model.shortAddressStatus.text
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(SetbeamChrome.amberText).accessibilityHidden(true)
                    Text(text.unbrokenHyphens).font(.caption).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if model.viewingInvitation != nil {
                        Button(model.copiedIPLink ? "Copied" : "Copy IP link") { model.copyIPLink() }
                            .controlSize(.small).help("Copy the viewing link that uses the IP address")
                    }
                }.accessibilityElement(children: .contain)
            }
        }
    }
}

/// The viewing Wi-Fi, with its scoped editor in a popover.
struct ViewingWiFiRow: View {
    @ObservedObject var model: SessionModel
    @State private var editing = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi").foregroundStyle(.secondary).accessibilityHidden(true)
            Text(model.wifiSSID.isEmpty ? "No viewing Wi-Fi" : model.wifiSSID).font(.callout).lineLimit(1)
                .foregroundStyle(model.wifiSSID.isEmpty ? .secondary : .primary)
            if !model.wifiSSID.isEmpty && !model.viewingWiFiPasswordAvailable {
                Image(systemName: "lock.trianglebadge.exclamationmark").foregroundStyle(SetbeamChrome.amberText)
                    .help("Password unavailable. Re-enter it to show the Wi-Fi code.").accessibilityLabel("Password unavailable")
            }
            Spacer(minLength: 0)
            ChromeIconButton("Edit viewing Wi-Fi", symbol: "pencil", size: 28, selected: editing) { editing.toggle() }
                .foregroundStyle(.secondary)
                .popover(isPresented: $editing, arrowEdge: .bottom) { ViewingWiFiEditor(model: model) { editing = false } }
        }.onChange(of: model.viewingWiFiEditorRequest) { _, _ in model.viewingWiFiEditorPending = false; editing = true }
            .onAppear { if model.viewingWiFiEditorPending { model.viewingWiFiEditorPending = false; DispatchQueue.main.async { editing = true } } }
    }
}

/// Replaces a separate setup test. Each step reads observed state: the outgoing picture,
/// the outgoing audio track, the viewing invitation and another device playing this output.
struct ReadinessStrip: View {
    @ObservedObject var model: SessionModel

    private struct Step: Identifiable {
        let id: String
        let symbol: String
        let label: String
        let done: Bool
        var neutral = false
        var waiting = false
        var help: String
    }

    private var steps: [Step] {
        let check = model.setupCheck
        let picture = check.picture && model.audiencePreviewPlaying
        let network = model.wifiSSID.isEmpty ? model.viewerNetworkLabel : model.wifiSSID
        return [
            Step(id: "picture", symbol: "play.rectangle", label: "Picture", done: picture,
                 help: picture ? "Viewers receive a confirmed picture" : "Waiting for the outgoing picture"),
            Step(id: "sound", symbol: check.outgoingAudio ? "speaker.wave.2" : "speaker.slash",
                 label: check.outgoingAudio ? "Sound" : "No sound", done: check.outgoingAudio, neutral: !check.outgoingAudio,
                 help: check.outgoingAudio ? "Viewers receive sound" : "This feed sends no sound to viewers"),
            Step(id: "network", symbol: "wifi", label: network, done: check.viewingAddress,
                 help: check.viewingAddress ? "Viewers on \(network) can open the link" : "Waiting for the viewing network"),
            Step(id: "device", symbol: "iphone", label: check.otherDevicePlaying ? "Playing" : "Scan",
                 done: check.otherDevicePlaying, waiting: !check.otherDevicePlaying,
                 help: check.otherDevicePlaying ? "Another device is playing this output" : "Scan Watch with a phone to test"),
        ]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index > 0 {
                    Rectangle().fill(SetbeamChrome.line).frame(height: 1.5).frame(maxWidth: 16).padding(.top, 19)
                        .accessibilityHidden(true)
                }
                stepView(step)
            }
        }.frame(maxWidth: .infinity)
            .accessibilityElement(children: .contain).accessibilityLabel("Sharing readiness")
            .onChange(of: model.setupCheck.passed) { _, passed in
                if passed { AccessibilityNotification.Announcement("Another device is playing. Setup checked.").post() }
            }
    }

    private func stepView(_ step: Step) -> some View {
        let tint: Color = step.done ? SetbeamChrome.greenText : step.waiting ? SetbeamChrome.blueText : .secondary
        return VStack(spacing: 6) {
            Image(systemName: step.symbol).font(.system(size: 16))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background((step.done ? SetbeamChrome.green : step.waiting ? SetbeamChrome.blue : Color.primary).opacity(step.done ? 0.16 : 0.07), in: Circle())
                .overlay { if step.waiting { Circle().strokeBorder(SetbeamChrome.blue, lineWidth: 1.5) } }
                .overlay(alignment: .bottomTrailing) {
                    if step.done {
                        Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 16, height: 16).background(SetbeamChrome.green, in: Circle())
                            .background(SetbeamChrome.panel, in: Circle().inset(by: -2)).offset(x: 3, y: 3)
                    }
                }
            Text(step.label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
        }.frame(width: 62)
            .help(step.help)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(step.label)
            .accessibilityValue(step.neutral ? step.help : step.done ? "Ready" : step.help)
    }
}

struct SharingViewersView: View {
    @ObservedObject var model: SessionModel
    var returnAccessibilityFocus: () -> Void = {}
    @State private var expandedViewer: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !model.pendingViewers.isEmpty {
                HStack {
                    count(model.pendingViewers.count, symbol: "hand.raised", name: "waiting to join", tint: SetbeamChrome.amberText)
                    Spacer()
                    Image(systemName: "info.circle").foregroundStyle(.secondary)
                        .help("Names and colors are chosen by viewers. Each request is a browser session.")
                        .accessibilityLabel("Names and colors are chosen by viewers and are not verified.")
                }
                ForEach(model.pendingViewers) { viewer in ViewerRequestRow(model: model, viewer: viewer, returnAccessibilityFocus: returnAccessibilityFocus) }
                Divider()
            }
            if !model.admittedViewers.isEmpty {
                HStack(spacing: 16) {
                    count(model.admittedViewers.count, symbol: "person.2", name: "joined", tint: .primary)
                    count(model.admittedViewers.filter { $0.playing && $0.health != .struggling }.count,
                          symbol: "play.fill", name: "playing without reported problems", tint: SetbeamChrome.greenText)
                    if !model.strugglingViewers.isEmpty {
                        count(model.strugglingViewers.count, symbol: "cellularbars", name: "struggling", variableValue: 0.25, tint: SetbeamChrome.amberText)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(model.admittedViewers) { viewer in
                        ViewerActivityRow(model: model, viewer: viewer, showingDetails: expandedViewer == viewer.id,
                                          returnAccessibilityFocus: returnAccessibilityFocus) {
                            expandedViewer = expandedViewer == viewer.id ? nil : viewer.id
                        }
                    }
                }.padding(.horizontal, -8)
            }
        }.onChange(of: model.viewingLink) { _, _ in expandedViewer = nil }
    }

    private func count(_ count: Int, symbol: String, name: String, variableValue: Double? = nil, tint: Color) -> some View {
        Label { Text("\(count)") } icon: { Image(systemName: symbol, variableValue: variableValue) }
            .font(.callout.weight(.semibold)).monospacedDigit()
            .foregroundStyle(tint).help("\(count) \(name)").accessibilityLabel("\(count) \(name)")
    }
}

struct SharingInviteView: View {
    @ObservedObject var model: SessionModel
    @State private var editingWiFi = false
    @State private var printProblem: String?
    @State private var addressExpanded = false

    var body: some View {
        VStack(spacing: 20) {
            SessionTitleField(model: model, centered: true)
            if model.canInviteOtherDevices {
                InvitationCodesView(model: model, codeSize: 112)
                actions
                if !model.state.sharing {
                    Text("The viewing code appears when you go live.").font(.caption).foregroundStyle(.secondary)
                } else if model.wifiSSID.isEmpty && model.viewingInvitation != nil {
                    Text(model.viewingInstructions).font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if model.state.sharing && model.viewingInvitation == nil {
                    Button("Choose Viewing Network…") { model.showViewingNetwork() }.buttonStyle(.link)
                }
                if model.state.sharing && (model.localAddressEnabled || model.shortAddressEnabled) { localAddress }
            } else {
                ViewingNetworkRequiredView(model: model)
                Button("Edit Viewing Wi-Fi…") { editingWiFi.toggle() }.buttonStyle(.link)
                    .popover(isPresented: $editingWiFi, arrowEdge: .bottom) { ViewingWiFiEditor(model: model) { editingWiFi = false } }
            }
            if let printProblem { Text(printProblem).font(.caption).foregroundStyle(SetbeamChrome.amberText) }
        }.frame(maxWidth: .infinity)
            .padding(.top, 8)
            .onChange(of: model.viewingWiFiEditorRequest) { _, _ in model.viewingWiFiEditorPending = false; editingWiFi = true }
            .onAppear { if model.viewingWiFiEditorPending { model.viewingWiFiEditorPending = false; DispatchQueue.main.async { editingWiFi = true } } }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            inviteButton(model.copiedLink ? "Link copied" : "Copy link", symbol: model.copiedLink ? "checkmark" : "doc.on.doc",
                         hint: model.copiedLink ? "Link copied" : model.copyLinkHelp) { model.copyLink() }
                .disabled(model.viewingInvitation == nil)
            inviteButton("Enlarge codes", symbol: "arrow.up.left.and.arrow.down.right") { model.showJoinCodes() }
                .disabled(!canShowCodes)
            inviteButton("Print codes", symbol: "printer") { printCodes() }
                .disabled(!JoinCodeExporter.canExport(model: model))
            inviteButton("Edit viewing Wi-Fi", symbol: "wifi", selected: editingWiFi) { editingWiFi.toggle() }
                .popover(isPresented: $editingWiFi, arrowEdge: .bottom) { ViewingWiFiEditor(model: model) { editingWiFi = false } }
        }
    }
    private var canShowCodes: Bool { model.viewingInvitation != nil || !model.wifiSSID.isEmpty }

    private func inviteButton(_ title: String, symbol: String, selected: Bool = false, hint: String? = nil,
                              action: @escaping () -> Void) -> some View {
        ChromeIconButton(title, symbol: symbol, size: 52, height: 40, iconSize: 18, selected: selected, hint: hint, action: action)
            .background(SetbeamChrome.raised, in: RoundedRectangle(cornerRadius: 9))
            .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(SetbeamChrome.line, lineWidth: 1).allowsHitTesting(false) }
    }

    private func printCodes() {
        do {
            let snapshot = try JoinCodeExporter.snapshot(model: model)
            printProblem = nil
            try JoinCodeExporter.print(snapshot, model: model)
        } catch { printProblem = error.localizedDescription }
    }

    private var localAddress: some View {
        let status = model.localAddressStatus
        let shortStatus = model.shortAddressStatus
        let activeHost = model.localViewerURL?.host
        let displayHost = activeHost ?? LocalAddressName.host(model.localAddressLabel)
        let ready = model.shortAddressEnabled ? model.shortAddressHost != nil && !model.applyingViewerApproval : activeHost != nil
        let warning = status.attention || (shortStatus.attention && model.shortAddressRequirement == nil)
        let tint: Color = warning ? SetbeamChrome.amberText : ready ? SetbeamChrome.greenText : .secondary
        return VStack(alignment: .leading, spacing: 8) {
            Button { addressExpanded.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                    Text(displayHost).font(.system(.callout, design: .monospaced))
                        .lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Image(systemName: warning ? "exclamationmark.triangle" : ready ? "checkmark" : "ellipsis")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(tint.opacity(0.13), in: Capsule())
                }.padding(.horizontal, 12).frame(minHeight: 32)
                    .background(SetbeamChrome.raised, in: RoundedRectangle(cornerRadius: 8))
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(SetbeamChrome.line, lineWidth: 1) }
                    .contentShape(Rectangle())
            }.buttonStyle(ChromeButtonStyle()).help(model.shortAddressEnabled && !status.attention ? shortStatus.text : status.text)
                .accessibilityLabel("Local address, \(displayHost)")
                .accessibilityValue(addressExpanded ? "Expanded" : "Collapsed")
            if addressExpanded {
                InvitationAddressView(model: model)
            }
        }.padding(.top, 12)
            .onChange(of: status.attention || shortStatus.attention, initial: true) { _, needsAttention in
                if needsAttention { addressExpanded = true }
            }
    }
}

/// Both presentations use the same QR payloads and active-link gate.
struct InvitationCodesView: View {
    @ObservedObject var model: SessionModel
    let codeSize: CGFloat
    var presentation = false
    var vertical = false
    var body: some View {
        if presentation {
            let layout = vertical ? AnyLayout(VStackLayout(spacing: 24)) : AnyLayout(HStackLayout(alignment: .top, spacing: 24))
            layout {
                if !model.wifiSSID.isEmpty {
                    VStack(spacing: 12) {
                        Text("1. Join Wi-Fi").font(.headline)
                        wifiCode
                        Text(model.wifiSSID).font(.headline).lineLimit(2).help(model.wifiSSID)
                    }
                }
                VStack(spacing: 12) {
                    Text(model.wifiSSID.isEmpty ? "Scan to Watch" : "2. Watch the Feed").font(.headline)
                    feedCode
                    Text(model.title).font(.headline).lineLimit(2).help(model.title)
                }
            }.frame(maxWidth: .infinity)
        } else {
            HStack(alignment: .top, spacing: 8) {
                if !model.wifiSSID.isEmpty {
                    VStack(spacing: 8) {
                        wifiCode
                        Label(model.wifiSSID, systemImage: "wifi").lineLimit(1).help(model.wifiSSID)
                            .accessibilityLabel("First, join \(model.wifiSSID)")
                    }.frame(width: codeSize)
                    Image(systemName: "arrow.right").font(.system(size: 16))
                        .foregroundStyle(.tertiary).padding(.top, 48).accessibilityHidden(true)
                }
                VStack(spacing: 8) {
                    feedCode
                    Label("Watch", systemImage: "play.rectangle")
                        .accessibilityLabel(model.wifiSSID.isEmpty ? "Watch the feed" : "Then watch the feed")
                }.frame(width: codeSize)
            }.font(.caption2).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
    }
    @ViewBuilder private var wifiCode: some View {
        if model.viewingWiFiPasswordAvailable {
            code(QRView(payload: QRCode.wifi(ssid: model.wifiSSID, password: model.wifiPassword), size: codeSize, inset: presentation ? 16 : 8),
                 label: "Wi-Fi join QR code for \(model.wifiSSID)")
        } else {
            LockedWiFiCode(model: model).frame(width: codeSize, height: codeSize)
        }
    }
    @ViewBuilder private var feedCode: some View {
        if let url = model.viewingInvitation?.ipURL {
            code(QRView(payload: url.absoluteString, size: codeSize, inset: presentation ? 16 : 8), label: "Viewing QR code")
        } else {
            Text(model.viewingCodeStatus).font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(6).frame(width: codeSize, height: codeSize)
                .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
        }
    }
    @ViewBuilder private func code<Content: View>(_ content: Content, label: String) -> some View {
        if presentation { content.accessibilityLabel(label) }
        else {
            Button { model.showJoinCodes() } label: { content }
                .buttonStyle(.plain).accessibilityLabel("Enlarge \(label)")
                .help("Click to enlarge the QR codes")
        }
    }
}

/// The Wi-Fi code's locked state, with its fix.
struct LockedWiFiCode: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock").font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            Text("Password unavailable").font(.caption.weight(.semibold))
            Button("Re-enter Wi-Fi Password…") { model.editViewingWiFi() }.buttonStyle(.link).font(.caption)
        }.multilineTextAlignment(.center).padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityElement(children: .contain).accessibilityLabel("Wi-Fi code locked. Password unavailable.")
    }
}

/// A scoped editor for the Wi-Fi viewers join: pick a network, type its password, Save. Open networks
/// come from the list; Other network… still allows typing a name and marking it open. It never changes
/// this Mac's Wi-Fi, and testing means scanning the saved code with a phone.
struct ViewingWiFiEditor: View {
    @ObservedObject var model: SessionModel
    var saved: () -> Void
    @State private var failed = false
    @State private var other = false
    @StateObject private var wifi = ViewingWiFiBrowser()
    @FocusState private var passwordFocused: Bool
    private var draft: Binding<ViewingWiFiDraft> {
        Binding(get: { model.viewingWiFiDraft ?? .init(ssid: model.wifiSSID, password: model.wifiPassword,
            openNetwork: !model.wifiSSID.isEmpty && model.wifiPassword.isEmpty && model.viewingWiFiPasswordAvailable) },
                set: { model.viewingWiFiDraft = $0; failed = false })
    }
    private var value: ViewingWiFiDraft { draft.wrappedValue }
    private var listed: Bool { wifi.networks.contains { $0.name == value.ssid } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("Viewing Wi-Fi").font(.headline)
                InfoMark("Viewers scan the Wi-Fi code to join this network. It doesn't change this Mac's Wi-Fi. macOS needs Location access to list names, and you can always type one. Personal Wi-Fi passwords are 8 to 63 characters or 64 hexadecimal digits.")
                Spacer()
                if wifi.allowed {
                    Button { model.scanViewingWiFi(wifi) } label: {
                        if wifi.scanning { ProgressView().controlSize(.small) } else { Image(systemName: "arrow.clockwise") }
                    }.buttonStyle(.borderless).disabled(!model.canScanViewingWiFi || wifi.scanning)
                        .help(model.canScanViewingWiFi ? "Look for networks again" : "Looking for networks is available while network video is idle")
                        .accessibilityLabel("Refresh networks")
                }
            }
            if wifi.allowed { networkList }
            if !wifi.allowed || other || (!value.ssid.isEmpty && !listed) { manualName }
            if !value.openNetwork && !value.ssid.isEmpty {
                SecureField("Password", text: draft.password).textFieldStyle(.roundedBorder)
                    .focused($passwordFocused).onSubmit(save)
                    .accessibilityLabel("Wi-Fi password for \(value.ssid)")
                if !value.password.isEmpty, let format = formatProblem {
                    Text(format).font(.caption).foregroundStyle(SetbeamChrome.amberText).fixedSize(horizontal: false, vertical: true)
                }
            }
            if value.ssid.utf8.count > 32 { Text("Use a Wi-Fi name of 32 bytes or fewer.").font(.caption).foregroundStyle(.orange) }
            if failed {
                Label("Couldn't save to Keychain", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            }
            HStack(spacing: 8) {
                if !value.ssid.isEmpty && !value.openNetwork && value.password.isEmpty {
                    Text("\(value.ssid) needs its password").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                } else {
                    Label("Scan with a phone to test", systemImage: "iphone").font(.caption).foregroundStyle(.secondary)
                        .help("Saving checks only the format. Scan the Wi-Fi code with a phone to test the password.")
                }
                Spacer(minLength: 4)
                Button("Cancel") { model.viewingWiFiDraft = nil; saved() }.keyboardShortcut(.cancelAction)
                Button(failed ? "Try Again" : "Save", action: save).keyboardShortcut(.defaultAction)
                    .disabled(!value.canSave)
            }
        }.padding(16).frame(width: 340)
            .onAppear { wifi.loadCached(); other = !value.ssid.isEmpty && !wifi.networks.contains { $0.name == value.ssid } && wifi.allowed }
    }

    private var networkList: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(wifi.networks) { network in
                    let selected = !other && network.name == value.ssid
                    Button {
                        other = false
                        var next = value; next.ssid = network.name; next.openNetwork = network.open
                        draft.wrappedValue = next
                        if !network.open { DispatchQueue.main.async { passwordFocused = true } }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: network.open ? "wifi" : "lock.fill").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 14)
                            Text(network.name).lineLimit(1)
                            if network.current { Text("This Mac").font(.caption2).foregroundStyle(.secondary) }
                            Spacer(minLength: 4)
                            if network.open { Text("Open").font(.caption).foregroundStyle(.secondary) }
                            if !network.supportsJoinCode { Text("Type it under Other").font(.caption).foregroundStyle(.secondary) }
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(SetbeamChrome.blueText).opacity(selected ? 1 : 0)
                        }.padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
                            .background(selected ? SetbeamChrome.blue.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                    }.buttonStyle(.plain).disabled(!network.supportsJoinCode)
                        .accessibilityLabel("\(network.name)\(network.open ? ", open network" : "")\(network.current ? ", this Mac's network" : "")")
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Button { other = true; draft.wrappedValue = .init(ssid: "", password: "") } label: {
                    HStack { Image(systemName: "ellipsis").frame(width: 14); Text("Other network…"); Spacer() }
                        .padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
                        .background(other ? SetbeamChrome.blue.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 6))
                }.buttonStyle(.plain).accessibilityAddTraits(other ? .isSelected : [])
            }
        }.frame(maxHeight: 168)
            .overlay(alignment: .center) {
                if wifi.networks.isEmpty && !wifi.scanning {
                    Text(wifi.message).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.bottom, 32)
                }
            }
            .padding(4).background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 8))
    }

    private var manualName: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Wi-Fi name", text: draft.ssid).textFieldStyle(.roundedBorder).accessibilityLabel("Wi-Fi name")
            if wifi.allowed {
                Toggle("Open network, no password", isOn: draft.openNetwork).toggleStyle(.checkbox).font(.callout)
            } else {
                HStack {
                    Button("Show nearby names") { wifi.allowNames() }.controlSize(.small)
                    Toggle("Open network", isOn: draft.openNetwork).toggleStyle(.checkbox).font(.callout)
                }
                if !wifi.message.isEmpty { Text(wifi.message).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
    }

    private var formatProblem: String? {
        let text = ViewingWiFiBrowser.passwordFormat(value.password)
        return text.hasPrefix("Password format looks valid") ? nil : text
    }

    private func save() {
        guard value.canSave else { return }
        if model.saveViewingSettings(network: model.networkChoice, ssid: value.ssid, password: value.openNetwork ? "" : value.password) {
            model.viewingWiFiDraft = nil; failed = false; saved()
        } else { failed = true }
    }
}

/// Join Codes uses this one view in its sheet and its separate window. It opens on a code that works,
/// marks unavailable choices with a lock and their reason, and keeps the network recovery in the middle
/// whenever no code can be shown.
struct JoinCodesContent: View {
    @ObservedObject var model: SessionModel
    var inWindow = false
    @Binding var floating: Bool
    @State private var choice: JoinCodeChoice?
    @State private var problem: String?

    var body: some View {
        let availability = JoinCodeAvailability(model: model)
        let current = availability.effective(choice)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 2) {
                    ForEach(JoinCodeChoice.allCases) { item in chip(item, availability: availability, selected: item == current) }
                }.padding(2).background(SetbeamChrome.segment, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityElement(children: .contain).accessibilityLabel("Codes")
                Spacer()
                if inWindow {
                    ChromeIconButton(floating ? "Stop keeping on top" : "Keep on top", symbol: floating ? "pin.fill" : "pin",
                                     selected: floating) { floating.toggle() }
                        .foregroundStyle(.secondary)
                }
            }.padding(16)
            Divider()
            GeometryReader { geometry in
                ScrollView {
                    middle(current, availability: availability, size: geometry.size)
                        .padding(20).frame(maxWidth: .infinity, minHeight: geometry.size.height - 40)
                }
            }
            Divider()
            footer(current)
        }
    }

    private func chip(_ item: JoinCodeChoice, availability: JoinCodeAvailability, selected: Bool) -> some View {
        let reason = availability.reason(item)
        return Button { choice = item } label: {
            HStack(spacing: 4) {
                if reason != nil { Image(systemName: "lock").font(.caption2) }
                Text(item.title)
            }.font(.callout.weight(.medium)).padding(.horizontal, 12).frame(minWidth: 64, minHeight: 26)
                .foregroundStyle(selected ? .primary : .secondary)
                .background(selected ? SetbeamChrome.raised : .clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(ChromeButtonStyle()).disabled(reason != nil)
            .help(reason ?? item.help)
            .accessibilityLabel(item.title).accessibilityValue(reason ?? "")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func middle(_ current: JoinCodeChoice?, availability: JoinCodeAvailability, size: CGSize) -> some View {
        let both = current == .both
        let vertical = both && size.width < 520
        let perRow: CGFloat = both && !vertical ? 2 : 1
        let byWidth = floor((size.width - 72 - (perRow - 1) * 24) / perRow / 4) * 4
        let byHeight = floor((size.height - (vertical ? 260 : 140)) / (vertical ? 2 : 1) / 4) * 4
        let codeSize = max(128, min(320, byWidth, byHeight))
        VStack(spacing: 16) {
            if let current {
                switch current {
                case .both: InvitationCodesView(model: model, codeSize: codeSize, presentation: true, vertical: vertical)
                case .watch:
                    VStack(spacing: 12) {
                        Text("Scan to Watch").font(.headline)
                        if let url = model.viewingInvitation?.ipURL {
                            QRView(payload: url.absoluteString, size: codeSize).accessibilityLabel("Viewing QR code")
                        }
                        Text(model.title).font(.headline).lineLimit(2)
                    }
                    if model.wifiSSID.isEmpty {
                        Button("Add Wi-Fi in People to show its code") { model.editViewingWiFi() }.buttonStyle(.link).font(.caption)
                    }
                case .wifi:
                    VStack(spacing: 12) {
                        Text("Join Wi-Fi").font(.headline)
                        QRView(payload: QRCode.wifi(ssid: model.wifiSSID, password: model.wifiPassword), size: codeSize)
                            .accessibilityLabel("Wi-Fi join QR code for \(model.wifiSSID)")
                        Text(model.wifiSSID).font(.headline).textSelection(.enabled)
                    }
                }
                if !availability.watch && availability.networkLimited {
                    Button("Choose Viewing Network…") { model.showViewingNetwork() }.buttonStyle(.link)
                }
            } else if availability.networkLimited {
                VStack(spacing: 12) {
                    Label(availability.watchReason ?? "Viewing code unavailable", systemImage: "lock").font(.headline)
                    Button("Choose Viewing Network…") { model.showViewingNetwork() }.buttonStyle(.borderedProminent)
                    Text("Your local monitor continues.").font(.callout).foregroundStyle(.secondary)
                }
            } else if !model.wifiSSID.isEmpty && !model.viewingWiFiPasswordAvailable {
                LockedWiFiCode(model: model).frame(width: 200, height: 200)
                if !model.state.sharing { Text("Sharing is off. Your local monitor continues.").font(.callout).foregroundStyle(.secondary) }
            } else {
                VStack(spacing: 12) {
                    Label("Sharing is off", systemImage: "lock").font(.headline)
                    Text("Your local monitor continues. Go Live to show the viewing code.").font(.callout).foregroundStyle(.secondary)
                    Button("Add Wi-Fi in People to show its code") { model.editViewingWiFi() }.buttonStyle(.link).font(.caption)
                }
            }
        }.multilineTextAlignment(.center)
    }

    private func footer(_ current: JoinCodeChoice?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Saved and printed viewing codes expire when sharing stops. Wi-Fi codes include any saved password.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange) }
            HStack {
                Group {
                    Button("Save PDF…") { export(current, printing: false) }
                    Button("Print…") { export(current, printing: true) }
                }.disabled(current.map { !JoinCodeExporter.canExport(model: model, includeWiFi: $0 != .watch, includeFeed: $0 != .wifi) } ?? true)
                Spacer()
                if !inWindow {
                    ChromeIconButton("Open in separate window", symbol: "macwindow.on.rectangle") { model.sheet = nil; model.showJoinCodeWindow() }
                        .foregroundStyle(.secondary)
                    Button("Done") { model.sheet = nil }.keyboardShortcut(.defaultAction)
                }
            }
        }.padding(16)
    }

    private func export(_ current: JoinCodeChoice?, printing: Bool) {
        guard let current else { return }
        do {
            let snapshot = try JoinCodeExporter.snapshot(model: model, includeWiFi: current != .watch, includeFeed: current != .wifi)
            problem = nil
            if printing { try JoinCodeExporter.print(snapshot, model: model) }
            else { try JoinCodeExporter.save(snapshot, model: model) }
        } catch { problem = error.localizedDescription }
    }
}

enum JoinCodeChoice: String, CaseIterable, Identifiable {
    case watch, wifi, both
    var id: String { rawValue }
    var title: String {
        switch self {
        case .watch: return "Watch"
        case .wifi: return "Wi-Fi"
        case .both: return "Both"
        }
    }
    var help: String {
        switch self {
        case .watch: return "The viewing code only"
        case .wifi: return "The Wi-Fi code only"
        case .both: return "Wi-Fi, then the viewing code"
        }
    }
}

/// Which codes can be shown now, and why not otherwise.
struct JoinCodeAvailability {
    let watch: Bool
    let wifi: Bool
    let networkLimited: Bool
    let watchReason: String?
    let wifiReason: String?

    init(sharing: Bool, canInvite: Bool, invitation: Bool, ssid: String, passwordAvailable: Bool, codeStatus: String) {
        networkLimited = !canInvite || (sharing && !invitation)
        watch = canInvite && sharing && invitation
        watchReason = watch ? nil : !canInvite ? "Viewing is limited to this Mac" : !sharing ? "Sharing is off" : codeStatus
        wifi = !ssid.isEmpty && passwordAvailable
        wifiReason = wifi ? nil : ssid.isEmpty ? "Add Wi-Fi in People to show its code" : "Password unavailable"
    }

    @MainActor init(model: SessionModel) {
        self.init(sharing: model.state.sharing, canInvite: model.canInviteOtherDevices, invitation: model.viewingInvitation != nil,
                  ssid: model.wifiSSID, passwordAvailable: model.viewingWiFiPasswordAvailable, codeStatus: model.viewingCodeStatus)
    }

    func reason(_ choice: JoinCodeChoice) -> String? {
        switch choice {
        case .watch: return watchReason
        case .wifi: return wifiReason
        case .both: return watch && wifi ? nil : watchReason ?? wifiReason
        }
    }
    /// The default is a code that works; a chosen code that stops working falls back to one that does.
    func effective(_ chosen: JoinCodeChoice?) -> JoinCodeChoice? {
        if let chosen, reason(chosen) == nil { return chosen }
        if watch && wifi { return .both }
        if watch { return .watch }
        if wifi { return .wifi }
        return nil
    }
}

struct JoinCodesView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        JoinCodesContent(model: model, floating: .constant(false))
            .frame(width: width, height: height)
            .onExitCommand { model.sheet = nil }
    }
    private var width: CGFloat {
        let available = model.monitorWindow?.screen?.visibleFrame.width ?? NSScreen.main?.visibleFrame.width ?? 1024
        return min(model.wifiSSID.isEmpty ? 520 : 768, floor((available - 64) / 4) * 4)
    }
    private var height: CGFloat {
        let available = model.monitorWindow?.screen?.visibleFrame.height ?? NSScreen.main?.visibleFrame.height ?? 800
        return min(600, floor((available - 120) / 4) * 4)
    }
}

struct ViewingNetworkRequiredView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Viewing is limited to this Mac", systemImage: "lock").font(.headline)
            Text("Choose a network to invite phones and other computers. Your local monitor continues.").font(.callout).foregroundStyle(.secondary)
            Button("Choose Viewing Network…") { model.showViewingNetwork() }
        }
    }
}
