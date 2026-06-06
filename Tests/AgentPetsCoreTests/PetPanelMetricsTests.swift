import XCTest
@testable import AgentPetsCore

final class PetPanelMetricsTests: XCTestCase {
    func testPanelGivesTransformHeadroomAroundSprite() {
        // The panel must be larger than the sprite on every side so motion and
        // reaction transforms (scale up to ~1.25x, offsets up to ~12pt) never
        // reach the window edge and clip the pet.
        let horizontalHeadroom = (PetPanelMetrics.panelWidth - PetPanelMetrics.spriteWidth) / 2
        let verticalHeadroom = (PetPanelMetrics.panelHeight - PetPanelMetrics.spriteHeight) / 2
        // Worst case from centre: spriteSide * 1.25 / 2 + ~12pt offset.
        let worstExtra = PetPanelMetrics.spriteWidth * 0.25 / 2 + 12
        XCTAssertGreaterThanOrEqual(horizontalHeadroom, worstExtra)
        XCTAssertGreaterThanOrEqual(verticalHeadroom, worstExtra)
    }

    func testSpriteIsSquareAndSmallerThanPanel() {
        XCTAssertEqual(PetPanelMetrics.spriteWidth, PetPanelMetrics.spriteHeight)
        XCTAssertLessThan(PetPanelMetrics.spriteWidth, PetPanelMetrics.panelWidth)
        XCTAssertLessThan(PetPanelMetrics.spriteHeight, PetPanelMetrics.panelHeight)
    }

    func testPanelSizeMatchesPetSizeStruct() {
        XCTAssertEqual(
            PetPanelMetrics.panelSize,
            PetSize(width: PetPanelMetrics.panelWidth, height: PetPanelMetrics.panelHeight)
        )
    }

    func testNoLegacyCardPadding() {
        XCTAssertEqual(PetPanelMetrics.contentPadding, 0)
    }

    func testBadgeInsetIsMinimal() {
        XCTAssertLessThanOrEqual(PetPanelMetrics.badgeDiameter, 12)
        XCTAssertGreaterThan(PetPanelMetrics.badgeDiameter, 0)
    }
}
