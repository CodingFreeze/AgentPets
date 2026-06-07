import XCTest
@testable import AgentPetsCore

final class PetAppearanceTests: XCTestCase {
    func testDefaultIsFox() {
        XCTAssertEqual(PetAppearance.defaultId, "fox")
    }

    func testKnownIdsMatchRoster() {
        XCTAssertEqual(PetAppearance.knownIds, PetRoster.shared.ids)
        XCTAssertTrue(PetAppearance.isKnown("fox"))
        XCTAssertTrue(PetAppearance.isKnown("wolf"))
    }

    func testUnknownAppearanceIdIsNotKnown() {
        XCTAssertFalse(PetAppearance.isKnown("agent-dragon"))
        XCTAssertFalse(PetAppearance.isKnown(""))
    }

    func testLegacyIdsCoerceToDefault() {
        // The retired cat/dog ids and any unknown id resolve to the default.
        XCTAssertEqual(PetAppearance.resolved(for: "agent-cat"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "agent-dog"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "agent-dragon"), "fox")
        XCTAssertFalse(PetAppearance.isKnown("agent-cat"))
    }

    func testKnownIdResolvesToItself() {
        XCTAssertEqual(PetAppearance.resolved(for: "fox"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "bear"), "bear")
    }
}
