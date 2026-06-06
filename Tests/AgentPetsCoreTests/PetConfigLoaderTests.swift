import XCTest
@testable import AgentPetsCore

final class PetConfigLoaderTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("agentpets-config-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempRoot)
    }

    func testMissingGlobalReturnsNil() {
        let loader = PetConfigLoader(globalConfigURL: tempRoot.appendingPathComponent("nope.json"))
        XCTAssertNil(loader.loadGlobal())
    }

    func testLoadsGlobal() throws {
        let url = tempRoot.appendingPathComponent("config.json")
        try #"{ "defaultAppearance": "agent-dog" }"#.write(to: url, atomically: true, encoding: .utf8)
        let loader = PetConfigLoader(globalConfigURL: url)
        XCTAssertEqual(loader.loadGlobal()?.defaultAppearance, "agent-dog")
    }

    func testMalformedGlobalReturnsNil() throws {
        let url = tempRoot.appendingPathComponent("config.json")
        try "{ not json".write(to: url, atomically: true, encoding: .utf8)
        let loader = PetConfigLoader(globalConfigURL: url)
        XCTAssertNil(loader.loadGlobal())
    }

    func testLoadsProjectByWalkingUp() throws {
        let nested = tempRoot.appendingPathComponent("a/b/c")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let projectFile = tempRoot.appendingPathComponent("a/.agentpets.json")
        try #"{ "appearance": "agent-dog", "stateDepth": "coarse" }"#.write(to: projectFile, atomically: true, encoding: .utf8)
        let loader = PetConfigLoader(globalConfigURL: tempRoot.appendingPathComponent("config.json"))
        let project = loader.loadProject(startingAt: nested.path)
        XCTAssertEqual(project?.appearance, "agent-dog")
        XCTAssertEqual(project?.stateDepth, .coarse)
    }

    func testProjectMissingReturnsNil() {
        let loader = PetConfigLoader(globalConfigURL: tempRoot.appendingPathComponent("config.json"))
        XCTAssertNil(loader.loadProject(startingAt: tempRoot.path))
    }
}
