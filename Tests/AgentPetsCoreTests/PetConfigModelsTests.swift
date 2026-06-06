import XCTest
@testable import AgentPetsCore

final class PetConfigModelsTests: XCTestCase {
    func testGlobalConfigDecodesPartial() throws {
        let json = #"{ "defaultAppearance": "agent-dog", "longRunningThresholdSeconds": 30 }"#.data(using: .utf8)!
        let config = try JSONDecoder().decode(AgentPetsConfig.self, from: json)
        XCTAssertEqual(config.defaultAppearance, "agent-dog")
        XCTAssertEqual(config.longRunningThresholdSeconds, 30)
        XCTAssertNil(config.defaultStateDepth)
        XCTAssertNil(config.sound)
        XCTAssertNil(config.rotateAppearances)
    }

    func testGlobalConfigDecodesEmptyObject() throws {
        let config = try JSONDecoder().decode(AgentPetsConfig.self, from: Data("{}".utf8))
        XCTAssertNil(config.defaultAppearance)
        XCTAssertNil(config.doneLingerSeconds)
        XCTAssertTrue(config.toolDefaults.isEmpty)
    }

    func testGlobalConfigDecodesToolDefaults() throws {
        let json = #"{ "toolDefaults": { "codex": { "appearance": "agent-dog", "stateDepth": "coarse" } } }"#.data(using: .utf8)!
        let config = try JSONDecoder().decode(AgentPetsConfig.self, from: json)
        XCTAssertEqual(config.toolDefaults["codex"]?.appearance, "agent-dog")
        XCTAssertEqual(config.toolDefaults["codex"]?.stateDepth, .coarse)
    }

    func testProjectConfigDecodesPartial() throws {
        let json = #"{ "appearance": "agent-dog", "stateDepth": "coarse" }"#.data(using: .utf8)!
        let config = try JSONDecoder().decode(ProjectPetConfig.self, from: json)
        XCTAssertEqual(config.appearance, "agent-dog")
        XCTAssertEqual(config.stateDepth, .coarse)
        XCTAssertNil(config.sound)
    }

    func testSpawnConfigEquatable() {
        let a = PetSpawnConfig(appearanceId: "agent-cat", stateDepth: .rich, soundEnabled: true, tool: .claudeCode)
        let b = PetSpawnConfig(appearanceId: "agent-cat", stateDepth: .rich, soundEnabled: true, tool: .claudeCode)
        XCTAssertEqual(a, b)
    }
}
