import XCTest
@testable import SetbeamApp
import SetbeamCore

/// Focused checks for the December 2026 redesign seams that the existing suites cannot reach.
final class RedesignBehaviorTests: XCTestCase {
    // 01, 03: address checks next to the field and credential handling on screen.
    func testStreamAddressChecksCatchTyposBeforeConnecting() {
        XCTAssertEqual(StreamAddressCheck.typingProblem("rtps://192.0.2.10/stream"), "Starts with rtsp://")
        XCTAssertNil(StreamAddressCheck.typingProblem("rtsp://192.0.2.10"))
        XCTAssertNil(StreamAddressCheck.typingProblem("RTSPS://192.0.2.10/live"))
        XCTAssertNil(StreamAddressCheck.typingProblem("192.0.2"), "Typing without a scheme is not flagged until Return")
        XCTAssertEqual(StreamAddressCheck.problem("192.0.2.10/stream"), "Starts with rtsp://")
        XCTAssertNotNil(StreamAddressCheck.problem("rtsp://"))
        XCTAssertNil(StreamAddressCheck.problem("rtsp://192.0.2.10:8554/stream"))
    }

    func testEditedAddressKeepsCredentialsOffScreenAndCarriesThemForTheSameHost() {
        let original = "rtsp://operator:se%40cret@192.0.2.10:8554/stream?channel=1"
        let shown = StreamAddressCheck.withoutCredentials(original)
        XCTAssertEqual(shown, "rtsp://192.0.2.10:8554/stream?channel=1")
        XCTAssertFalse(shown.contains("secret") || shown.contains("operator"))
        XCTAssertEqual(StreamAddressCheck.carryingCredentials("rtsp://192.0.2.10:8554/live", from: original),
                       "rtsp://operator:se%40cret@192.0.2.10:8554/live")
        XCTAssertEqual(StreamAddressCheck.carryingCredentials("rtsp://192.0.2.11:8554/live", from: original),
                       "rtsp://192.0.2.11:8554/live", "Credentials never move to a different host")
        XCTAssertEqual(StreamAddressCheck.carryingCredentials("rtsp://new:pw@192.0.2.10:8554/live", from: original),
                       "rtsp://new:pw@192.0.2.10:8554/live", "Typed credentials win")
        XCTAssertEqual(StreamAddressCheck.withoutCredentials("rtsp://192.0.2.10/live"), "rtsp://192.0.2.10/live")
    }

    @MainActor func testConnectingATypedAddressDoesNotNeedASheet() {
        let suite = "app.setbeam.tests.redesign-address.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.openNetworkSource()
        XCTAssertNil(model.sheet)
        XCTAssertEqual(model.streamAddressRequest, 1)
        XCTAssertNil(model.editableNetworkAddress, "No address to edit without a network source")
    }

    // 04: one state machine for Screen Recording.
    func testScreenRecordingStatesFollowWhatMacOSReports() {
        XCTAssertEqual(ScreenRecordingState.resolve(preflight: true, requested: false, probeSucceeded: false), .on)
        XCTAssertEqual(ScreenRecordingState.resolve(preflight: false, requested: false, probeSucceeded: false), .notAsked)
        XCTAssertEqual(ScreenRecordingState.resolve(preflight: false, requested: true, probeSucceeded: false), .off)
        XCTAssertEqual(ScreenRecordingState.resolve(preflight: false, requested: true, probeSucceeded: true), .reopen)
        XCTAssertEqual(ScreenRecordingState.resolve(preflight: false, requested: false, probeSucceeded: true), .notAsked,
                       "Without a request there is no evidence to claim a pending reopen")
        XCTAssertEqual(ScreenRecordingState.notAsked.actionTitle, "Allow…")
        XCTAssertEqual(ScreenRecordingState.off.actionTitle, "Open System Settings")
        XCTAssertNil(ScreenRecordingState.reopen.actionTitle)
        XCTAssertNil(ScreenRecordingState.on.actionTitle)
    }

    @MainActor func testDeniedScreenRecordingUsesTheSharedWording() {
        let suite = "app.setbeam.tests.redesign-screen.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        let candidate = SourceSetup(kind: .macScreen, name: "This Mac's screen", videoID: UUID().uuidString)
        model.recordDeniedSource(DeniedSourceRequest(candidate: candidate, address: nil, remember: true, permission: .screenRecording))
        XCTAssertEqual(model.recoveryTitle, "Screen Recording is off")
        XCTAssertTrue(model.deniedSourceRequest?.instructions.hasPrefix("Screen Recording is off. Lets Setbeam capture") == true)
    }

    // 07: Join Codes opens on a code that works and explains the rest.
    func testJoinCodesDefaultToACodeThatWorks() {
        let watchOnly = JoinCodeAvailability(sharing: true, canInvite: true, invitation: true, ssid: "", passwordAvailable: false, codeStatus: "")
        XCTAssertEqual(watchOnly.effective(nil), .watch)
        XCTAssertEqual(watchOnly.effective(.both), .watch, "An unavailable choice falls back to one that works")
        XCTAssertEqual(watchOnly.reason(.wifi), "Add Wi-Fi in People to show its code")

        let both = JoinCodeAvailability(sharing: true, canInvite: true, invitation: true, ssid: "Set-Guest", passwordAvailable: true, codeStatus: "")
        XCTAssertEqual(both.effective(nil), .both)
        XCTAssertEqual(both.effective(.wifi), .wifi)

        let locked = JoinCodeAvailability(sharing: true, canInvite: true, invitation: true, ssid: "Set-Guest", passwordAvailable: false, codeStatus: "")
        XCTAssertEqual(locked.reason(.wifi), "Password unavailable")
        XCTAssertEqual(locked.effective(nil), .watch)

        let thisMac = JoinCodeAvailability(sharing: true, canInvite: false, invitation: false, ssid: "", passwordAvailable: false, codeStatus: "")
        XCTAssertNil(thisMac.effective(nil), "No code can be shown, so the network recovery takes the middle")
        XCTAssertTrue(thisMac.networkLimited)
        XCTAssertEqual(thisMac.reason(.watch), "Viewing is limited to this Mac")

        let waiting = JoinCodeAvailability(sharing: true, canInvite: true, invitation: false, ssid: "",
                                           passwordAvailable: false, codeStatus: "Waiting for the viewing network…")
        XCTAssertNil(waiting.effective(nil))
        XCTAssertTrue(waiting.networkLimited)
        XCTAssertEqual(waiting.reason(.watch), "Waiting for the viewing network…")

        let wifiWhileOff = JoinCodeAvailability(sharing: false, canInvite: true, invitation: false, ssid: "Set-Guest", passwordAvailable: true, codeStatus: "")
        XCTAssertEqual(wifiWhileOff.effective(nil), .wifi)
        XCTAssertFalse(wifiWhileOff.networkLimited)
    }

    // 10: the session title applies in place and never becomes empty.
    @MainActor func testSessionTitleAppliesTrimmedAndFallsBack() {
        let suite = "app.setbeam.tests.redesign-title.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.setSessionTitle("  Stage A  ")
        XCTAssertEqual(model.title, "Stage A")
        model.setSessionTitle("   ")
        XCTAssertEqual(model.title, "My feed")
    }

    // 12: a menu bar save with no picture reports in the menu bar, not the main window.
    @MainActor func testMenuBarSaveWithoutPictureReportsInPlace() {
        let suite = "app.setbeam.tests.redesign-frame.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.saveFrame(fromMenuBar: true)
        XCTAssertEqual(model.menuBarFrameResult, .noPicture)
        XCTAssertNil(model.error, "The main window shows nothing for a save started in the menu bar")
    }

    // 07: the Wi-Fi editor opens from a locked code even before People appears.
    @MainActor func testLockedWiFiCodeOpensTheEditorInPeople() {
        let suite = "app.setbeam.tests.redesign-wifi.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.present(.join)
        model.editViewingWiFi()
        XCTAssertNil(model.sheet, "The Join Codes sheet gives way to People")
        XCTAssertEqual(model.sharingSection, .viewers)
        XCTAssertTrue(model.invitationToolsExpanded)
        XCTAssertTrue(model.viewingWiFiEditorPending)
        XCTAssertEqual(model.viewingWiFiEditorRequest, 1)
    }

    // 15: About shows the real version, and the developer label only without a release feed.
    func testAboutReportsVersionAndDeveloperBuild() {
        let developer = AboutInfo(version: "0.3.4", build: "46", feedURL: nil)
        XCTAssertEqual(developer.versionLine, "Version 0.3.4 (46)")
        XCTAssertTrue(developer.developerBuild)
        let release = AboutInfo(version: "0.3.4", build: "46", feedURL: "https://austinpresley.github.io/setbeam/appcast.xml")
        XCTAssertFalse(release.developerBuild)
        XCTAssertEqual(AboutInfo(version: nil, build: nil, feedURL: nil).versionLine, "Version unavailable")
    }

    // 02: each route keeps its own evidence mark.
    func testSEERouteNeverBorrowsTheDirectRouteEvidence() {
        XCTAssertTrue(TransmitterRoute.direct.physicallyTested)
        XCTAssertFalse(TransmitterRoute.see.physicallyTested)
        XCTAssertEqual(TransmitterRoute.see.evidenceLabel, "Untested")
    }

    @MainActor func testSEEGuideOpensInTheChooserInsteadOfASheet() {
        let suite = "app.setbeam.tests.redesign-see.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.openSEEGuide()
        XCTAssertEqual(model.sheet, .connection)
        XCTAssertEqual(model.sourceCategory, .wireless)
        XCTAssertEqual(model.wirelessGuideRequest, .see)
    }
}
