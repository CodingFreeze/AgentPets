import XCTest
@testable import AgentPetsCore

final class PetRosterTests: XCTestCase {
    func testRosterLoadsAndContainsFox() {
        let r = PetRoster.shared
        XCTAssertFalse(r.entries.isEmpty)
        XCTAssertTrue(r.contains("fox"))
        XCTAssertEqual(r.displayName(for: "fox"), "Fox")
        XCTAssertEqual(r.icon(for: "fox"), "🦊")
    }
    func testIdsAreUniqueKebab() {
        let ids = PetRoster.shared.entries.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for id in ids { XCTAssertEqual(id, id.lowercased()); XCTAssertFalse(id.contains(" ")) }
    }
    func testGroupedByCategoryNonEmpty() {
        let grouped = PetRoster.shared.grouped()
        XCTAssertFalse(grouped.isEmpty)
        XCTAssertTrue(grouped.allSatisfy { !$0.entries.isEmpty })
    }
    func testIconFallbackForUnknownId() {
        XCTAssertFalse(PetRoster.shared.icon(for: "nope").isEmpty)
    }
}
