import XCTest
@testable import AgentPetsCore

final class PetPanelMetricsTests: XCTestCase {
    func testPanelSizeFitsSpritePlusBadgeOnly() {
        XCTAssertEqual(PetPanelMetrics.panelWidth, 80)
        XCTAssertEqual(PetPanelMetrics.panelHeight, 88)
        XCTAssertLessThanOrEqual(PetPanelMetrics.panelWidth, 96)
        XCTAssertLessThanOrEqual(PetPanelMetrics.panelHeight, 96)
    }

    func testSpriteAreaMatchesPanelWidth() {
        XCTAssertEqual(PetPanelMetrics.spriteWidth, 80)
        XCTAssertEqual(PetPanelMetrics.spriteHeight, 80)
        XCTAssertEqual(PetPanelMetrics.spriteWidth, PetPanelMetrics.panelWidth)
    }

    func testPanelSizeMatchesPetSizeStruct() {
        XCTAssertEqual(
            PetPanelMetrics.panelSize,
            PetSize(width: PetPanelMetrics.panelWidth, height: PetPanelMetrics.panelHeight)
        )
    }

    func testNoLegacyCardPaddingBudget() {
        XCTAssertLessThan(PetPanelMetrics.panelWidth, 88)
        XCTAssertLessThan(PetPanelMetrics.panelHeight, 112)
        XCTAssertEqual(PetPanelMetrics.contentPadding, 0)
    }

    func testBadgeInsetIsMinimal() {
        XCTAssertLessThanOrEqual(PetPanelMetrics.badgeDiameter, 12)
        XCTAssertGreaterThan(PetPanelMetrics.badgeDiameter, 0)
    }
}
