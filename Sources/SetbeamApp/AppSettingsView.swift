import SwiftUI

struct AppSettingsView: View {
    @ObservedObject var model: SessionModel
    @ObservedObject var updater: AppUpdater
    var body: some View {
        TabView(selection: Binding(get: { model.settingsSection }, set: { model.selectSettings($0) })) {
            PermissionsView(model: model, inSettings: true)
                .tabItem { Label("Permissions", systemImage: "hand.raised") }.tag(SettingsSection.permissions)
            NetworkSettingsView(model: model)
                .tabItem { Label("Network", systemImage: "network") }.tag(SettingsSection.network)
            KeyboardSettingsView(model: model)
                .tabItem { Label("Keyboard", systemImage: "keyboard") }.tag(SettingsSection.keyboard)
            DiagnosticsView(model: model, inSettings: true)
                .tabItem { Label("Diagnostics", systemImage: "stethoscope") }.tag(SettingsSection.diagnostics)
            UpdatesView(updater: updater)
                .tabItem { Label("Updates", systemImage: "arrow.down.circle") }.tag(SettingsSection.updates)
        }.frame(width: 640)
    }
}

/// Settings ▸ Keyboard: the keys that hold and resume viewers from any app while sharing.
struct KeyboardSettingsView: View {
    @ObservedObject var model: SessionModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "pause.circle").foregroundStyle(SetbeamChrome.amberText).accessibilityHidden(true)
                Text("Hold from any app").font(.title3.weight(.semibold))
                InfoMark("While sharing, these keys hold or resume viewers without switching to Setbeam. A brief symbol confirms the result once viewers are held or live again. It never appears in the shared picture.")
            }
            VStack(spacing: 0) {
                ForEach(HoldShortcut.allCases) { shortcut in
                    if shortcut != HoldShortcut.allCases.first { Divider() }
                    Button { model.setHoldShortcut(shortcut) } label: {
                        HStack(spacing: 6) {
                            if shortcut == .off {
                                Text("Off").foregroundStyle(.secondary)
                            } else {
                                ForEach(shortcut.keycaps, id: \.self) { key in
                                    Text(key).font(.system(size: 13, weight: .semibold))
                                        .padding(.horizontal, 7).frame(minWidth: 26, minHeight: 24)
                                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                                }
                            }
                            Spacer()
                            Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(SetbeamChrome.greenText)
                                .opacity(model.holdShortcut == shortcut ? 1 : 0)
                        }.frame(height: 44).padding(.horizontal, 12).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(shortcut.spokenTitle)
                        .accessibilityAddTraits(model.holdShortcut == shortcut ? .isSelected : [])
                }
            }.background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)) }
            if model.holdShortcutUnavailable && model.holdShortcut != .off {
                Label("Another app uses these keys. Choose others.", systemImage: "exclamationmark.triangle")
                    .font(.caption).foregroundStyle(.orange)
            }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The two things people come here to do, one row each, with the privacy line beside the log it describes.
/// Hardware test scope lives on the wireless cards, where it affects the choice of source.
struct DiagnosticsView: View {
    @ObservedObject var model: SessionModel
    var inSettings = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                row(symbol: "doc.on.clipboard", title: "Copy Diagnostics", detail: "Connection and sharing status") {
                    Button { model.diagnostics() } label: {
                        Label(model.diagnosticCopied ? "Copied" : "Copy", systemImage: model.diagnosticCopied ? "checkmark" : "doc.on.doc")
                    }.accessibilityLabel(model.diagnosticCopied ? "Diagnostics copied" : "Copy diagnostics")
                }
                Divider().padding(.leading, 52)
                row(symbol: "doc.text.magnifyingglass", title: "Session Log", detail: "No addresses, passwords, keys or links") {
                    Button("Show in Finder") { model.revealSessionLog() }.accessibilityLabel("Show session log in Finder")
                }
            }.background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)) }
            if !inSettings {
                HStack { Spacer(); Button("Done") { model.sheet = nil }.keyboardShortcut(.defaultAction) }
            }
        }.padding(24).frame(width: inSettings ? nil : 480, alignment: .leading)
    }

    private func row<Action: View>(symbol: String, title: String, detail: String, @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                .frame(width: 28, height: 28).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            action()
        }.padding(.horizontal, 12).frame(minHeight: 52)
    }
}


struct UpdatesView: View {
    @ObservedObject var updater: AppUpdater
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Updates").font(.title2.weight(.semibold))
            Text("Setbeam \(updater.currentVersion)").textSelection(.enabled)
            Text(updater.availability.explanation).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if updater.availability == .enabled {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { updater.automaticallyChecks }, set: { updater.setAutomaticChecks($0) }
                    ))
                    Toggle("Install updates automatically", isOn: Binding(
                        get: { updater.automaticallyInstalls }, set: { updater.setAutomaticInstallation($0) }
                    ))
                    .disabled(!updater.automaticallyChecks)
                    Text("Updates download in the background and install when you quit Setbeam.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    Button(updater.waitingVersion.map { "Show Update \($0)" } ?? "Check Now") { updater.checkForUpdates() }
                        .disabled(!updater.canCheck && updater.waitingVersion == nil)
                    if let date = updater.lastChecked {
                        Text("Last checked \(date.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text("If you install an update while sharing, Setbeam asks before ending the share.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
    }
}
