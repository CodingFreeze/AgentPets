import XCTest
@testable import AgentPetsCore

final class PetSnapTests: XCTestCase {
    private let frame = VisibleFrame(x: 0, y: 0, width: 1440, height: 900)
    private let petSize = PetSize(width: 80, height: 88)

    func testSnapsXToRightEdgeColumnWhenNearRightEdge() {
        let dropped = PetPosition(x: 1320, y: 400)

        let snapped = PetSnap.snapToEdge(
            position: dropped,
            visibleFrame: frame,
            petSize: petSize
        )

        XCTAssertEqual(snapped.x, 1348, accuracy: 0.001)
        XCTAssertEqual(snapped.y, 400, accuracy: 0.001)
    }

    func testLeavesPositionUnchangedWhenFarFromEdges() {
        let dropped = PetPosition(x: 500, y: 400)

        let snapped = PetSnap.snapToEdge(
            position: dropped,
            visibleFrame: frame,
            petSize: petSize
        )

        XCTAssertEqual(snapped, dropped)
    }

    func testSnapsXToLeftEdgeColumnWhenNearLeftEdge() {
        let dropped = PetPosition(x: 20, y: 300)

        let snapped = PetSnap.snapToEdge(
            position: dropped,
            visibleFrame: frame,
            petSize: petSize
        )

        XCTAssertEqual(snapped.x, 12, accuracy: 0.001)
        XCTAssertEqual(snapped.y, 300, accuracy: 0.001)
    }
}
