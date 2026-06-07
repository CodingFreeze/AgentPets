import XCTest
@testable import AgentPetsCore

final class APICodingTests: XCTestCase {
    func testSpawnRequestDecodesAppearanceId() throws {
        let json = Data("""
        {"id":"dog1","name":"Dog","appearanceId":"agent-dog","state":"idle"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)

        XCTAssertEqual(request.id, "dog1")
        XCTAssertEqual(request.name, "Dog")
        XCTAssertEqual(request.appearanceId, "agent-dog")
        XCTAssertEqual(request.state, .idle)
    }

    func testSpawnRequestDecodesWithoutAppearanceId() throws {
        let json = Data("""
        {"id":"abc","name":"Frontend","projectPath":"/tmp/repo","state":"waiting_for_user"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)

        XCTAssertEqual(request.id, "abc")
        XCTAssertEqual(request.name, "Frontend")
        XCTAssertEqual(request.projectPath, "/tmp/repo")
        XCTAssertEqual(request.state, .waitingForUser)
        XCTAssertNil(request.appearanceId)
    }

    func testStateUpdateRequestDecodesMessage() throws {
        let json = Data("""
        {"state":"blocked","message":"Needs credentials"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(UpdatePetStateRequest.self, from: json)

        XCTAssertEqual(request.state, .blocked)
        XCTAssertEqual(request.message, "Needs credentials")
    }

    func testScaleUpdateRequestDecodesScale() throws {
        let json = Data("""
        {"scale":1.6}
        """.utf8)

        let request = try JSONCoding.decoder.decode(UpdatePetScaleRequest.self, from: json)

        XCTAssertEqual(request.scale, 1.6)
    }

    func testSpawnRequestDecodesSoundEnabled() throws {
        let json = Data("""
        {"id":"quiet","name":"Quiet","soundEnabled":false}
        """.utf8)

        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)

        XCTAssertEqual(request.id, "quiet")
        XCTAssertEqual(request.soundEnabled, false)
    }
}
