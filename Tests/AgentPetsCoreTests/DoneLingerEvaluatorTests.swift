import XCTest
@testable import AgentPetsCore

final class DoneLingerEvaluatorTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 10_000)

    private func session(_ id: String, endedSecondsAgo: Double?) -> PetSession {
        PetSession(
            id: id,
            name: id,
            state: endedSecondsAgo == nil ? .coding : .done,
            endedAt: endedSecondsAgo.map { now.addingTimeInterval(-$0) }
        )
    }

    func testEndedPastLingerIsReturned() {
        let s = session("a", endedSecondsAgo: 90)
        let ids = DoneLingerEvaluator.expiredIds(sessions: [s], now: now, lingerSeconds: 60)
        XCTAssertEqual(ids, ["a"])
    }

    func testEndedWithinLingerIsNotReturned() {
        let s = session("a", endedSecondsAgo: 30)
        let ids = DoneLingerEvaluator.expiredIds(sessions: [s], now: now, lingerSeconds: 60)
        XCTAssertEqual(ids, [])
    }

    func testNilEndedAtIsIgnored() {
        let s = session("a", endedSecondsAgo: nil)
        let ids = DoneLingerEvaluator.expiredIds(sessions: [s], now: now, lingerSeconds: 60)
        XCTAssertEqual(ids, [])
    }

    func testZeroLingerDisablesAutoRemoval() {
        let s = session("a", endedSecondsAgo: 10_000)
        let ids = DoneLingerEvaluator.expiredIds(sessions: [s], now: now, lingerSeconds: 0)
        XCTAssertEqual(ids, [])
    }

    func testMixedSessions() {
        let sessions = [
            session("expired", endedSecondsAgo: 120),
            session("fresh", endedSecondsAgo: 5),
            session("active", endedSecondsAgo: nil),
            session("alsoExpired", endedSecondsAgo: 61)
        ]
        let ids = DoneLingerEvaluator.expiredIds(sessions: sessions, now: now, lingerSeconds: 60)
        XCTAssertEqual(Set(ids), ["expired", "alsoExpired"])
    }
}
