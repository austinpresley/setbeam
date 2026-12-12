import SwiftUI
import AppKit
import SetbeamCore

struct HardwareArtwork: View {
    let symbol: String
    var size: CGFloat = 44
    var showsBackground = true
    var body: some View {
        Group {
            if symbol == "accsoon.master" {
                ZStack {
                    RoundedRectangle(cornerRadius: 4).stroke(lineWidth: 1.6).frame(width: size * 0.42, height: size * 0.48).offset(y: size * 0.07)
                    HStack(spacing: size * 0.07) { ForEach(0..<4) { _ in Capsule().frame(width: size * 0.035, height: size * 0.22) } }.offset(y: -size * 0.25)
                    RoundedRectangle(cornerRadius: 1).fill(.secondary.opacity(0.5)).frame(width: size * 0.24, height: size * 0.11).offset(y: size * 0.05)
                }
            } else if symbol == "hollyland.pyro" {
                // A drawn compact transmitter body with its status screen and HDMI input; not a product photo.
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.08).stroke(lineWidth: 1.6).frame(width: size * 0.6, height: size * 0.4)
                    RoundedRectangle(cornerRadius: 1).fill(.secondary.opacity(0.5)).frame(width: size * 0.22, height: size * 0.14).offset(x: -size * 0.1)
                    Circle().stroke(lineWidth: 1.4).frame(width: size * 0.1, height: size * 0.1).offset(x: size * 0.14)
                    RoundedRectangle(cornerRadius: 1).frame(width: size * 0.16, height: size * 0.05).offset(y: size * 0.22)
                }
            } else { Image(systemName: symbol).font(.system(size: size * 0.56, weight: .regular)) }
        }
            .foregroundStyle(.secondary).frame(width: size, height: size)
            .background(.quaternary.opacity(showsBackground ? 0.45 : 0), in: RoundedRectangle(cornerRadius: size * 0.23))
            .accessibilityHidden(true)
    }
}

/// The version and build you'd read out on a support call, with the developer label only on developer
/// builds and the credits one button away.
struct AboutView: View {
    @ObservedObject var model: SessionModel
    @State private var copied = false
    @State private var showingCredits = false

    var body: some View {
        let info = AboutInfo(bundle: .main)
        VStack(spacing: 14) {
            Image(nsImage: AppAssets.icon ?? NSApplication.shared.applicationIconImage).resizable().frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Setbeam").font(.title2.weight(.semibold))
            HStack(spacing: 6) {
                Text(info.versionLine).font(.callout.monospacedDigit()).foregroundStyle(.secondary).textSelection(.enabled)
                Button {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString("Setbeam \(info.versionLine)", forType: .string)
                    copied = true
                    Task { try? await Task.sleep(nanoseconds: 2_000_000_000); copied = false }
                } label: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.borderless).help(copied ? "Copied" : "Copy version and build")
                    .accessibilityLabel(copied ? "Version copied" : "Copy version and build")
            }
            if info.developerBuild {
                Text("Developer build").font(.caption.weight(.semibold)).foregroundStyle(SetbeamChrome.amberText)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(SetbeamChrome.amber.opacity(0.16), in: Capsule())
                    .help("Built locally. It does not check for updates.")
            }
            Button("Acknowledgments") { showingCredits.toggle() }
                .popover(isPresented: $showingCredits, arrowEdge: .bottom) { credits }
            Text("Based on Holly Share by Faini Made").font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("Done") { model.sheet = nil }.keyboardShortcut(.defaultAction) }
        }.padding(24).frame(width: 340)
            .onExitCommand { model.sheet = nil }
    }

    private var credits: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Licenses").font(.headline)
            Text("MIT notice, MediaMTX, FFmpeg, Opus").font(.callout)
            Text("Based on Holly Share, copyright 2026 Faini Made. The bundled notices include each license, version, build information and source.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button("Open Bundled Notices") { NSWorkspace.shared.open(AppAssets.root.appendingPathComponent("Licenses")) }
        }.padding(16).frame(width: 280)
    }
}

/// What About reports, read from the app bundle.
struct AboutInfo: Equatable {
    let version: String?
    let build: String?
    /// Only release builds carry the update feed, the same rule Updates uses.
    let developerBuild: Bool

    init(version: String?, build: String?, feedURL: String?) {
        self.version = version; self.build = build
        developerBuild = UpdateAvailability.resolve(feedURL: feedURL, arguments: [], environment: [:]) == .noFeed
    }
    init(bundle: Bundle) {
        self.init(version: bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                  build: bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                  feedURL: bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String)
    }
    var versionLine: String {
        guard let version else { return "Version unavailable" }
        return build.map { "Version \(version) (\($0))" } ?? "Version \(version)"
    }
}

/// The name the viewing link uses now, with the IP address link as an explicit fallback.
struct InvitationAddressView: View {
    @ObservedObject var model: SessionModel

    var body: some View {
        let status = model.localAddressStatus
        let shortStatus = model.shortAddressStatus
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: status.attention ? "exclamationmark.triangle" : "link").foregroundStyle(status.attention ? .orange : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.localViewerURL?.host ?? "IP address \(model.viewerAddress)").font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    if let detail {
                        Text(detail.unbrokenHyphens).font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.accessibilityElement(children: .combine)
                if let requirement = model.shortAddressRequirement {
                    ShortAddressSetupAction(model: model, requirement: requirement)
                } else if shortStatus.attention {
                    Label(shortStatus.text.unbrokenHyphens, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(SetbeamChrome.amberText).fixedSize(horizontal: false, vertical: true)
                }
                if model.viewingInvitation != nil {
                    Button(model.copiedIPLink ? "IP address link copied" : "Copy IP address link") { model.copyIPLink() }
                        .buttonStyle(.link).font(.caption).help("Copy the viewing link for devices that cannot open .local names")
                }
            }
        }
    }

    private var detail: String? {
        let status = model.localAddressStatus
        if status.attention { return status.text }
        if model.shortAddressRequirement != nil || model.shortAddressStatus.attention { return nil }
        if model.localViewerURL == nil { return status.text }
        if !model.shortAddressEnabled { return "Share the full viewing link or QR code." }
        if model.shortAddressHost != nil && !model.applyingViewerApproval { return "Type this address to ask to join." }
        return model.shortAddressStatus.text
    }
}

struct ShortAddressSetupAction: View {
    @ObservedObject var model: SessionModel
    let requirement: SessionModel.ShortAddressRequirement

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(model.shortAddressStatus.text).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(requirement == .viewerApproval ? "Turn On Ask First" : "Turn On Local Address") {
                switch requirement {
                case .viewerApproval: model.setViewerApproval(true)
                case .localAddress: model.setLocalAddress(enabled: true, label: model.localAddressLabel)
                }
            }.controlSize(.small).disabled(!model.canChangeViewerApproval)
        }
    }
}

extension String {
    /// Keeps names such as `stage-a-2.local` on one line inside wrapped sentences.
    var unbrokenHyphens: String { replacingOccurrences(of: "-", with: "\u{2011}") }
}
