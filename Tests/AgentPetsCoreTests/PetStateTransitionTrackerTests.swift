import XCTest
@testable import AgentPetsCore

final class PetStateTransitionTrackerTests: XCTestCase {
    func testFirstObservationDoesNotReact() {
        var tracker = PetStateTransitionTracker()
        let session = PetSession(id: "alpha", name: "Alpha", state: .coding)

        let transitions = tracker.transitions(for: [session])

        XCTAssertEqual(transitions.count, 1)
        XCTAssertEqual(transitions[0].initialReaction, .none)
    }

    func testSameStateUpdateDoesNotReact() {
        var tracker = PetStateTransitionTracker()
        let first = PetSession(id: "alpha", name: "Alpha", state: .coding)
        _ = tracker.transitions(for: [first])

        let second = PetSession(id: "alpha", name: "Alpha", state: .coding, lastMessage: "still coding")
        let transitions = tracker.transitions(for: [second])

        XCTAssertEqual(transitions[0].initialReaction, .none)
    }

    func testStateChangeProducesReaction() {
        var tracker = PetStateTransitionTracker()
        _ = tracker.transitions(for: [PetSession(id: "alpha", name: "Alpha", state: .coding)])

        let transitions = tracker.transitions(for: [
            PetSession(id: "alpha", name: "Alpha", state: .waitingForUser)
        ])

        XCTAssertEqual(
            transitions[0].initialReaction,
            .combined(peakScale: 1.18, nudgeX: 8, nudgeY: 0)
        )
    }

    func testRemovedSessionCleansStaleState() {
        var tracker = PetStateTransitionTracker()
        _ = tracker.transitions(for: [PetSession(id: "alpha", name: "Alpha", state: .coding)])
        _ = tracker.transitions(for: [])

        let transitions = tracker.transitions(for: [
            PetSession(id: "alpha", name: "Alpha", state: .waitingForUser)
        ])

        XCTAssertEqual(transitions[0].initialReaction, .none)
    }

    func testMultiplePetsTrackedIndependently() {
        var tracker = PetStateTransitionTracker()
        _ = tracker.transitions(for: [
            PetSession(id: "alpha", name: "Alpha", state: .coding),
            PetSession(id: "beta", name: "Beta", state: .idle)
        ])

        let transitions = tracker.transitions(for: [
            PetSession(id: "alpha", name: "Alpha", state: .done),
            PetSession(id: "beta", name: "Beta", state: .idle)
        ])

        XCTAssertEqual(transitions[0].initialReaction, .celebrate)
        XCTAssertEqual(transitions[1].initialReaction, .none)
    }
}
