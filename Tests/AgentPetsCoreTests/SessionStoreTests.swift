import XCTest
@testable import AgentPetsCore

final class SessionStoreTests: XCTestCase {
    func testSpawnUpdateRemoveLifecycle() {
        let store = SessionStore(dateProvider: {
            Date(timeIntervalSince1970: 100)
        })

        let spawned = store.spawn(
            id: "one",
            name: "Frontend",
            projectPath: "/tmp/frontend",
            initialState: .coding
        )

        XCTAssertEqual(spawned.id, "one")
        XCTAssertEqual(store.sessions.count, 1)

        let updated = store.updateState(
            id: "one",
            state: .waitingForUser,
            message: "Approve command"
        )

        XCTAssertEqual(updated?.state, .waitingForUser)
        XCTAssertEqual(updated?.lastMessage, "Approve command")

        XCTAssertTrue(store.remove(id: "one"))
        XCTAssertTrue(store.sessions.isEmpty)
    }

    func testSpawnReplacesExistingIdInsteadOfDuplicating() {
        let store = SessionStore()
        _ = store.spawn(id: "same", name: "First", initialState: .idle)
        _ = store.spawn(id: "same", name: "Second", initialState: .coding)

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions[0].name, "Second")
        XCTAssertEqual(store.sessions[0].state, .coding)
    }
}
