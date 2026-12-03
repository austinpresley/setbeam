import Foundation

/// People holds the invitation codes, requests and viewers; Chat is the session conversation.
/// Audience options live in the LIVE menu and network setup lives in Settings.
enum SharingSection: String, CaseIterable, Identifiable {
    case viewers = "People", chat = "Chat"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .viewers: return "person.2"
        case .chat: return "bubble.left"
        }
    }
}

enum SettingsSection: String { case permissions, network, keyboard, diagnostics, updates }

enum SharingDestination: Equatable {
    case hidden, inline, window
    static func resolve(section: SharingSection?, preferWindow: Bool, hasSheet: Bool, screenWidth: CGFloat) -> Self {
        guard section != nil else { return .hidden }
        return preferWindow || hasSheet || !SharingPanelLayout.fits(on: screenWidth) ? .window : .inline
    }
}

enum ViewerRequestPresentation {
    static func isVisible(appActive: Bool, section: SharingSection?, detached: Bool,
                          keyIsMonitor: Bool, keyIsSharing: Bool, hasSheet: Bool) -> Bool {
        appActive && section == .viewers && (detached ? keyIsSharing : keyIsMonitor && !hasSheet)
    }
}

/// Opening the optional panel preserves the monitor width whenever the screen has room.
/// Smaller screens use a separate Sharing window instead of covering the picture with a sheet.
enum SharingPanelLayout {
    static let width: CGFloat = 320
    static let extraWidth = width + 1
    static let minimumMonitorWindow: CGFloat = 640
    static func fits(on screenWidth: CGFloat) -> Bool {
        screenWidth >= minimumMonitorWindow + extraWidth
    }
}
