import XCTest
@testable import AgentPetsCore

final class AgentStateMapperTests: XCTestCase {
    private func event(_ name: String, tool: String? = nil, success: Bool? = nil) -> HookEvent {
        HookEvent(eventName: name, sessionId: "s1", cwd: "/tmp/proj", toolName: tool, success: success)
    }

    func testSessionStartSpawnsCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("SessionStart"), depth: .rich), .spawn(.coding))
    }

    func testUserPromptSubmitCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("UserPromptSubmit"), depth: .rich), .setState(.coding))
    }

    func testEditingToolsCode() {
        for tool in ["Edit", "Write", "MultiEdit", "NotebookEdit", "Bash"] {
            XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: tool), depth: .rich), .setState(.coding), tool)
        }
    }

    func testResearchToolsResearching() {
        for tool in ["Read", "Grep", "Glob", "WebSearch", "WebFetch", "Task"] {
            XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: tool), depth: .rich), .setState(.researching), tool)
        }
    }

    func testUnknownToolDefaultsCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: "MysteryTool"), depth: .rich), .setState(.coding))
    }

    func testPostToolUseFailureBlocked() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: false), depth: .rich), .setState(.blocked))
    }

    func testPostToolUseSuccessIgnored() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: true), depth: .rich), .ignore)
    }

    func testNotificationWaiting() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Notification"), depth: .rich), .setState(.waitingForUser))
    }

    // Codex emits PermissionRequest where Claude Code emits Notification; both mean
    // the agent is paused awaiting the user. (Codex hooks share Claude's payload schema.)
    func testPermissionRequestWaiting() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PermissionRequest"), depth: .rich), .setState(.waitingForUser))
    }

    func testCoarseKeepsPermissionRequestWaiting() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PermissionRequest"), depth: .coarse), .setState(.waitingForUser))
    }

    func testStopDone() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Stop"), depth: .rich), .setState(.done))
    }

    func testSessionEndEnds() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("SessionEnd"), depth: .rich), .end)
    }

    func testSessionEndEndsCoarse() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("SessionEnd"), depth: .coarse), .end)
    }

    func testUnknownEventIgnored() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreCompact"), depth: .rich), .ignore)
    }

    func testCoarseCollapsesResearchingToCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: "Grep"), depth: .coarse), .setState(.coding))
    }

    func testCoarseKeepsWaitingDoneBlocked() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Notification"), depth: .coarse), .setState(.waitingForUser))
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Stop"), depth: .coarse), .setState(.done))
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: false), depth: .coarse), .setState(.blocked))
    }

    func testParseFromJSON() throws {
        let json = #"{ "hook_event_name": "PreToolUse", "session_id": "abc", "cwd": "/x", "tool_name": "Edit" }"#.data(using: .utf8)!
        let event = try XCTUnwrap(HookEvent(json: json))
        XCTAssertEqual(event.eventName, "PreToolUse")
        XCTAssertEqual(event.sessionId, "abc")
        XCTAssertEqual(event.cwd, "/x")
        XCTAssertEqual(event.toolName, "Edit")
    }

    func testParseDetectsToolError() throws {
        let json = #"{ "hook_event_name": "PostToolUse", "session_id": "abc", "tool_name": "Bash", "tool_response": { "is_error": true } }"#.data(using: .utf8)!
        let event = try XCTUnwrap(HookEvent(json: json))
        XCTAssertEqual(event.success, false)
    }
}
