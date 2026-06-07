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

    func testSpawnStoresAppearanceId() {
        let store = SessionStore()
        let spawned = store.spawn(
            id: "dog1",
            name: "Dog",
            initialState: .idle,
            appearanceId: "agent-dog"
        )

        XCTAssertEqual(spawned.appearanceId, "agent-dog")
        XCTAssertEqual(store.session(id: "dog1")?.appearanceId, "agent-dog")
    }

    func testSpawnDefaultsAppearanceIdToAgentCat() {
        let store = SessionStore()
        let spawned = store.spawn(id: "cat1", name: "Cat", initialState: .idle)

        XCTAssertEqual(spawned.appearanceId, PetAppearance.defaultId)
    }

    func testSpawnReplacesExistingIdInsteadOfDuplicating() {
        let store = SessionStore()
        _ = store.spawn(id: "same", name: "First", initialState: .idle)
        _ = store.spawn(id: "same", name: "Second", initialState: .coding)

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions[0].name, "Second")
        XCTAssertEqual(store.sessions[0].state, .coding)
    }

    func testUpdateAppearanceUpdatesAppearanceIdAndReturnsSession() {
        let store = SessionStore(dateProvider: {
            Date(timeIntervalSince1970: 200)
        })
        _ = store.spawn(id: "pet-a", name: "Alpha", initialState: .idle, appearanceId: "agent-cat")

        let updated = store.updateAppearance(id: "pet-a", appearanceId: "agent-dog")

        XCTAssertNotNil(updated)
        XCTAssertEqual(updated?.appearanceId, "agent-dog")
        XCTAssertEqual(store.session(id: "pet-a")?.appearanceId, "agent-dog")
    }

    func testUpdateAppearanceReturnsNilForUnknownId() {
        let store = SessionStore()

        let result = store.updateAppearance(id: "does-not-exist", appearanceId: "agent-dog")

        XCTAssertNil(result)
    }

    func testMarkEndedSetsDoneAndEndedAt() {
        let store = SessionStore(dateProvider: { Date(timeIntervalSince1970: 500) })
        _ = store.spawn(id: "pet-e", name: "Echo", initialState: .coding)

        let ended = store.markEnded(id: "pet-e")

        XCTAssertEqual(ended?.state, .done)
        XCTAssertEqual(ended?.endedAt, Date(timeIntervalSince1970: 500))
        XCTAssertEqual(store.session(id: "pet-e")?.endedAt, Date(timeIntervalSince1970: 500))
    }

    func testMarkEndedReturnsNilForUnknownId() {
        let store = SessionStore()
        XCTAssertNil(store.markEnded(id: "nope"))
    }

    func testRespawnClearsEndedAt() {
        let store = SessionStore(dateProvider: { Date(timeIntervalSince1970: 500) })
        _ = store.spawn(id: "pet-e", name: "Echo", initialState: .coding)
        _ = store.markEnded(id: "pet-e")

        // A re-attach/re-spawn of the same id must clear the ended marker.
        _ = store.spawn(id: "pet-e", name: "Echo", initialState: .coding)

        XCTAssertNil(store.session(id: "pet-e")?.endedAt)
    }

    func testRenameUpdatesName() {
        let store = SessionStore(dateProvider: { Date(timeIntervalSince1970: 300) })
        _ = store.spawn(id: "p", name: "Old")
        XCTAssertEqual(store.rename(id: "p", name: "New")?.name, "New")
        XCTAssertNil(store.rename(id: "missing", name: "X"))
        XCTAssertEqual(store.rename(id: "p", name: "Z")?.updatedAt, Date(timeIntervalSince1970: 300))
    }

    func testUpdateToolUpdatesTool() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P", tool: "claude-code")
        XCTAssertEqual(store.updateTool(id: "p", tool: "codex")?.tool, "codex")
        XCTAssertNil(store.updateTool(id: "missing", tool: "x"))
    }

    func testUpdateScaleClampsAndSets() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P")
        XCTAssertEqual(store.updateScale(id: "p", scale: 1.3)?.scale, 1.3)
        XCTAssertEqual(store.updateScale(id: "p", scale: 9)?.scale, 1.6)   // clamped max
        XCTAssertEqual(store.updateScale(id: "p", scale: 0)?.scale, 0.7)   // clamped min
        XCTAssertNil(store.updateScale(id: "missing", scale: 1.0))
    }

    func testSetSoundSetsOverride() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P")
        XCTAssertEqual(store.setSound(id: "p", enabled: false)?.soundEnabled, false)
        XCTAssertNil(store.setSound(id: "missing", enabled: true))
    }

    func testSpawnStoresSoundOverride() {
        let store = SessionStore()

        let spawned = store.spawn(id: "p", name: "P", soundEnabled: false)

        XCTAssertEqual(spawned.soundEnabled, false)
        XCTAssertEqual(store.session(id: "p")?.soundEnabled, false)
    }
}
