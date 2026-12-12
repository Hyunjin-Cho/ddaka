import XCTest
@testable import ddaka

final class CleaningSessionTests: XCTestCase {
    func testMissedTicksAndDeadline() {
        let start = DispatchTime(uptimeNanoseconds: 123_456_789)
        let session = CleaningSession(duration: 180, startedAt: start)
        XCTAssertEqual(session.remainingSeconds(at: start), 180)
        XCTAssertEqual(session.remainingSeconds(at: start + .milliseconds(999)), 180)
        XCTAssertEqual(session.remainingSeconds(at: start + .seconds(1)), 179)
        XCTAssertEqual(session.remainingSeconds(at: start + .milliseconds(3650)), 177)
        XCTAssertEqual(session.remainingSeconds(at: start + .milliseconds(179999)), 1)
        XCTAssertEqual(session.remainingSeconds(at: start + .seconds(180)), 0)
        XCTAssertEqual(session.remainingSeconds(at: start + .seconds(191)), 0)
    }

    func testFirstCallbackAfterAStallCanEndTheSession() {
        let start = DispatchTime.now()
        let session = CleaningSession(duration: 4, startedAt: start)
        XCTAssertEqual(session.remainingSeconds(at: start + .milliseconds(4500)), 0)
        XCTAssertEqual(session.elapsedSeconds(at: start + .milliseconds(4500)), 4.5, accuracy: 0.001)
    }

    func testOnlyConfirmedReactivationCounts() {
        var session = CleaningSession(duration: 180)
        var active = false
        XCTAssertFalse(session.recoverTap(enable: {}, isEnabled: { active }))
        XCTAssertEqual(session.recoveries, 0)
        XCTAssertTrue(session.recoverTap(enable: { active = true }, isEnabled: { active }))
        XCTAssertEqual(session.recoveries, 1)
        XCTAssertFalse(session.recoverTap(enable: { active = false }, isEnabled: { active }))
        XCTAssertEqual(session.recoveries, 1)
    }
}
