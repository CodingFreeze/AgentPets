import XCTest
@testable import AgentPetsCore

final class LayoutTests: XCTestCase {
    func testRightEdgeLineupPositionsPetsVertically() {
        let sessions = [
            PetSession(id: "a", name: "A"),
            PetSession(id: "b", name: "B"),
            PetSession(id: "c", name: "C")
        ]

        let positions = PetLineup.calculate(
            sessions: sessions,
            request: LineupRequest(edge: .right, spacing: 12),
            visibleFrame: VisibleFrame(x: 0, y: 0, width: 1440, height: 900),
            petSize: PetSize(width: 112, height: 112)
        )

        XCTAssertEqual(positions["a"], PetPosition(x: 1316, y: 776))
        XCTAssertEqual(positions["b"], PetPosition(x: 1316, y: 652))
        XCTAssertEqual(positions["c"], PetPosition(x: 1316, y: 528))
    }
}
