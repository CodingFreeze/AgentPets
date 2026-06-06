import XCTest
@testable import AgentPetsCore

final class PetSessionToolTests: XCTestCase {
    func testDefaultToolIsClaudeCode() {
        let session = PetSession(id: "a", name: "A")
        XCTAssertEqual(session.tool, "claude-code")
    }

    func testDecodesLegacySessionWithoutTool() throws {
        let json = #"{ "id": "a", "name": "A", "state": "idle", "createdAt": "2026-01-01T00:00:00.000000000Z", "updatedAt": "2026-01-01T00:00:00.000000000Z", "colorIndex": 0, "appearanceId": "agent-cat" }"#.data(using: .utf8)!
        let session = try JSONCoding.decoder.decode(PetSession.self, from: json)
        XCTAssertEqual(session.tool, "claude-code")
    }

    func testRoundTripsTool() throws {
        let session = PetSession(id: "a", name: "A", tool: "codex")
        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)
        XCTAssertEqual(decoded.tool, "codex")
    }

    func testSpawnRequestDecodesTool() throws {
        let json = #"{ "name": "A", "tool": "codex" }"#.data(using: .utf8)!
        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)
        XCTAssertEqual(request.tool, "codex")
    }

    func testStoreSpawnStoresTool() {
        let store = SessionStore()
        let session = store.spawn(id: "a", name: "A", tool: "codex")
        XCTAssertEqual(session.tool, "codex")
        XCTAssertEqual(store.session(id: "a")?.tool, "codex")
    }
}
