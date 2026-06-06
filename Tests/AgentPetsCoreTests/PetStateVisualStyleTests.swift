import XCTest
@testable import AgentPetsCore

final class PetStateVisualStyleTests: XCTestCase {
    func testEachStateHasDistinctShortLabel() {
        let labels = Set(AgentPetState.allCases.map(\.visualStyle.shortLabel))
        XCTAssertEqual(labels.count, AgentPetState.allCases.count)
    }

    func testBlockedAndWaitingForUserHaveDistinctBadges() {
        XCTAssertNotEqual(
            AgentPetState.blocked.visualStyle.badgeSymbol,
            AgentPetState.waitingForUser.visualStyle.badgeSymbol
        )
    }

    func testAttentionStatesEmphasizeGlow() {
        for state in [AgentPetState.waitingForUser, .blocked, .error] {
            XCTAssertTrue(state.visualStyle.emphasizesAttention, "\(state) should emphasize attention")
        }

        for state in [AgentPetState.idle, .coding, .researching, .done, .longRunning] {
            XCTAssertFalse(state.visualStyle.emphasizesAttention, "\(state) should not emphasize attention")
        }
    }

    func testGlowRolesAreDistinctAcrossStates() {
        let roles = AgentPetState.allCases.map(\.visualStyle.glowRole)
        XCTAssertEqual(Set(roles).count, roles.count)
    }

    func testVisualStyleMatchesStateIdentity() {
        for state in AgentPetState.allCases {
            XCTAssertEqual(PetStateVisualStyle.style(for: state), state.visualStyle)
        }
    }
}
