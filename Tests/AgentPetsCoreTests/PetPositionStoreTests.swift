import XCTest
@testable import AgentPetsCore

final class PetPositionStoreTests: XCTestCase {
    func testUpdatePositionPersistsAndFutureSpawnReloadsMatchingPetId() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        defer { try? FileManager.default.removeItem(at: url) }

        let writer = JSONPetPositionStore(fileURL: url)
        let store = SessionStore(positionStore: writer)
        _ = store.spawn(id: "runner", name: "Runner", initialState: .coding)
        _ = store.updatePosition(id: "runner", position: PetPosition(x: 123, y: 456))

        let reader = JSONPetPositionStore(fileURL: url)
        let restoredStore = SessionStore(positionStore: reader)
        let restored = restoredStore.spawn(id: "runner", name: "Runner", initialState: .coding)

        XCTAssertEqual(restored.position, PetPosition(x: 123, y: 456))
    }

    func testMissingPositionFileReturnsNil() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
        let store = JSONPetPositionStore(fileURL: url)

        XCTAssertNil(store.position(for: "missing"))
    }
}
