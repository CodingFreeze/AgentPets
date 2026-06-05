import XCTest
@testable import AgentPetsCore

final class APICodingTests: XCTestCase {
    func testSpawnRequestDecodesSnakeCaseState() throws {
        let json = Data("""
        {"id":"abc","name":"Frontend","projectPath":"/tmp/repo","state":"waiting_for_user"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)

        XCTAssertEqual(request.id, "abc")
        XCTAssertEqual(request.name, "Frontend")
        XCTAssertEqual(request.projectPath, "/tmp/repo")
        XCTAssertEqual(request.state, .waitingForUser)
    }

    func testStateUpdateRequestDecodesMessage() throws {
        let json = Data("""
        {"state":"blocked","message":"Needs credentials"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(UpdatePetStateRequest.self, from: json)

        XCTAssertEqual(request.state, .blocked)
        XCTAssertEqual(request.message, "Needs credentials")
    }
}
