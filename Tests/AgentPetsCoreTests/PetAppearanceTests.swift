import XCTest
@testable import AgentPetsCore

final class PetAppearanceTests: XCTestCase {
    func testKnownAppearanceIdsIncludeCatAndDog() {
        XCTAssertTrue(PetAppearance.isKnown("agent-cat"))
        XCTAssertTrue(PetAppearance.isKnown("agent-dog"))
    }

    func testUnknownAppearanceIdIsNotKnown() {
        XCTAssertFalse(PetAppearance.isKnown("agent-dragon"))
        XCTAssertFalse(PetAppearance.isKnown(""))
    }

    func testResolvedAppearanceFallsBackToDefaultForUnknownId() {
        XCTAssertEqual(PetAppearance.resolved(for: "agent-dragon"), PetAppearance.defaultId)
        XCTAssertEqual(PetAppearance.resolved(for: "agent-cat"), "agent-cat")
        XCTAssertEqual(PetAppearance.resolved(for: "agent-dog"), "agent-dog")
    }

    func testDefaultAppearanceIdIsAgentCat() {
        XCTAssertEqual(PetAppearance.defaultId, "agent-cat")
    }
}
