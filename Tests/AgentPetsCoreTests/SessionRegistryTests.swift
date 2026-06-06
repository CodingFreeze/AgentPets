import XCTest
@testable import AgentPetsCore

final class SessionRegistryTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("agentpets-registry-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func testRegisterThenLookupByCwd() {
        let registry = SessionRegistry(directory: root)
        registry.register(petId: "pet-1", cwd: "/Users/me/proj")
        XCTAssertEqual(registry.petId(forCwd: "/Users/me/proj"), "pet-1")
    }

    func testLookupMissingReturnsNil() {
        let registry = SessionRegistry(directory: root)
        XCTAssertNil(registry.petId(forCwd: "/nope"))
    }

    func testUnregisterRemovesEntry() {
        let registry = SessionRegistry(directory: root)
        registry.register(petId: "pet-1", cwd: "/Users/me/proj")
        registry.unregister(cwd: "/Users/me/proj")
        XCTAssertNil(registry.petId(forCwd: "/Users/me/proj"))
    }

    func testLatestRegistrationWins() {
        let registry = SessionRegistry(directory: root)
        registry.register(petId: "old", cwd: "/p")
        registry.register(petId: "new", cwd: "/p")
        XCTAssertEqual(registry.petId(forCwd: "/p"), "new")
    }

    func testLookupNormalizesSymlinkedCwd() throws {
        // A registration written under a symlinked path must be found via its resolved
        // real path (and vice versa), so the hook driver and MCP server agree.
        let real = root.appendingPathComponent("realdir")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        let link = root.appendingPathComponent("linkdir")
        try? FileManager.default.removeItem(at: link)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

        let registry = SessionRegistry(directory: root)
        registry.register(petId: "pet-sym", cwd: link.path)
        XCTAssertEqual(registry.petId(forCwd: real.path), "pet-sym")
    }

    func testUnregisterWithMismatchedPetIdKeepsEntry() {
        // Two sessions in the same cwd: the first to end must not delete the survivor's entry.
        let registry = SessionRegistry(directory: root)
        registry.register(petId: "first", cwd: "/p")
        registry.register(petId: "second", cwd: "/p") // second now owns /p
        registry.unregister(cwd: "/p", petId: "first") // first ends; should be a no-op
        XCTAssertEqual(registry.petId(forCwd: "/p"), "second")
    }

    func testUnregisterWithMatchingPetIdRemoves() {
        let registry = SessionRegistry(directory: root)
        registry.register(petId: "only", cwd: "/p")
        registry.unregister(cwd: "/p", petId: "only")
        XCTAssertNil(registry.petId(forCwd: "/p"))
    }
}
