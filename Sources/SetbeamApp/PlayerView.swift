import SwiftUI
import AppKit
import SetbeamCore

struct PlayerView: View {
    @ObservedObject var player: NativePreview
    var placeholder = "Connecting to source"
    var physicalStep = false
    var connectionStage: ConnectionStage?
    var inputKind: InputKind = .sample
    var stageTitle: String?
    var lastPicture: String?
    var compactProgress = false
    /// Viewer pointers over the picture itself, never over connection or recovery states.
    var pointers: PointerPresenceModel?
    var body: some View {
        ZStack {
            MonitorStyle.stage
            if let size = player.pictureSize {
                PictureView(player: player)
                    .accessibilityLabel(connectionStage == nil ? "Live feed preview" : "Last received picture")
                if let pointers, connectionStage == nil { PointerOverlay(presence: pointers, pictureSize: size) }
            }
            if let connectionStage {
                if player.pictureSize != nil { Color.black.opacity(0.72) }
                VStack(spacing: 0) {
                    ConnectionProgressView(stage: connectionStage, kind: inputKind, title: stageTitle, compact: compactProgress)
                    if let lastPicture {
                        Text(lastPicture).font(.caption).foregroundStyle(.white.opacity(0.55))
                    }
                }
            } else if player.pictureSize == nil {
                if physicalStep {
                    VStack(spacing: 12) { Image(systemName: "cable.connector").font(.largeTitle); Text(placeholder).font(.callout) }.foregroundStyle(.secondary).padding(20)
                } else { ProgressView(placeholder).controlSize(.small).foregroundStyle(.secondary) }
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
    }
}
