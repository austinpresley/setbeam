import XCTest
import SetbeamCore
@testable import SetbeamApp

final class MenuBarTallyTests: XCTestCase {
    private func session(sharing: Bool = true, holding: Bool = false, available: Bool = true) throws -> SessionState {
        var s = SessionState(); s.beginMonitoring(); s.updateSource(available: true)
        if sharing { try s.startSharing(); try s.setHold(holding); s.updateAudience(available: available) }
        return s
    }

    /// The icon claims live or Hold only from confirmed outgoing state, never from a request.
    func testTallyFollowsConfirmedOutgoingState() throws {
        let idle = AudiencePresentation(session: try session(sharing: false), control: .init(), localReady: true, busy: false)
        XCTAssertEqual(MenuBarTally.state(idle), .idle)
        let starting = AudiencePresentation(session: try session(sharing: false), control: .init(), change: .startSharing, localReady: true, busy: true)
        XCTAssertEqual(MenuBarTally.state(starting), .changing)
        var control = AudienceControlState(); control.observe(try session())
        XCTAssertEqual(MenuBarTally.state(AudiencePresentation(session: try session(), control: control, localReady: true, busy: false)), .live)
        control.observe(try session(holding: true))
        XCTAssertEqual(MenuBarTally.state(AudiencePresentation(session: try session(holding: true), control: control, localReady: true, busy: false)), .held)
        control.begin(.resume)
        let resuming = AudiencePresentation(session: try session(available: false), control: control, localReady: true, busy: true)
        XCTAssertEqual(MenuBarTally.state(resuming), .changing)
        let lost = AudiencePresentation(session: try session(holding: true, available: false), control: .init(), localReady: true, busy: false)
        XCTAssertEqual(MenuBarTally.state(lost), .attention)
    }

    /// Waiting viewers add to the tally instead of replacing it, so Hold stays visible.
    @MainActor func testRequestsKeepTheTallyAndAreSpoken() {
        let held = MenuBarTally.image(.held, requests: 2)
        XCTAssertFalse(held.isTemplate)
        XCTAssertGreaterThan(held.size.width, MenuBarTally.image(.held, requests: 0).size.width)
        XCTAssertEqual(held.accessibilityDescription, "Setbeam, on Hold, 2 waiting to join")
        let idle = MenuBarTally.image(.idle, requests: 0)
        XCTAssertTrue(idle.isTemplate)
        XCTAssertEqual(idle.accessibilityDescription, "Setbeam, private")
    }
}
