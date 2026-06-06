import XCTest
@testable import AgentPetsCore

final class CodexDefaultsTests: XCTestCase {
    func testCodexResolvesToDogWithRichDefault() {
        let config = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(config.appearanceId, "agent-dog")
        XCTAssertEqual(config.tool, .codex)
        XCTAssertEqual(config.stateDepth, .rich)
    }

    func testClaudeAndCodexGetDifferentDefaultAppearances() {
        let claude = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: nil)
        let codex = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertNotEqual(claude.appearanceId, codex.appearanceId)
    }
}
