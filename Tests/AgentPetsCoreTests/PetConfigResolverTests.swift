import XCTest
@testable import AgentPetsCore

final class PetConfigResolverTests: XCTestCase {
    func testBuiltinDefaultsWhenAllNil() {
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(result, PetSpawnConfig(appearanceId: "fox", stateDepth: .rich, soundEnabled: true, tool: .claudeCode))
    }

    func testToolDefaultAppearanceForCodex() {
        let result = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(result.appearanceId, "wolf")
        XCTAssertEqual(result.tool, .codex)
    }

    func testGlobalToolDefaultsOverrideToolBuiltin() {
        let global = AgentPetsConfig(toolDefaults: ["codex": PetToolDefault(appearance: "fox", stateDepth: .coarse)])
        let result = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: global)
        XCTAssertEqual(result.appearanceId, "fox")
        XCTAssertEqual(result.stateDepth, .coarse)
    }

    // A global catch-all default applies only when there is no per-tool default for the
    // resolving tool. (Precedence: override > project > toolDefault > global default > builtin.)
    func testGlobalDefaultAppliesWhenNoToolDefault() {
        let global = AgentPetsConfig(defaultAppearance: "wolf", defaultStateDepth: .coarse, sound: false)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: global)
        XCTAssertEqual(result.appearanceId, "wolf")
        XCTAssertEqual(result.stateDepth, .coarse)
        XCTAssertFalse(result.soundEnabled)
    }

    // The whole point of toolDefaults: "codex always gets its own pet" must hold even when a
    // global catch-all default is also set. Per-tool default outranks the global default.
    func testToolDefaultBeatsGlobalDefault() {
        let global = AgentPetsConfig(
            defaultAppearance: "fox",
            defaultStateDepth: .rich,
            toolDefaults: ["codex": PetToolDefault(appearance: "wolf", stateDepth: .coarse)]
        )
        let result = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: global)
        XCTAssertEqual(result.appearanceId, "wolf")
        XCTAssertEqual(result.stateDepth, .coarse)
    }

    func testProjectBeatsGlobal() {
        let global = AgentPetsConfig(defaultAppearance: "wolf")
        let project = ProjectPetConfig(appearance: "fox", stateDepth: .coarse)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: project, global: global)
        XCTAssertEqual(result.appearanceId, "fox")
        XCTAssertEqual(result.stateDepth, .coarse)
    }

    func testOverridesBeatEverything() {
        let global = AgentPetsConfig(defaultAppearance: "wolf", defaultStateDepth: .rich)
        let project = ProjectPetConfig(appearance: "wolf", stateDepth: .rich)
        let overrides = PetConfigOverrides(appearance: "fox", stateDepth: .coarse, sound: false)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: overrides, project: project, global: global)
        XCTAssertEqual(result.appearanceId, "fox")
        XCTAssertEqual(result.stateDepth, .coarse)
        XCTAssertFalse(result.soundEnabled)
    }

    func testUnknownAppearanceFallsBackToDefault() {
        let overrides = PetConfigOverrides(appearance: "rainbow-unicorn")
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: overrides, project: nil, global: nil)
        XCTAssertEqual(result.appearanceId, "fox")
    }
}
