import XCTest
@testable import AgentPetsCore

final class PetSessionTests: XCTestCase {
    func testSessionCodableRoundTrip() throws {
        let session = PetSession(
            id: "abc123",
            name: "Frontend",
            projectPath: "/tmp/repo",
            state: .coding,
            createdAt: Date(timeIntervalSince1970: 1),
            updatedAt: Date(timeIntervalSince1970: 2),
            lastMessage: "Editing files",
            colorIndex: 3,
            position: PetPosition(x: 10, y: 20),
            appearanceId: "agent-dog"
        )

        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)

        XCTAssertEqual(decoded.id, "abc123")
        XCTAssertEqual(decoded.name, "Frontend")
        XCTAssertEqual(decoded.projectPath, "/tmp/repo")
        XCTAssertEqual(decoded.state, .coding)
        XCTAssertEqual(decoded.createdAt, Date(timeIntervalSince1970: 1))
        XCTAssertEqual(decoded.updatedAt, Date(timeIntervalSince1970: 2))
        XCTAssertEqual(decoded.lastMessage, "Editing files")
        XCTAssertEqual(decoded.colorIndex, 3)
        XCTAssertEqual(decoded.position, PetPosition(x: 10, y: 20))
        XCTAssertEqual(decoded.appearanceId, "agent-dog")
        XCTAssertEqual(decoded, session)
    }

    func testMissingAppearanceIdDecodesAsDefault() throws {
        let legacyJSON = Data("""
        {
          "id": "legacy",
          "name": "Legacy",
          "state": "idle",
          "createdAt": "1970-01-01T00:00:00.000000000Z",
          "updatedAt": "1970-01-01T00:00:00.000000000Z",
          "colorIndex": 0
        }
        """.utf8)

        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: legacyJSON)

        XCTAssertEqual(decoded.appearanceId, PetAppearance.defaultId)
    }

    func testDefaultAppearanceIdIsAgentCat() {
        let session = PetSession(id: "fresh", name: "Fresh")
        XCTAssertEqual(session.appearanceId, "agent-cat")
    }

    func testDefaultDatesRoundTripAtWirePrecision() throws {
        let session = PetSession(id: "fresh", name: "Fresh")

        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)

        XCTAssertEqual(decoded, session)
    }
}

final class PetSessionScaleSoundTests: XCTestCase {
    func testDecodeWithoutNewFieldsUsesDefaults() throws {
        let json = #"{"id":"a","name":"A","state":"idle","createdAt":"1970-01-01T00:00:00.000000000Z","updatedAt":"1970-01-01T00:00:00.000000000Z","colorIndex":0,"appearanceId":"agent-cat","tool":"claude-code"}"#.data(using: .utf8)!
        let s = try JSONCoding.decoder.decode(PetSession.self, from: json)
        XCTAssertEqual(s.scale, 1.0)
        XCTAssertNil(s.soundEnabled)
    }
    func testRoundTripPreservesNewFields() throws {
        var s = PetSession(id: "a", name: "A")
        s.scale = 1.3; s.soundEnabled = false
        let data = try JSONCoding.encoder.encode(s)
        let back = try JSONCoding.decoder.decode(PetSession.self, from: data)
        XCTAssertEqual(back.scale, 1.3)
        XCTAssertEqual(back.soundEnabled, false)
    }
}
