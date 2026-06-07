import XCTest
@testable import AgentPetsCore

final class AgentToolTests: XCTestCase {
    func testRawValues() {
        XCTAssertEqual(AgentTool.claudeCode.rawValue, "claude-code")
        XCTAssertEqual(AgentTool.codex.rawValue, "codex")
    }

    func testDefaults() {
        XCTAssertEqual(AgentTool.claudeCode.defaultAppearanceId, "fox")
        XCTAssertEqual(AgentTool.codex.defaultAppearanceId, "wolf")
        XCTAssertEqual(AgentTool.claudeCode.defaultStateDepth, .rich)
        XCTAssertEqual(AgentTool.codex.defaultStateDepth, .rich)
    }

    func testResolvedFallsBackToClaudeCode() {
        XCTAssertEqual(AgentTool.resolved(from: nil), .claudeCode)
        XCTAssertEqual(AgentTool.resolved(from: "codex"), .codex)
        XCTAssertEqual(AgentTool.resolved(from: "unknown-tool"), .claudeCode)
    }

    func testStateDepthRawValues() {
        XCTAssertEqual(StateDepth.rich.rawValue, "rich")
        XCTAssertEqual(StateDepth.coarse.rawValue, "coarse")
    }
}
