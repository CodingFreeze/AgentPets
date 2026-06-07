import XCTest
@testable import AgentPetsCore

final class PetConfigWriterTests: XCTestCase {
    func testWriteThenLoadRoundTrips() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("apw-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")
        let config = AgentPetsConfig(defaultAppearance: "agent-dog", defaultStateDepth: .coarse,
            sound: false, doneLingerSeconds: 30, longRunningThresholdSeconds: 20,
            toolDefaults: ["codex": PetToolDefault(appearance: "agent-dog")], rotateAppearances: true)
        try PetConfigWriter.write(config, to: url)
        let loaded = PetConfigLoader(globalConfigURL: url).loadGlobal()
        XCTAssertEqual(loaded, config)
    }
}
