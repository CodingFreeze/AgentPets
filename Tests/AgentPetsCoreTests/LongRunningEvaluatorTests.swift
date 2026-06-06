import XCTest
@testable import AgentPetsCore

final class LongRunningEvaluatorTests: XCTestCase {
    private func session(_ id: String, _ state: AgentPetState, updatedSecondsAgo: Double, now: Date) -> PetSession {
        PetSession(id: id, name: id, state: state, updatedAt: now.addingTimeInterval(-updatedSecondsAgo))
    }

    func testBumpsStaleActivePets() {
        let now = Date()
        let sessions = [
            session("a", .coding, updatedSecondsAgo: 60, now: now),
            session("b", .researching, updatedSecondsAgo: 10, now: now),
            session("c", .done, updatedSecondsAgo: 600, now: now),
            session("d", .longRunning, updatedSecondsAgo: 600, now: now)
        ]
        let result = LongRunningEvaluator.staleActiveIds(sessions: sessions, now: now, thresholdSeconds: 45)
        XCTAssertEqual(result, ["a"])
    }

    func testEmptyWhenNoneStale() {
        let now = Date()
        let sessions = [session("a", .coding, updatedSecondsAgo: 5, now: now)]
        XCTAssertTrue(LongRunningEvaluator.staleActiveIds(sessions: sessions, now: now, thresholdSeconds: 45).isEmpty)
    }
}
