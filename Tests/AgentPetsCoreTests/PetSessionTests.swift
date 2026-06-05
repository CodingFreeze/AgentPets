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
            position: PetPosition(x: 10, y: 20)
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
        XCTAssertEqual(decoded, session)
    }

    func testDefaultDatesRoundTripAtWirePrecision() throws {
        let session = PetSession(id: "fresh", name: "Fresh")

        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)

        XCTAssertEqual(decoded, session)
    }
}
