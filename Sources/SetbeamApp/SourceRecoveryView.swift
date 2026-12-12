import SwiftUI
import SetbeamCore

/// Recovery belongs to the missing picture, so its explanation and next action stay together.
struct SourceRecoveryView: View {
    @ObservedObject var model: SessionModel
    @State private var showingDetails = false
    @AccessibilityFocusState private var recoveryHeadingFocused: Bool

    private var kind: InputKind { model.setup?.kind ?? .sample }
    private var needsWiFi: Bool { kind == .accsoon || kind == .network }
    private var retryIsPrimary: Bool {
        !model.permissionDenied && (model.error != nil || model.wirelessDiscoveryProblem != nil || !needsWiFi && kind != .incoming)
    }
    /// A plain RTSP address the operator typed, which is the part they can fix on the stage.
    private var editableAddress: Bool { kind == .network && model.setup?.networkProfile == nil && !model.permissionDenied }
    private var title: String {
        if model.permissionDenied { return model.recoveryTitle }
        if model.busy { return model.connectionStageTitle ?? model.recoveryTitle }
        if windowClosed { return "The window closed" }
        if editableAddress && !model.connectingToPicture { return "No picture from this address" }
        if model.error != nil { return "Unable to open \(model.sourceLabel)" }
        if kind == .accsoon && !model.state.sourceAvailable { return "Waiting for \(model.sourceLabel)" }
        return model.recoveryTitle
    }
    private var detail: String? {
        if !model.permissionDenied, let error = model.error { return error }
        if model.permissionDenied && model.deniedSourceRequest?.permission == .screenRecording { return nil }
        if editableAddress { return nil }
        return model.recoveryDetail
    }
    private var retryDetail: String {
        if kind == .incoming { return "Waiting for incoming video" }
        if kind == .macWindow && model.windowPresence == .closed { return "Choose the window again to continue" }
        if editableAddress { return "Retrying automatically" }
        return kind == .accsoon ? "Looking for this transmitter automatically" : "Retrying this same source automatically"
    }

    var body: some View {
        if !model.permissionDenied && (kind == .accsoon || model.setup?.networkProfile == .pyroH) {
            TransmitterRecoveryView(model: model)
        } else {
            genericRecovery
        }
    }

    private var genericRecovery: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: model.permissionDenied ? "lock.display" : kind == .accsoon ? "antenna.radiowaves.left.and.right" : "cable.connector")
                        .font(.system(size: 36, weight: .regular)).foregroundStyle(.secondary).accessibilityHidden(true)
                    VStack(spacing: 8) {
                        Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($recoveryHeadingFocused)
                        if let detail {
                            Text(detail).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if editableAddress, let setup = model.setup {
                        RecoveryAddressField(model: model, safeAddress: setup.networkAddress)
                    }
                    actions
                    if model.busy {
                        ProgressView().controlSize(.small).accessibilityLabel("Opening selected source")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if editableAddress {
                        HStack(spacing: 10) {
                            if model.state.monitoring {
                                Label(retryDetail, systemImage: "arrow.clockwise").font(.caption).foregroundStyle(.secondary)
                            }
                            quietActions
                        }
                    } else if model.state.monitoring && !model.permissionDenied && !windowClosed {
                        Label(retryDetail, systemImage: needsWiFi ? "wifi" : "arrow.clockwise")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Divider()
                    Text(model.audiencePresentation.sourceRecoveryDetail).font(.caption).foregroundStyle(.secondary)
                    DisclosureGroup("Connection details", isExpanded: $showingDetails) {
                        VStack(alignment: .leading, spacing: 8) {
                            if let stage = model.connectionStageTitle { Text(stage) }
                            if model.lastFrameAt != nil { Text(model.frameAgeLabel) }
                            if !model.busy && !retryIsPrimary && !model.permissionDenied && !windowClosed { Button("Retry Now") { model.retry() } }
                            if needsWiFi && (model.error != nil || model.wirelessDiscoveryProblem != nil) {
                                Button("Open Wi-Fi Settings") { model.openWiFiSettings() }
                            }
                            if kind == .network && !editableAddress { Button("Edit Stream Address…") { model.openNetworkSource() } }
                            if needsWiFi && model.error == nil && model.wirelessDiscoveryProblem == nil && editableAddress {
                                Button("Open Wi-Fi Settings") { model.openWiFiSettings() }
                            }
                            if let previous = model.previousSourceName {
                                Button("Return to \(previous)") { model.returnToPreviousSource() }
                            }
                            if let saved = model.provenSetup, saved.id != model.setup?.id {
                                Button("Use Last Working Setup") { model.restore(saved) }
                            }
                        }.padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
                    }.font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center).frame(maxWidth: 440)
                .padding(20).frame(maxWidth: .infinity, minHeight: max(0, geometry.size.height))
            }
        }
        .task { if model.permissionDenied { recoveryHeadingFocused = true } }
        .background(MonitorStyle.stage)
        .accessibilityElement(children: .contain).accessibilityLabel("Source recovery")
    }

    @ViewBuilder private var actions: some View {
        if model.permissionDenied {
            SourcePermissionActions(model: model, offersSourceChooser: true)
        } else if editableAddress {
            EmptyView()
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { primaryAction; if !windowClosed { chooseSource } }
                VStack(spacing: 8) { primaryAction; if !windowClosed { chooseSource } }
            }.disabled(model.busy)
        }
    }
    private var windowClosed: Bool { kind == .macWindow && model.windowPresence == .closed }

    /// Retry and another source stay one quiet click away beside the single retry status.
    private var quietActions: some View {
        HStack(spacing: 4) {
            ChromeIconButton("Retry Now", symbol: "arrow.clockwise", size: 28) { model.retry() }
            ChromeIconButton("Choose Another Source", symbol: "arrow.left.arrow.right", size: 28) { model.openSources() }
        }.foregroundStyle(.secondary).disabled(model.busy)
    }

    @ViewBuilder private var primaryAction: some View {
        if windowClosed {
            Button("Choose a Window…") { model.openSources(category: .windows) }.buttonStyle(.borderedProminent)
        } else if retryIsPrimary {
            Button("Retry Now") { model.retry() }.buttonStyle(.borderedProminent)
        } else if needsWiFi {
            Button("Open Wi-Fi Settings") { model.openWiFiSettings() }.buttonStyle(.borderedProminent)
        } else if kind == .incoming {
            Button("Show Accsoon SEE Steps…") { model.openSEEGuide() }.buttonStyle(.borderedProminent)
        } else {
            Button("Retry Now") { model.retry() }.buttonStyle(.borderedProminent)
        }
    }
    private var chooseSource: some View {
        Button("Choose Another Source…") { model.openSources() }.buttonStyle(.bordered)
    }
}

/// The address on the stage. A click makes it editable; Return connects and Esc puts it back.
/// At rest it shows the address without credentials; credentials are kept when only the rest changes.
private struct RecoveryAddressField: View {
    @ObservedObject var model: SessionModel
    let safeAddress: String
    @State private var editing = false
    @State private var draft = ""
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 6) {
            if editing {
                HStack(spacing: 8) {
                    TextField("rtsp://source:port/path", text: $draft)
                        .textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced))
                        .focused($focused).onSubmit(connect)
                        .accessibilityLabel("Stream address")
                        .accessibilityHint("Return connects. Escape puts the address back.")
                    Text("↩ esc").font(.caption2.monospaced()).foregroundStyle(.tertiary).accessibilityHidden(true)
                }.frame(maxWidth: 420)
                if let message = problem ?? StreamAddressCheck.typingProblem(draft) {
                    Label(message, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                } else if model.state.sharing {
                    Label("Viewers stay on Hold until you resume", systemImage: "pause.circle.fill")
                        .font(.caption).foregroundStyle(SetbeamChrome.amberText)
                }
            } else {
                Button(action: begin) {
                    HStack(spacing: 8) {
                        Text(safeAddress).font(.system(.body, design: .monospaced)).lineLimit(1).truncationMode(.middle)
                        Image(systemName: "pencil").font(.caption).foregroundStyle(.secondary)
                    }.padding(.horizontal, 12).padding(.vertical, 7)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.16), lineWidth: 1) }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(model.busy)
                    .help("Edit the stream address").accessibilityLabel("Stream address, \(safeAddress)")
                    .accessibilityHint("Edit the address. Return connects.")
            }
        }.onChange(of: draft) { _, _ in problem = nil }
            .onEscapeWhileEditing(editing, perform: cancel)
    }

    private var original: String { model.editableNetworkAddress ?? safeAddress }

    private func begin() {
        draft = StreamAddressCheck.withoutCredentials(original)
        editing = true; problem = nil
        DispatchQueue.main.async { focused = true }
    }
    private func cancel() { editing = false; problem = nil }
    private func connect() {
        let typed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if let message = StreamAddressCheck.problem(typed) { problem = message; return }
        let address = StreamAddressCheck.carryingCredentials(typed, from: original)
        editing = false
        model.connectStreamAddress(address, keepingSetup: address == original)
    }
}

struct SourcePermissionActions: View {
    @ObservedObject var model: SessionModel
    var offersSourceChooser = false

    var body: some View {
        if model.deniedSourceRequest?.permission == .screenRecording {
            // The same Screen Recording row as the chooser and Settings, with this attempt's retry.
            VStack(spacing: 10) {
                ScreenRecordingStatusRow(access: model.screenAccess, retry: { model.retry() })
                    .padding(12).frame(maxWidth: 440)
                    .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                if offersSourceChooser {
                    Button("Choose Another Source…") { model.openSources() }.buttonStyle(.link)
                }
            }.disabled(model.busy)
        } else {
            otherPermission
        }
    }

    private var otherPermission: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { actions }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 8) { actions }
        }.disabled(model.busy)
    }

    @ViewBuilder private var actions: some View {
        if let request = model.deniedSourceRequest {
            Button("Open System Settings") { model.openPrivacySettings() }
                .accessibilityHint("Open Privacy & Security › \(request.permission.title) in System Settings")
            Button("Retry Now") { model.retry() }
                .accessibilityHint("Retry \(request.candidate.name)")
            if offersSourceChooser {
                Button("Choose Another Source…") { model.openSources() }
            }
        }
    }
}
