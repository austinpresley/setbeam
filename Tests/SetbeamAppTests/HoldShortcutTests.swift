import XCTest
@testable import SetbeamApp

final class HoldShortcutTests: XCTestCase {
    func testHUDConfirmsOnlyTheObservedOutgoingState() {
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .applyingHold, elapsed: 1), .waiting)
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .sharing, elapsed: 1), .waiting,
                       "A request is not a confirmed Hold")
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .holding, elapsed: 1), .confirmed)
        XCTAssertEqual(HoldHUD.Outcome(target: .resume, phase: .resuming, elapsed: 1), .waiting)
        XCTAssertEqual(HoldHUD.Outcome(target: .resume, phase: .holding, elapsed: 1), .waiting)
        XCTAssertEqual(HoldHUD.Outcome(target: .resume, phase: .sharing, elapsed: 1), .confirmed)
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .failedHold, elapsed: 1), .problem)
        XCTAssertEqual(HoldHUD.Outcome(target: .resume, phase: .failedResume, elapsed: 1), .problem)
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .stopping, elapsed: 1), .problem)
        XCTAssertEqual(HoldHUD.Outcome(target: .hold, phase: .applyingHold, elapsed: 11), .problem,
                       "An unconfirmed change reports a problem instead of waiting forever")
    }

    func testShortcutChoicesHaveKeysExceptOff() {
        for shortcut in HoldShortcut.allCases {
            XCTAssertEqual(shortcut.keycaps.isEmpty, shortcut == .off)
            XCTAssertEqual(shortcut.menuShortcut == nil, shortcut == .off)
        }
        XCTAssertEqual(HoldShortcut.standard.title, "⌃⌥H")
    }

    @MainActor func testShortcutChoicePersistsAndDefaultsToControlOptionH() {
        let suite = "app.setbeam.tests.hold-shortcut.\(UUID().uuidString)"
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        let model = SessionModel(preferences: preferences)
        XCTAssertEqual(model.holdShortcut, .controlOptionH)
        model.setHoldShortcut(.off)
        XCTAssertEqual(SessionModel(preferences: preferences).holdShortcut, .off)
        model.setHoldShortcut(.controlOptionSpace)
        XCTAssertEqual(SessionModel(preferences: preferences).holdShortcut, .controlOptionSpace)
    }
}
