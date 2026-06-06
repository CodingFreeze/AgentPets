import XCTest
@testable import AgentPetsCore

final class MCPToolPlannerTests: XCTestCase {
    func testSetStatusValidStateProducesStateCall() throws {
        let plan = try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "researching", "message": "looking"], petId: "p1")
        XCTAssertEqual(plan, .updateState(petId: "p1", state: .researching, message: "looking"))
    }
    func testSetStatusInvalidStateThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "bogus"], petId: "p1"))
    }
    func testSetPetProducesAppearanceCall() throws {
        let plan = try MCPToolPlanner.plan(tool: "set_pet", arguments: ["appearance": "agent-dog"], petId: "p1")
        XCTAssertEqual(plan, .updateAppearance(petId: "p1", appearanceId: "agent-dog"))
    }
    func testUnknownToolThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "nope", arguments: [:], petId: "p1"))
    }
    func testMissingPetIdThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "done"], petId: nil))
    }
}
