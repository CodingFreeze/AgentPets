import XCTest
@testable import AgentPetsCore

final class PetSessionDisplayDetailsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testHoverTextIncludesAllFields() {
        let session = PetSession(
            id: "abc",
            name: "Frontend",
            projectPath: "/Users/me/Documents/Pets",
            state: .coding,
            updatedAt: now.addingTimeInterval(-120),
            lastMessage: "Editing files"
        )

        let text = PetSessionDisplayDetails.hoverText(for: session, now: now)

        XCTAssertTrue(text.contains("Frontend"))
        XCTAssertTrue(text.contains("Coding"))
        XCTAssertTrue(text.contains("Pets"))
        XCTAssertTrue(text.contains("Editing files"))
        XCTAssertTrue(text.contains("2 min ago"))
    }

    func testHoverTextUsesRepoNameFromProjectPath() {
        let session = PetSession(
            id: "abc",
            name: "Backend",
            projectPath: "/tmp/my-repo",
            state: .idle,
            updatedAt: now
        )

        let text = PetSessionDisplayDetails.hoverText(for: session, now: now)

        XCTAssertTrue(text.contains("my-repo"))
        XCTAssertFalse(text.contains("/tmp/my-repo"))
    }

    func testHoverTextOmitsMissingOptionalFields() {
        let session = PetSession(
            id: "abc",
            name: "Solo",
            state: .done,
            updatedAt: now
        )

        let text = PetSessionDisplayDetails.hoverText(for: session, now: now)

        XCTAssertTrue(text.contains("Solo"))
        XCTAssertTrue(text.contains("Done"))
        XCTAssertFalse(text.contains("Project:"))
        XCTAssertFalse(text.contains("Last message:"))
    }

    func testHoverTextShowsJustNowForRecentUpdate() {
        let session = PetSession(
            id: "abc",
            name: "Fresh",
            state: .idle,
            updatedAt: now.addingTimeInterval(-5)
        )

        let text = PetSessionDisplayDetails.hoverText(for: session, now: now)

        XCTAssertTrue(text.contains("just now"))
    }
}
