import XCTest
import SetbeamCore
@testable import SetbeamApp

final class SharingNavigationTests: XCTestCase {
    @MainActor func testViewingNetworkDeepLinkOpensNetworkSettingsWithoutChangingTheNetwork() {
        let suite = "app.setbeam.tests.network-settings.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        let network = model.networkChoice
        let request = model.settingsRequest
        model.showViewingNetwork()
        XCTAssertEqual(model.settingsSection, .network)
        XCTAssertGreaterThan(model.settingsRequest, request)
        XCTAssertNil(model.sharingSection, "Network settings never open or close the Sharing panel")
        XCTAssertEqual(model.networkChoice, network)
        XCTAssertNotNil(model.sharingDraft)
    }

    @MainActor func testAudienceControlsOpenWithoutChangingSharingOrHold() throws {
        var state = SessionState()
        state.beginMonitoring(); state.updateSource(available: true)
        try state.startSharing(); try state.setHold(true)
        let suite = "app.setbeam.tests.audience-controls.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(initialState: state, preferences: preferences)
        model.showAudienceControls()
        XCTAssertTrue(model.audienceControlsShown)
        XCTAssertNotNil(model.sharingDraft)
        XCTAssertTrue(model.state.sharing)
        XCTAssertTrue(model.state.holding)
        XCTAssertNil(model.sharingSection)
    }
    @MainActor func testOpeningAndSwitchingPanelsNeverChangesSharingOrHold() throws {
        let suite = "app.setbeam.tests.sharing-navigation.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        var state = SessionState()
        state.beginMonitoring(); state.updateSource(available: true)
        try state.startSharing(); try state.setHold(true)
        let model = SessionModel(initialState: state, preferences: preferences)
        XCTAssertNil(model.sharingSection)
        XCTAssertFalse(model.sharingInWindow)
        for section in SharingSection.allCases {
            model.showSharing(section)
            XCTAssertEqual(model.sharingSection, section)
            XCTAssertTrue(model.state.monitoring)
            XCTAssertTrue(model.state.sharing)
            XCTAssertTrue(model.state.holding)
        }
        model.showSharingInWindow()
        model.showSharing(.viewers)
        XCTAssertTrue(model.sharingInWindow, "Switching tabs keeps the chosen window presentation")
        model.closeSharing()
        XCTAssertNil(model.sharingSection)
        XCTAssertTrue(model.state.sharing)
        XCTAssertTrue(model.state.holding)
    }

    @MainActor func testStatusReopensLastSectionAndNeverChangesMedia() {
        let suite = "app.setbeam.tests.sharing-status.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.showSharing(.viewers); model.closeSharing(); model.showSharingStatus()
        XCTAssertEqual(model.sharingSection, .viewers)
        XCTAssertFalse(model.state.sharing)
        model.showSharingInWindow(); model.showSharingStatus()
        XCTAssertTrue(model.sharingInWindow)
        XCTAssertEqual(model.sharingSection, .viewers)
    }

    @MainActor func testSourceAndSharingDestinationsKeepTheSelectedSourcePrivate() {
        let suite = "app.setbeam.tests.destinations.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        let setup = SourceSetup(kind: .network, name: "Computer display")
        model.setup = setup
        model.openSourceDetails()
        XCTAssertNil(model.sheet, "Source settings open inside the source popover, not as a sheet")
        XCTAssertEqual(model.sourceDetailsRequest, 1)
        model.openNetworkSource()
        XCTAssertNil(model.sheet, "The stream address opens in the source popover, not a form sheet")
        XCTAssertEqual(model.streamAddressRequest, 1)
        model.renameSession()
        XCTAssertNil(model.sheet, "The session title is edited in place")
        XCTAssertEqual(model.renameSessionRequest, 1)
        XCTAssertTrue(model.renameSessionPending)
        model.present(.about)
        model.showSharing(.viewers)
        XCTAssertEqual(model.sheet, .about, "A request review preserves an open sheet")
        XCTAssertTrue(model.sharingInWindow, "Use the separate window while a sheet is open")
        XCTAssertEqual(model.setup?.id, setup.id)
        XCTAssertFalse(model.state.sharing)
        XCTAssertFalse(model.state.holding)
    }

    @MainActor func testChangingViewingNetworkPreservesWiFiJoinDetails() {
        let suite = "app.setbeam.tests.viewer-network.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        preferences.set("Studio Guests", forKey: "wifiSSID")
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.wifiPassword = "Test-only join password"
        model.changeViewingNetwork("lo0")
        XCTAssertEqual(model.networkChoice, "lo0")
        XCTAssertEqual(model.wifiSSID, "Studio Guests")
        XCTAssertEqual(model.wifiPassword, "Test-only join password")
        XCTAssertEqual(preferences.string(forKey: "wifiSSID"), "Studio Guests")
    }
    func testPresentationDecisionsProtectThePictureAndModalDrafts() {
        XCTAssertEqual(SharingDestination.resolve(section: nil, preferWindow: true, hasSheet: false, screenWidth: 1600), .hidden)
        XCTAssertEqual(SharingDestination.resolve(section: .viewers, preferWindow: false, hasSheet: false, screenWidth: 1600), .inline)
        XCTAssertEqual(SharingDestination.resolve(section: .viewers, preferWindow: false, hasSheet: false, screenWidth: 900), .window)
        XCTAssertEqual(SharingDestination.resolve(section: .viewers, preferWindow: false, hasSheet: true, screenWidth: 1600), .window)
        XCTAssertEqual(SharingDestination.resolve(section: .chat, preferWindow: true, hasSheet: false, screenWidth: 1600), .window)
    }
    @MainActor func testRepeatedViewerRequestsRaiseTheSameDestinationAndKeepDrafts() {
        let suite = "app.setbeam.tests.sharing-focus.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.showAudienceControls()
        model.sharingDraft?.address = "draft-address"
        model.sharingDraft?.quality = .light
        model.audienceControlsShown = false
        model.showAudienceControls()
        XCTAssertEqual(model.sharingDraft?.address, "draft-address")
        XCTAssertEqual(model.sharingDraft?.quality, .light)
        model.showSharing(.viewers); model.showSharingInWindow()
        let focus = model.sharingFocusRequest
        model.showSharing(.viewers)
        XCTAssertGreaterThan(model.sharingFocusRequest, focus)
        XCTAssertEqual(model.sharingSection, .viewers)
        XCTAssertTrue(model.sharingInWindow)
        model.closeSharing()
        XCTAssertFalse(model.sharingInWindow)
    }

    func testRequestCardSuppressionRequiresTheVisibleViewerDestination() {
        XCTAssertTrue(ViewerRequestPresentation.isVisible(appActive: true, section: .viewers, detached: false, keyIsMonitor: true, keyIsSharing: false, hasSheet: false))
        XCTAssertFalse(ViewerRequestPresentation.isVisible(appActive: true, section: .viewers, detached: false, keyIsMonitor: true, keyIsSharing: false, hasSheet: true))
        XCTAssertTrue(ViewerRequestPresentation.isVisible(appActive: true, section: .viewers, detached: true, keyIsMonitor: false, keyIsSharing: true, hasSheet: true))
        XCTAssertFalse(ViewerRequestPresentation.isVisible(appActive: false, section: .viewers, detached: true, keyIsMonitor: false, keyIsSharing: true, hasSheet: false))
        XCTAssertFalse(ViewerRequestPresentation.isVisible(appActive: true, section: .chat, detached: true, keyIsMonitor: false, keyIsSharing: true, hasSheet: false))
    }

    @MainActor func testSourceSettingsNeverBlockOtherPresentations() {
        let suite = "app.setbeam.tests.sheet-gate.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        model.openSourceDetails()
        XCTAssertEqual(model.sourceDetailsRequest, 0, "There are no source settings without a source")
        model.setup = SourceSetup(kind: .network, name: "Computer display")
        model.openSourceDetails()
        XCTAssertEqual(model.sourceDetailsRequest, 1)
        for next in [AppSheet.connection, .join, .about] {
            var prepared = false
            XCTAssertTrue(model.present(next) { prepared = true })
            XCTAssertTrue(prepared)
            XCTAssertEqual(model.sheet, next)
        }
        model.openSourceDetails()
        XCTAssertEqual(model.sheet, .about, "An open task sheet is not replaced by source settings")
        XCTAssertEqual(model.sourceDetailsRequest, 1)
    }

}
