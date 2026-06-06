import XCTest
@testable import AgentPetsCore

final class AgentPetStateTests: XCTestCase {
    func testAllRawValuesRoundTrip() throws {
        let values = [
            "idle",
            "coding",
            "researching",
            "waiting_for_user",
            "done",
            "blocked",
            "error",
            "long_running"
        ]

        for value in values {
            let state = try XCTUnwrap(AgentPetState(rawValue: value))
            XCTAssertEqual(state.rawValue, value)
        }
    }

    func testAttentionStates() {
        XCTAssertTrue(AgentPetState.waitingForUser.isAttentionState)
        XCTAssertTrue(AgentPetState.blocked.isAttentionState)
        XCTAssertTrue(AgentPetState.error.isAttentionState)

        for state in [AgentPetState.idle, .coding, .researching, .done, .longRunning] {
            XCTAssertFalse(state.isAttentionState)
        }
    }

    func testSoundEventsLimitedToPeacefulDefaults() {
        XCTAssertEqual(AgentPetState.waitingForUser.soundEvent, .attention)
        XCTAssertEqual(AgentPetState.done.soundEvent, .done)
        XCTAssertEqual(AgentPetState.error.soundEvent, .error)
        XCTAssertNil(AgentPetState.blocked.soundEvent)
        XCTAssertNil(AgentPetState.coding.soundEvent)
        XCTAssertNil(AgentPetState.researching.soundEvent)
        XCTAssertNil(AgentPetState.idle.soundEvent)
        XCTAssertNil(AgentPetState.longRunning.soundEvent)
    }
}
