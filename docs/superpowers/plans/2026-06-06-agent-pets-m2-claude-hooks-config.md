# Agent Pets M2: Claude Code Hooks + Config Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make real Claude Code sessions automatically spawn and drive pets through lifecycle hooks, with a layered per-session pet config (appearance + state depth + sound).

**Architecture:** Keep the proven SwiftPM/AppKit/SwiftUI overlay app and its local HTTP API unchanged. Add pure, unit-tested logic to `AgentPetsCore` (tool identity, config resolution, hook event→state mapping, long-running detection), then thin driver/installer subcommands in the `agent-pets` CLI that read Claude Code hook JSON on stdin and call the existing API. The app gains only a small timer that bumps idle active pets to `long_running`.

**Tech Stack:** SwiftPM, Swift 5.9, AppKit, SwiftUI, XCTest, Foundation (JSONSerialization for settings.json merge), local HTTP API on `127.0.0.1:47771`.

**Spec:** `docs/superpowers/specs/2026-06-05-agent-pets-cc-integration-design.md` (this is milestone **M2**; M1 animation/sound polish is merged to `main`). M3 (Codex + MCP) is a separate gated plan: `docs/superpowers/plans/2026-06-06-agent-pets-m3-codex-mcp.md`.

---

## Scope Guard

In scope (M2): Claude Code hook driver, hook installer, layered config (global + project + explicit), tool identity model, rich/coarse state mapping, `long_running` timer, back-compat `tool` field, `run` flags.

Out of scope (deferred to M3): Codex multi-tool rich hooks, MCP `set_status`. Out of scope entirely: web/Electron, output parsing, marketplace, heavy cards/HUDs. Keep one transparent `NSPanel` per pet. Do not modify the overlay rendering (`AnimatedSpriteView`, `PetPanelManager` window behavior) except the single `LongRunningMonitor` wiring in Task 11.

## Existing Code Anchors (read before starting)

- `Sources/AgentPetsCore/Models/AgentPetState.swift` — `enum AgentPetState: String` (idle, coding, researching, waitingForUser="waiting_for_user", done, blocked, error, longRunning="long_running").
- `Sources/AgentPetsCore/Models/PetSession.swift` — `struct PetSession` with custom Codable using `decodeIfPresent` fallbacks (e.g. `appearanceId`, `colorIndex`). Follow this pattern for the new `tool` field.
- `Sources/AgentPetsCore/Models/APIModels.swift` — `SpawnPetRequest`, `UpdatePetStateRequest`, `PetsListResponse`, `APIErrorResponse`.
- `Sources/AgentPetsCore/Models/PetAppearance.swift` — `PetAppearance.defaultId = "agent-cat"`, `PetAppearance.resolved(for:)`, `PetAppearance.knownIds`.
- `Sources/AgentPetsCore/Models/RunCommandModels.swift` — `AgentPetsRunCommand.parse(_:)`, its `value(after:in:)` helper, `launchExecutablePath`/`launchArguments`.
- `Sources/AgentPetsCore/Stores/SessionStore.swift` — `final class SessionStore`; `spawn(id:name:projectPath:initialState:appearanceId:)`, `updateState(id:state:message:)`, `remove(id:)`, `session(id:)`.
- `Sources/AgentPetsCore/Support/JSONCoding.swift` — `JSONCoding.encoder` / `JSONCoding.decoder` (static computed).
- `Sources/AgentPetsCLI/main.swift` — `AgentPetsCLI` with `run(arguments:)` switch, `post`/`get`/`delete`/`value(after:in:)`/`parseState`/`escapedPathComponent` helpers, `baseURL = http://127.0.0.1:47771`.
- `Sources/AgentPets/Services/LocalStatusServer.swift` — `POST /v1/pets` decodes `SpawnPetRequest` and calls `store.spawn(...)`.
- `Sources/AgentPets/App/AppDelegate.swift` — wires `SessionStore`, `LocalStatusServer`, `PetPanelManager`; posts `.agentPetsStoreChanged`.

## File Structure

New Core files (pure, unit-tested):
- `Sources/AgentPetsCore/Models/AgentTool.swift` — agent identity + defaults.
- `Sources/AgentPetsCore/Models/StateDepth.swift` — rich/coarse enum.
- `Sources/AgentPetsCore/Models/PetConfigModels.swift` — `PetSpawnConfig`, `AgentPetsConfig`, `ProjectPetConfig`, `PetToolDefault`, `PetConfigOverrides`.
- `Sources/AgentPetsCore/Config/PetConfigResolver.swift` — pure precedence resolution.
- `Sources/AgentPetsCore/Config/PetConfigLoader.swift` — disk loading (injectable roots) of global + project config.
- `Sources/AgentPetsCore/Hooks/HookEvent.swift` — `HookEvent` (parsed stdin payload) + `HookOutcome`.
- `Sources/AgentPetsCore/Hooks/AgentStateMapper.swift` — pure `(tool,event,depth)→HookOutcome`.
- `Sources/AgentPetsCore/Hooks/HookSettingsMerger.swift` — pure settings.json install/uninstall merge.
- `Sources/AgentPetsCore/Animation/LongRunningEvaluator.swift` — pure idle→long_running detection.

New app file:
- `Sources/AgentPets/Services/LongRunningMonitor.swift` — timer wrapping `LongRunningEvaluator`.

Modified:
- `Sources/AgentPetsCore/Models/PetSession.swift` — add `tool`.
- `Sources/AgentPetsCore/Models/APIModels.swift` — `SpawnPetRequest.tool`.
- `Sources/AgentPetsCore/Stores/SessionStore.swift` — `spawn(... tool:)`.
- `Sources/AgentPetsCore/Models/RunCommandModels.swift` — `--appearance/--tool/--coarse` flags.
- `Sources/AgentPetsCLI/main.swift` — `hook`, `install-hooks`, `uninstall-hooks` subcommands; pass `tool`/`appearance` on spawn/run.
- `Sources/AgentPets/Services/LocalStatusServer.swift` — pass `tool` into `store.spawn`.
- `Sources/AgentPets/App/AppDelegate.swift` — start `LongRunningMonitor`.
- New tests under `Tests/AgentPetsCoreTests/`.

---

### Task 1: Record M2 Baseline

**Files:** Modify `docs/superpowers/agent-pets-progress-tracker.md`.

- [ ] **Step 1: Confirm clean green baseline**

Run:
```bash
git status --short --branch
swift test
./scripts/verify_runtime_assets.sh
```
Expected: on `main` (or a fresh `feature/m2-claude-hooks` branch), `swift test` exits 0 (87 tests), `runtime assets verified`. If not green, STOP.

- [ ] **Step 2: Create the work branch**

Run:
```bash
git checkout -b feature/m2-claude-hooks
```

- [ ] **Step 3: Add tracker row**

Add to the Status table in `docs/superpowers/agent-pets-progress-tracker.md`:
```markdown
| M2 Claude hooks + config | In progress | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-m2-claude-hooks-config.md`; hook driver, installer, layered config, state mapper, long_running timer. |
```

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/agent-pets-progress-tracker.md
git commit -m "docs: start M2 Claude hooks milestone"
```
(End every commit body in this plan with a blank line then `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`.)

---

### Task 2: AgentTool + StateDepth

**Files:**
- Create: `Sources/AgentPetsCore/Models/StateDepth.swift`
- Create: `Sources/AgentPetsCore/Models/AgentTool.swift`
- Create: `Tests/AgentPetsCoreTests/AgentToolTests.swift`

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/AgentToolTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class AgentToolTests: XCTestCase {
    func testRawValues() {
        XCTAssertEqual(AgentTool.claudeCode.rawValue, "claude-code")
        XCTAssertEqual(AgentTool.codex.rawValue, "codex")
    }

    func testDefaults() {
        XCTAssertEqual(AgentTool.claudeCode.defaultAppearanceId, "agent-cat")
        XCTAssertEqual(AgentTool.codex.defaultAppearanceId, "agent-dog")
        XCTAssertEqual(AgentTool.claudeCode.defaultStateDepth, .rich)
        XCTAssertEqual(AgentTool.codex.defaultStateDepth, .rich)
    }

    func testResolvedFallsBackToClaudeCode() {
        XCTAssertEqual(AgentTool.resolved(from: nil), .claudeCode)
        XCTAssertEqual(AgentTool.resolved(from: "codex"), .codex)
        XCTAssertEqual(AgentTool.resolved(from: "unknown-tool"), .claudeCode)
    }

    func testStateDepthRawValues() {
        XCTAssertEqual(StateDepth.rich.rawValue, "rich")
        XCTAssertEqual(StateDepth.coarse.rawValue, "coarse")
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter AgentToolTests`
Expected: FAIL — `AgentTool` / `StateDepth` undefined.

- [ ] **Step 3: Implement `StateDepth`**

Create `Sources/AgentPetsCore/Models/StateDepth.swift`:
```swift
import Foundation

public enum StateDepth: String, Codable, CaseIterable, Sendable {
    case rich
    case coarse
}
```

- [ ] **Step 4: Implement `AgentTool`**

Create `Sources/AgentPetsCore/Models/AgentTool.swift`:
```swift
import Foundation

public enum AgentTool: String, Codable, CaseIterable, Sendable {
    case claudeCode = "claude-code"
    case codex

    public var displayName: String {
        switch self {
        case .claudeCode: return "Claude Code"
        case .codex: return "Codex"
        }
    }

    public var defaultAppearanceId: String {
        switch self {
        case .claudeCode: return "agent-cat"
        case .codex: return "agent-dog"
        }
    }

    public var defaultStateDepth: StateDepth {
        .rich
    }

    /// Tolerant lookup: unknown or nil identifiers fall back to Claude Code.
    public static func resolved(from rawValue: String?) -> AgentTool {
        guard let rawValue, let tool = AgentTool(rawValue: rawValue) else {
            return .claudeCode
        }
        return tool
    }
}
```

- [ ] **Step 5: Run, verify pass**

Run: `swift test --filter AgentToolTests`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/AgentPetsCore/Models/StateDepth.swift Sources/AgentPetsCore/Models/AgentTool.swift Tests/AgentPetsCoreTests/AgentToolTests.swift
git commit -m "feat: add agent tool and state depth models"
```

---

### Task 3: Config Models

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetConfigModels.swift`
- Create: `Tests/AgentPetsCoreTests/PetConfigModelsTests.swift`

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/PetConfigModelsTests.swift`:
```swift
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
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter PetConfigModelsTests`
Expected: FAIL — types undefined.

- [ ] **Step 3: Implement the models**

Create `Sources/AgentPetsCore/Models/PetConfigModels.swift`:
```swift
import Foundation

/// Fully-resolved per-pet configuration produced by `PetConfigResolver`.
public struct PetSpawnConfig: Equatable, Sendable {
    public var appearanceId: String
    public var stateDepth: StateDepth
    public var soundEnabled: Bool
    public var tool: AgentTool

    public init(appearanceId: String, stateDepth: StateDepth, soundEnabled: Bool, tool: AgentTool) {
        self.appearanceId = appearanceId
        self.stateDepth = stateDepth
        self.soundEnabled = soundEnabled
        self.tool = tool
    }
}

/// Per-tool defaults inside the global config file.
public struct PetToolDefault: Codable, Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
    }
}

/// Global config file (`~/Library/Application Support/AgentPets/config.json`). All optional.
public struct AgentPetsConfig: Codable, Equatable, Sendable {
    public var defaultAppearance: String?
    public var defaultStateDepth: StateDepth?
    public var sound: Bool?
    public var doneLingerSeconds: Double?
    public var longRunningThresholdSeconds: Double?
    public var toolDefaults: [String: PetToolDefault]
    public var rotateAppearances: Bool?

    private enum CodingKeys: String, CodingKey {
        case defaultAppearance, defaultStateDepth, sound
        case doneLingerSeconds, longRunningThresholdSeconds, toolDefaults, rotateAppearances
    }

    public init(
        defaultAppearance: String? = nil,
        defaultStateDepth: StateDepth? = nil,
        sound: Bool? = nil,
        doneLingerSeconds: Double? = nil,
        longRunningThresholdSeconds: Double? = nil,
        toolDefaults: [String: PetToolDefault] = [:],
        rotateAppearances: Bool? = nil
    ) {
        self.defaultAppearance = defaultAppearance
        self.defaultStateDepth = defaultStateDepth
        self.sound = sound
        self.doneLingerSeconds = doneLingerSeconds
        self.longRunningThresholdSeconds = longRunningThresholdSeconds
        self.toolDefaults = toolDefaults
        self.rotateAppearances = rotateAppearances
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        defaultAppearance = try c.decodeIfPresent(String.self, forKey: .defaultAppearance)
        defaultStateDepth = try c.decodeIfPresent(StateDepth.self, forKey: .defaultStateDepth)
        sound = try c.decodeIfPresent(Bool.self, forKey: .sound)
        doneLingerSeconds = try c.decodeIfPresent(Double.self, forKey: .doneLingerSeconds)
        longRunningThresholdSeconds = try c.decodeIfPresent(Double.self, forKey: .longRunningThresholdSeconds)
        toolDefaults = try c.decodeIfPresent([String: PetToolDefault].self, forKey: .toolDefaults) ?? [:]
        rotateAppearances = try c.decodeIfPresent(Bool.self, forKey: .rotateAppearances)
    }
}

/// Project config file (`.agentpets.json`). All optional.
public struct ProjectPetConfig: Codable, Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?
    public var sound: Bool?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil, sound: Bool? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
        self.sound = sound
    }
}

/// Highest-precedence explicit overrides from a wrapper flag or hook env var.
public struct PetConfigOverrides: Equatable, Sendable {
    public var appearance: String?
    public var stateDepth: StateDepth?
    public var sound: Bool?

    public init(appearance: String? = nil, stateDepth: StateDepth? = nil, sound: Bool? = nil) {
        self.appearance = appearance
        self.stateDepth = stateDepth
        self.sound = sound
    }
}
```

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter PetConfigModelsTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCore/Models/PetConfigModels.swift Tests/AgentPetsCoreTests/PetConfigModelsTests.swift
git commit -m "feat: add pet config models"
```

---

### Task 4: PetConfigResolver (precedence)

**Files:**
- Create: `Sources/AgentPetsCore/Config/PetConfigResolver.swift`
- Create: `Tests/AgentPetsCoreTests/PetConfigResolverTests.swift`

Precedence (high→low) for each field: explicit override → project config → global config → tool default → builtin. Appearance resolves through `PetAppearance.resolved(for:)` so an unknown id falls back to `agent-cat`. Builtins: appearance `agent-cat`, depth `rich`, sound `true`.

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/PetConfigResolverTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class PetConfigResolverTests: XCTestCase {
    func testBuiltinDefaultsWhenAllNil() {
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(result, PetSpawnConfig(appearanceId: "agent-cat", stateDepth: .rich, soundEnabled: true, tool: .claudeCode))
    }

    func testToolDefaultAppearanceForCodex() {
        let result = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(result.appearanceId, "agent-dog")
        XCTAssertEqual(result.tool, .codex)
    }

    func testGlobalToolDefaultsOverrideToolBuiltin() {
        let global = AgentPetsConfig(toolDefaults: ["codex": PetToolDefault(appearance: "agent-cat", stateDepth: .coarse)])
        let result = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: global)
        XCTAssertEqual(result.appearanceId, "agent-cat")
        XCTAssertEqual(result.stateDepth, .coarse)
    }

    func testGlobalDefaultsBeatToolDefaults() {
        let global = AgentPetsConfig(defaultAppearance: "agent-dog", defaultStateDepth: .coarse, sound: false)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: global)
        XCTAssertEqual(result.appearanceId, "agent-dog")
        XCTAssertEqual(result.stateDepth, .coarse)
        XCTAssertFalse(result.soundEnabled)
    }

    func testProjectBeatsGlobal() {
        let global = AgentPetsConfig(defaultAppearance: "agent-dog")
        let project = ProjectPetConfig(appearance: "agent-cat", stateDepth: .coarse)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: project, global: global)
        XCTAssertEqual(result.appearanceId, "agent-cat")
        XCTAssertEqual(result.stateDepth, .coarse)
    }

    func testOverridesBeatEverything() {
        let global = AgentPetsConfig(defaultAppearance: "agent-dog", defaultStateDepth: .rich)
        let project = ProjectPetConfig(appearance: "agent-dog", stateDepth: .rich)
        let overrides = PetConfigOverrides(appearance: "agent-cat", stateDepth: .coarse, sound: false)
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: overrides, project: project, global: global)
        XCTAssertEqual(result.appearanceId, "agent-cat")
        XCTAssertEqual(result.stateDepth, .coarse)
        XCTAssertFalse(result.soundEnabled)
    }

    func testUnknownAppearanceFallsBackToDefault() {
        let overrides = PetConfigOverrides(appearance: "rainbow-unicorn")
        let result = PetConfigResolver.resolve(tool: .claudeCode, overrides: overrides, project: nil, global: nil)
        XCTAssertEqual(result.appearanceId, "agent-cat")
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter PetConfigResolverTests`
Expected: FAIL — `PetConfigResolver` undefined.

- [ ] **Step 3: Implement the resolver**

Create `Sources/AgentPetsCore/Config/PetConfigResolver.swift`:
```swift
import Foundation

public enum PetConfigResolver {
    public static func resolve(
        tool: AgentTool,
        overrides: PetConfigOverrides?,
        project: ProjectPetConfig?,
        global: AgentPetsConfig?
    ) -> PetSpawnConfig {
        let toolDefault = global?.toolDefaults[tool.rawValue]

        let rawAppearance = overrides?.appearance
            ?? project?.appearance
            ?? global?.defaultAppearance
            ?? toolDefault?.appearance
            ?? tool.defaultAppearanceId

        let stateDepth = overrides?.stateDepth
            ?? project?.stateDepth
            ?? global?.defaultStateDepth
            ?? toolDefault?.stateDepth
            ?? tool.defaultStateDepth

        let soundEnabled = overrides?.sound
            ?? project?.sound
            ?? global?.sound
            ?? true

        return PetSpawnConfig(
            appearanceId: PetAppearance.resolved(for: rawAppearance),
            stateDepth: stateDepth,
            soundEnabled: soundEnabled,
            tool: tool
        )
    }
}
```

Note: global `defaultAppearance` intentionally outranks per-tool `toolDefault.appearance` (a user who sets a single global appearance means it); per-tool defaults fill in only when no global default is set. This matches the test `testGlobalDefaultsBeatToolDefaults`.

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter PetConfigResolverTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCore/Config/PetConfigResolver.swift Tests/AgentPetsCoreTests/PetConfigResolverTests.swift
git commit -m "feat: add layered pet config resolver"
```

---

### Task 5: PetConfigLoader (disk)

**Files:**
- Create: `Sources/AgentPetsCore/Config/PetConfigLoader.swift`
- Create: `Tests/AgentPetsCoreTests/PetConfigLoaderTests.swift`

Loads global config from an injectable path and project config by walking up from a start directory to the git root (or filesystem root) looking for `.agentpets.json`. Missing files → nil. Malformed JSON → nil (never throws), so a broken config never breaks a session.

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/PetConfigLoaderTests.swift`:
```swift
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
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter PetConfigLoaderTests`
Expected: FAIL — `PetConfigLoader` undefined.

- [ ] **Step 3: Implement the loader**

Create `Sources/AgentPetsCore/Config/PetConfigLoader.swift`:
```swift
import Foundation

public struct PetConfigLoader {
    public let globalConfigURL: URL
    private let fileManager: FileManager

    public init(globalConfigURL: URL, fileManager: FileManager = .default) {
        self.globalConfigURL = globalConfigURL
        self.fileManager = fileManager
    }

    /// Default global location: ~/Library/Application Support/AgentPets/config.json
    public static func applicationSupportLoader() -> PetConfigLoader {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let url = base.appendingPathComponent("AgentPets/config.json")
        return PetConfigLoader(globalConfigURL: url)
    }

    public func loadGlobal() -> AgentPetsConfig? {
        decode(AgentPetsConfig.self, at: globalConfigURL)
    }

    public func loadProject(startingAt startPath: String) -> ProjectPetConfig? {
        var directory = URL(fileURLWithPath: startPath).standardizedFileURL
        while true {
            let candidate = directory.appendingPathComponent(".agentpets.json")
            if fileManager.fileExists(atPath: candidate.path),
               let config = decode(ProjectPetConfig.self, at: candidate) {
                return config
            }
            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { return nil } // reached filesystem root
            directory = parent
        }
    }

    private func decode<T: Decodable>(_ type: T.Type, at url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
```

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter PetConfigLoaderTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCore/Config/PetConfigLoader.swift Tests/AgentPetsCoreTests/PetConfigLoaderTests.swift
git commit -m "feat: add pet config loader"
```

---

### Task 6: HookEvent + AgentStateMapper

**Files:**
- Create: `Sources/AgentPetsCore/Hooks/HookEvent.swift`
- Create: `Sources/AgentPetsCore/Hooks/AgentStateMapper.swift`
- Create: `Tests/AgentPetsCoreTests/AgentStateMapperTests.swift`

`HookEvent` is the parsed Claude Code hook stdin payload (only the fields we use). `HookOutcome` is the driver action. The mapper is pure.

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/AgentStateMapperTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class AgentStateMapperTests: XCTestCase {
    private func event(_ name: String, tool: String? = nil, success: Bool? = nil) -> HookEvent {
        HookEvent(eventName: name, sessionId: "s1", cwd: "/tmp/proj", toolName: tool, success: success)
    }

    func testSessionStartSpawnsCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("SessionStart"), depth: .rich), .spawn(.coding))
    }

    func testUserPromptSubmitCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("UserPromptSubmit"), depth: .rich), .setState(.coding))
    }

    func testEditingToolsCode() {
        for tool in ["Edit", "Write", "MultiEdit", "NotebookEdit", "Bash"] {
            XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: tool), depth: .rich), .setState(.coding), tool)
        }
    }

    func testResearchToolsResearching() {
        for tool in ["Read", "Grep", "Glob", "WebSearch", "WebFetch", "Task"] {
            XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: tool), depth: .rich), .setState(.researching), tool)
        }
    }

    func testUnknownToolDefaultsCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: "MysteryTool"), depth: .rich), .setState(.coding))
    }

    func testPostToolUseFailureBlocked() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: false), depth: .rich), .setState(.blocked))
    }

    func testPostToolUseSuccessIgnored() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: true), depth: .rich), .ignore)
    }

    func testNotificationWaiting() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Notification"), depth: .rich), .setState(.waitingForUser))
    }

    func testStopDone() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Stop"), depth: .rich), .setState(.done))
    }

    func testSessionEndRemoves() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("SessionEnd"), depth: .rich), .remove)
    }

    func testUnknownEventIgnored() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreCompact"), depth: .rich), .ignore)
    }

    func testCoarseCollapsesResearchingToCoding() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PreToolUse", tool: "Grep"), depth: .coarse), .setState(.coding))
    }

    func testCoarseKeepsWaitingDoneBlocked() {
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Notification"), depth: .coarse), .setState(.waitingForUser))
        XCTAssertEqual(AgentStateMapper.outcome(for: event("Stop"), depth: .coarse), .setState(.done))
        XCTAssertEqual(AgentStateMapper.outcome(for: event("PostToolUse", tool: "Bash", success: false), depth: .coarse), .setState(.blocked))
    }

    func testParseFromJSON() throws {
        let json = #"{ "hook_event_name": "PreToolUse", "session_id": "abc", "cwd": "/x", "tool_name": "Edit" }"#.data(using: .utf8)!
        let event = try XCTUnwrap(HookEvent(json: json))
        XCTAssertEqual(event.eventName, "PreToolUse")
        XCTAssertEqual(event.sessionId, "abc")
        XCTAssertEqual(event.cwd, "/x")
        XCTAssertEqual(event.toolName, "Edit")
    }

    func testParseDetectsToolError() throws {
        let json = #"{ "hook_event_name": "PostToolUse", "session_id": "abc", "tool_name": "Bash", "tool_response": { "is_error": true } }"#.data(using: .utf8)!
        let event = try XCTUnwrap(HookEvent(json: json))
        XCTAssertEqual(event.success, false)
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter AgentStateMapperTests`
Expected: FAIL — `HookEvent`/`AgentStateMapper`/`HookOutcome` undefined.

- [ ] **Step 3: Implement `HookEvent` + `HookOutcome`**

Create `Sources/AgentPetsCore/Hooks/HookEvent.swift`:
```swift
import Foundation

/// Action the hook driver should take, derived from a Claude Code hook event.
public enum HookOutcome: Equatable, Sendable {
    case spawn(AgentPetState)
    case setState(AgentPetState)
    case remove
    case ignore
}

/// Minimal parse of a Claude Code hook stdin payload — only the fields we use.
public struct HookEvent: Equatable, Sendable {
    public var eventName: String
    public var sessionId: String?
    public var cwd: String?
    public var toolName: String?
    /// nil unless the event carries success/failure info (PostToolUse). false == tool errored.
    public var success: Bool?

    public init(eventName: String, sessionId: String?, cwd: String?, toolName: String?, success: Bool?) {
        self.eventName = eventName
        self.sessionId = sessionId
        self.cwd = cwd
        self.toolName = toolName
        self.success = success
    }

    /// Parse from raw hook JSON. Returns nil only if there is no usable event name.
    public init?(json: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            return nil
        }
        guard let eventName = object["hook_event_name"] as? String, !eventName.isEmpty else {
            return nil
        }
        self.eventName = eventName
        self.sessionId = object["session_id"] as? String
        self.cwd = object["cwd"] as? String
        self.toolName = object["tool_name"] as? String

        // Detect a failed tool from tool_response.{is_error|error}.
        if eventName == "PostToolUse" {
            if let response = object["tool_response"] as? [String: Any] {
                if let isError = response["is_error"] as? Bool {
                    self.success = !isError
                } else if response["error"] != nil {
                    self.success = false
                } else {
                    self.success = true
                }
            } else {
                self.success = true
            }
        } else {
            self.success = nil
        }
    }
}
```

- [ ] **Step 4: Implement `AgentStateMapper`**

Create `Sources/AgentPetsCore/Hooks/AgentStateMapper.swift`:
```swift
import Foundation

public enum AgentStateMapper {
    private static let editingTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit", "Bash"]
    private static let researchTools: Set<String> = ["Read", "Grep", "Glob", "WebSearch", "WebFetch", "Task"]

    public static func outcome(for event: HookEvent, depth: StateDepth) -> HookOutcome {
        let rich = richOutcome(for: event)
        guard depth == .coarse else { return rich }
        return collapse(rich)
    }

    private static func richOutcome(for event: HookEvent) -> HookOutcome {
        switch event.eventName {
        case "SessionStart":
            return .spawn(.coding)
        case "UserPromptSubmit":
            return .setState(.coding)
        case "PreToolUse":
            if let tool = event.toolName, researchTools.contains(tool) {
                return .setState(.researching)
            }
            return .setState(.coding) // editing tools + unknown tools
        case "PostToolUse":
            return event.success == false ? .setState(.blocked) : .ignore
        case "Notification":
            return .setState(.waitingForUser)
        case "Stop":
            return .setState(.done)
        case "SessionEnd":
            return .remove
        default:
            return .ignore
        }
    }

    /// Coarse mode drops only the coding/researching distinction.
    private static func collapse(_ outcome: HookOutcome) -> HookOutcome {
        switch outcome {
        case .spawn(.researching): return .spawn(.coding)
        case .setState(.researching): return .setState(.coding)
        default: return outcome
        }
    }
}
```

- [ ] **Step 5: Run, verify pass**

Run: `swift test --filter AgentStateMapperTests`
Expected: PASS.

- [ ] **Step 6: Commit**

```bash
git add Sources/AgentPetsCore/Hooks/HookEvent.swift Sources/AgentPetsCore/Hooks/AgentStateMapper.swift Tests/AgentPetsCoreTests/AgentStateMapperTests.swift
git commit -m "feat: add hook event parser and state mapper"
```

---

### Task 7: HookSettingsMerger (install/uninstall)

**Files:**
- Create: `Sources/AgentPetsCore/Hooks/HookSettingsMerger.swift`
- Create: `Tests/AgentPetsCoreTests/HookSettingsMergerTests.swift`

Pure merge over a `[String: Any]` settings dictionary (matching Claude Code's `settings.json` `hooks` schema). Installs one command per event; preserves existing user hooks; idempotent; uninstall removes only entries whose command equals our marker command.

Claude Code hooks schema reminder:
```json
{ "hooks": { "Stop": [ { "hooks": [ { "type": "command", "command": "<cmd>" } ] } ] } }
```

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/HookSettingsMergerTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class HookSettingsMergerTests: XCTestCase {
    let command = "agent-pets hook"

    private func commands(_ settings: [String: Any], event: String) -> [String] {
        guard let hooks = settings["hooks"] as? [String: Any],
              let entries = hooks[event] as? [[String: Any]] else { return [] }
        return entries.flatMap { entry -> [String] in
            (entry["hooks"] as? [[String: Any]])?.compactMap { $0["command"] as? String } ?? []
        }
    }

    func testInstallAddsAllEvents() {
        let result = HookSettingsMerger.install(into: [:], command: command)
        for event in HookSettingsMerger.installedEvents {
            XCTAssertTrue(commands(result, event: event).contains(command), event)
        }
    }

    func testInstallPreservesExistingHooks() {
        let existing: [String: Any] = [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "echo user-hook"]]]]]
        ]
        let result = HookSettingsMerger.install(into: existing, command: command)
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains("echo user-hook"))
        XCTAssertTrue(stop.contains(command))
    }

    func testInstallIsIdempotent() {
        let once = HookSettingsMerger.install(into: [:], command: command)
        let twice = HookSettingsMerger.install(into: once, command: command)
        for event in HookSettingsMerger.installedEvents {
            XCTAssertEqual(commands(twice, event: event).filter { $0 == command }.count, 1, event)
        }
    }

    func testUninstallRemovesOnlyOurCommand() {
        let installed = HookSettingsMerger.install(into: [
            "hooks": ["Stop": [["hooks": [["type": "command", "command": "echo user-hook"]]]]]
        ], command: command)
        let result = HookSettingsMerger.uninstall(from: installed, command: command)
        let stop = commands(result, event: "Stop")
        XCTAssertTrue(stop.contains("echo user-hook"))
        XCTAssertFalse(stop.contains(command))
        // Events that only had our hook should be gone entirely.
        XCTAssertTrue(commands(result, event: "Notification").isEmpty)
    }

    func testUninstallPreservesUnrelatedTopLevelKeys() {
        var settings = HookSettingsMerger.install(into: ["model": "opus"], command: command)
        settings = HookSettingsMerger.uninstall(from: settings, command: command)
        XCTAssertEqual(settings["model"] as? String, "opus")
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter HookSettingsMergerTests`
Expected: FAIL — `HookSettingsMerger` undefined.

- [ ] **Step 3: Implement the merger**

Create `Sources/AgentPetsCore/Hooks/HookSettingsMerger.swift`:
```swift
import Foundation

public enum HookSettingsMerger {
    public static let installedEvents = [
        "SessionStart", "UserPromptSubmit", "PreToolUse",
        "PostToolUse", "Notification", "Stop", "SessionEnd"
    ]

    public static func install(into settings: [String: Any], command: String) -> [String: Any] {
        var settings = settings
        var hooks = settings["hooks"] as? [String: Any] ?? [:]

        for event in installedEvents {
            var entries = hooks[event] as? [[String: Any]] ?? []
            if !containsCommand(entries, command: command) {
                entries.append(["hooks": [["type": "command", "command": command]]])
            }
            hooks[event] = entries
        }

        settings["hooks"] = hooks
        return settings
    }

    public static func uninstall(from settings: [String: Any], command: String) -> [String: Any] {
        var settings = settings
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }

        for event in installedEvents {
            guard var entries = hooks[event] as? [[String: Any]] else { continue }
            entries = entries.compactMap { entry -> [String: Any]? in
                guard var inner = entry["hooks"] as? [[String: Any]] else { return entry }
                inner.removeAll { ($0["command"] as? String) == command }
                if inner.isEmpty { return nil } // drop now-empty matcher entries
                var entry = entry
                entry["hooks"] = inner
                return entry
            }
            if entries.isEmpty {
                hooks.removeValue(forKey: event)
            } else {
                hooks[event] = entries
            }
        }

        if hooks.isEmpty {
            settings.removeValue(forKey: "hooks")
        } else {
            settings["hooks"] = hooks
        }
        return settings
    }

    private static func containsCommand(_ entries: [[String: Any]], command: String) -> Bool {
        entries.contains { entry in
            (entry["hooks"] as? [[String: Any]])?.contains { ($0["command"] as? String) == command } ?? false
        }
    }
}
```

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter HookSettingsMergerTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCore/Hooks/HookSettingsMerger.swift Tests/AgentPetsCoreTests/HookSettingsMergerTests.swift
git commit -m "feat: add hook settings merger"
```

---

### Task 8: LongRunningEvaluator

**Files:**
- Create: `Sources/AgentPetsCore/Animation/LongRunningEvaluator.swift`
- Create: `Tests/AgentPetsCoreTests/LongRunningEvaluatorTests.swift`

Pure: given sessions, `now`, and a threshold, return ids of pets currently in an active state (`coding`/`researching`) whose `updatedAt` is older than the threshold and that are not already `long_running`.

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/LongRunningEvaluatorTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class LongRunningEvaluatorTests: XCTestCase {
    private func session(_ id: String, _ state: AgentPetState, updatedSecondsAgo: Double, now: Date) -> PetSession {
        PetSession(id: id, name: id, state: state, updatedAt: now.addingTimeInterval(-updatedSecondsAgo))
    }

    func testBumpsStaleActivePets() {
        let now = Date()
        let sessions = [
            session("a", .coding, updatedSecondsAgo: 60, now: now),
            session("b", .researching, updatedSecondsAgo: 10, now: now),
            session("c", .done, updatedSecondsAgo: 600, now: now),
            session("d", .longRunning, updatedSecondsAgo: 600, now: now)
        ]
        let result = LongRunningEvaluator.staleActiveIds(sessions: sessions, now: now, thresholdSeconds: 45)
        XCTAssertEqual(result, ["a"])
    }

    func testEmptyWhenNoneStale() {
        let now = Date()
        let sessions = [session("a", .coding, updatedSecondsAgo: 5, now: now)]
        XCTAssertTrue(LongRunningEvaluator.staleActiveIds(sessions: sessions, now: now, thresholdSeconds: 45).isEmpty)
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter LongRunningEvaluatorTests`
Expected: FAIL — `LongRunningEvaluator` undefined.

- [ ] **Step 3: Implement**

Create `Sources/AgentPetsCore/Animation/LongRunningEvaluator.swift`:
```swift
import Foundation

public enum LongRunningEvaluator {
    public static let activeStates: Set<AgentPetState> = [.coding, .researching]

    public static func staleActiveIds(
        sessions: [PetSession],
        now: Date,
        thresholdSeconds: Double
    ) -> [String] {
        sessions
            .filter { activeStates.contains($0.state) }
            .filter { now.timeIntervalSince($0.updatedAt) >= thresholdSeconds }
            .map(\.id)
    }
}
```

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter LongRunningEvaluatorTests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCore/Animation/LongRunningEvaluator.swift Tests/AgentPetsCoreTests/LongRunningEvaluatorTests.swift
git commit -m "feat: add long running evaluator"
```

---

### Task 9: Add `tool` to PetSession / SpawnPetRequest / SessionStore

**Files:**
- Modify: `Sources/AgentPetsCore/Models/PetSession.swift`
- Modify: `Sources/AgentPetsCore/Models/APIModels.swift`
- Modify: `Sources/AgentPetsCore/Stores/SessionStore.swift`
- Modify: `Sources/AgentPets/Services/LocalStatusServer.swift`
- Create: `Tests/AgentPetsCoreTests/PetSessionToolTests.swift`

`tool` is back-compat: stored sessions without it decode as `claude-code`.

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/PetSessionToolTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class PetSessionToolTests: XCTestCase {
    func testDefaultToolIsClaudeCode() {
        let session = PetSession(id: "a", name: "A")
        XCTAssertEqual(session.tool, "claude-code")
    }

    func testDecodesLegacySessionWithoutTool() throws {
        let json = #"{ "id": "a", "name": "A", "state": "idle", "createdAt": "2026-01-01T00:00:00.000000000Z", "updatedAt": "2026-01-01T00:00:00.000000000Z", "colorIndex": 0, "appearanceId": "agent-cat" }"#.data(using: .utf8)!
        let session = try JSONCoding.decoder.decode(PetSession.self, from: json)
        XCTAssertEqual(session.tool, "claude-code")
    }

    func testRoundTripsTool() throws {
        let session = PetSession(id: "a", name: "A", tool: "codex")
        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)
        XCTAssertEqual(decoded.tool, "codex")
    }

    func testSpawnRequestDecodesTool() throws {
        let json = #"{ "name": "A", "tool": "codex" }"#.data(using: .utf8)!
        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)
        XCTAssertEqual(request.tool, "codex")
    }

    func testStoreSpawnStoresTool() {
        let store = SessionStore()
        let session = store.spawn(id: "a", name: "A", tool: "codex")
        XCTAssertEqual(session.tool, "codex")
        XCTAssertEqual(store.session(id: "a")?.tool, "codex")
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter PetSessionToolTests`
Expected: FAIL — no `tool` member.

- [ ] **Step 3: Add `tool` to `PetSession`**

In `Sources/AgentPetsCore/Models/PetSession.swift`:
- Add `case tool` to the `CodingKeys` enum.
- Add stored property: `public var tool: String` (place after `appearanceId`).
- Add `tool: String = AgentTool.claudeCode.rawValue` as the last parameter of the memberwise `init`, and `self.tool = tool` in its body.
- In `init(from:)` add: `tool = try container.decodeIfPresent(String.self, forKey: .tool) ?? AgentTool.claudeCode.rawValue`.
- In `encode(to:)` add: `try container.encode(tool, forKey: .tool)`.
- In the `==` operator add `&& lhs.tool == rhs.tool`.

- [ ] **Step 4: Add `tool` to `SpawnPetRequest`**

In `Sources/AgentPetsCore/Models/APIModels.swift`, add to `SpawnPetRequest`:
- `public var tool: String?` (after `appearanceId`).
- Add `tool: String? = nil` as the last init parameter and `self.tool = tool` in the body.
(`SpawnPetRequest` uses the synthesized `Codable`, so `tool` being optional makes it decode-if-present automatically.)

- [ ] **Step 5: Thread `tool` through `SessionStore.spawn`**

In `Sources/AgentPetsCore/Stores/SessionStore.swift`, update `spawn` to accept and store the tool:
```swift
@discardableResult
public func spawn(
    id: String = UUID().uuidString,
    name: String,
    projectPath: String? = nil,
    initialState: AgentPetState = .idle,
    appearanceId: String = PetAppearance.defaultId,
    tool: String = AgentTool.claudeCode.rawValue
) -> PetSession {
    let now = dateProvider()
    let session = PetSession(
        id: id,
        name: name,
        projectPath: projectPath,
        state: initialState,
        createdAt: sessionsById[id]?.createdAt ?? now,
        updatedAt: now,
        lastMessage: nil,
        colorIndex: colorIndex(for: id),
        position: sessionsById[id]?.position ?? positionStore?.position(for: id),
        appearanceId: appearanceId,
        tool: tool
    )
    sessionsById[id] = session
    return session
}
```

- [ ] **Step 6: Pass `tool` from the server spawn route**

In `Sources/AgentPets/Services/LocalStatusServer.swift`, in the `POST /v1/pets` case, add `tool: body.tool ?? AgentTool.claudeCode.rawValue` to the `store.spawn(...)` call.

- [ ] **Step 7: Run targeted + full suite**

Run:
```bash
swift test --filter PetSessionToolTests
swift test
```
Expected: targeted PASS; full suite green (existing `PetSession`/`SessionStore`/API tests still pass — the new field is additive with a default).

- [ ] **Step 8: Commit**

```bash
git add Sources/AgentPetsCore/Models/PetSession.swift Sources/AgentPetsCore/Models/APIModels.swift Sources/AgentPetsCore/Stores/SessionStore.swift Sources/AgentPets/Services/LocalStatusServer.swift Tests/AgentPetsCoreTests/PetSessionToolTests.swift
git commit -m "feat: add agent tool tag to sessions"
```

---

### Task 10: Hook driver CLI (`agent-pets hook`)

**Files:**
- Modify: `Sources/AgentPetsCLI/main.swift`

Reads hook JSON on stdin, parses a `HookEvent`, resolves config (loader + resolver), maps an outcome, and calls the existing API. Always exits 0. Never blocks the host session: short request timeout, silent no-op when the API is unreachable.

- [ ] **Step 1: Add the `hook` case to the command switch**

In `AgentPetsCLI.run(arguments:)`, add to the `switch command`:
```swift
case "hook":
    await runHook(Array(arguments.dropFirst()))
    return 0
```

- [ ] **Step 2: Implement `runHook`**

Add this method to `AgentPetsCLI`:
```swift
/// Drives a pet from a Claude Code hook event on stdin. Never throws or exits non-zero:
/// a pet failure must never break the host session.
private func runHook(_ args: [String]) async {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    guard let event = HookEvent(json: data), let sessionId = event.sessionId else {
        return
    }

    let loader = PetConfigLoader.applicationSupportLoader()
    let global = loader.loadGlobal()
    let project = event.cwd.flatMap { loader.loadProject(startingAt: $0) }
    let tool = AgentTool.resolved(from: ProcessInfo.processInfo.environment["AGENTPETS_TOOL"])
    let overrides = environmentOverrides()
    let config = PetConfigResolver.resolve(tool: tool, overrides: overrides, project: project, global: global)

    switch AgentStateMapper.outcome(for: event, depth: config.stateDepth) {
    case .spawn(let state):
        let name = event.cwd.map { ($0 as NSString).lastPathComponent } ?? "Agent"
        let request = SpawnPetRequest(
            id: sessionId, name: name, projectPath: event.cwd,
            state: state, appearanceId: config.appearanceId, tool: config.tool.rawValue
        )
        _ = try? await postQuietly(path: "/v1/pets", body: request)
    case .setState(let state):
        guard let id = try? escapedPathComponent(sessionId) else { return }
        _ = try? await postQuietly(path: "/v1/pets/\(id)/state", body: UpdatePetStateRequest(state: state, message: event.toolName))
    case .remove:
        guard let id = try? escapedPathComponent(sessionId) else { return }
        try? await deleteQuietly(path: "/v1/pets/\(id)")
    case .ignore:
        break
    }
}

private func environmentOverrides() -> PetConfigOverrides? {
    let env = ProcessInfo.processInfo.environment
    let appearance = env["AGENTPETS_APPEARANCE"]
    let depth = env["AGENTPETS_STATE_DEPTH"].flatMap(StateDepth.init(rawValue:))
    let sound = env["AGENTPETS_SOUND"].map { $0 == "1" || $0.lowercased() == "true" }
    if appearance == nil && depth == nil && sound == nil { return nil }
    return PetConfigOverrides(appearance: appearance, stateDepth: depth, sound: sound)
}

/// POST with a short timeout that swallows connection failures (app not running).
private func postQuietly<T: Encodable>(path: String, body: T) async throws {
    var request = URLRequest(url: url(path: path), timeoutInterval: 1.5)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try JSONCoding.encoder.encode(body)
    _ = try? await URLSession.shared.data(for: request)
}

private func deleteQuietly(path: String) async throws {
    var request = URLRequest(url: url(path: path), timeoutInterval: 1.5)
    request.httpMethod = "DELETE"
    _ = try? await URLSession.shared.data(for: request)
}
```

- [ ] **Step 3: Add `hook` to the usage string**

In `AgentPetsCLI.usage`, add a line:
```
  agent-pets hook                       (reads a Claude Code hook event as JSON on stdin)
```

- [ ] **Step 4: Build + manual smoke**

Run:
```bash
swift build
./script/build_and_run.sh --verify
printf '{"hook_event_name":"SessionStart","session_id":"hook-smoke","cwd":"/tmp/myproj"}' | .build/debug/agent-pets hook
.build/debug/agent-pets list
printf '{"hook_event_name":"Stop","session_id":"hook-smoke"}' | .build/debug/agent-pets hook
.build/debug/agent-pets list
printf '{"hook_event_name":"SessionEnd","session_id":"hook-smoke"}' | .build/debug/agent-pets hook
.build/debug/agent-pets list
pkill -x AgentPets || true
```
Expected: after SessionStart, `list` shows `hook-smoke coding myproj`; after Stop, `hook-smoke done myproj`; after SessionEnd, `hook-smoke` is gone. Also verify the no-app case is silent: `pkill -x AgentPets; printf '{"hook_event_name":"Stop","session_id":"x"}' | .build/debug/agent-pets hook; echo "exit=$?"` → prints `exit=0` and no error.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCLI/main.swift
git commit -m "feat: add Claude Code hook driver to CLI"
```

---

### Task 11: Hook installer CLI (`install-hooks` / `uninstall-hooks`)

**Files:**
- Modify: `Sources/AgentPetsCLI/main.swift`

Wraps `HookSettingsMerger` over an on-disk `settings.json` using `JSONSerialization` (preserves arbitrary user keys/formatting-agnostic). Supports `--project` (writes `.claude/settings.json` under cwd) and `--dry-run`. Backs up the original before writing.

- [ ] **Step 1: Add the cases to the command switch**

In `AgentPetsCLI.run(arguments:)`:
```swift
case "install-hooks":
    try installHooks(Array(arguments.dropFirst()), install: true)
case "uninstall-hooks":
    try installHooks(Array(arguments.dropFirst()), install: false)
```

- [ ] **Step 2: Implement the installer**

Add to `AgentPetsCLI`:
```swift
private func installHooks(_ args: [String], install: Bool) throws {
    let useProject = args.contains("--project")
    let dryRun = args.contains("--dry-run")
    let settingsURL = useProject
        ? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".claude/settings.json")
        : URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/settings.json")

    let command = hookInstallCommand()
    var settings: [String: Any] = [:]
    if let data = try? Data(contentsOf: settingsURL),
       let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
        settings = object
    }

    let updated = install
        ? HookSettingsMerger.install(into: settings, command: command)
        : HookSettingsMerger.uninstall(from: settings, command: command)

    let output = try JSONSerialization.data(withJSONObject: updated, options: [.prettyPrinted, .sortedKeys])

    if dryRun {
        FileHandle.standardOutput.write(output)
        print("\n(dry run — \(settingsURL.path) not modified)")
        return
    }

    try FileManager.default.createDirectory(
        at: settingsURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    if FileManager.default.fileExists(atPath: settingsURL.path) {
        let backup = settingsURL.appendingPathExtension("agentpets.bak")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: settingsURL, to: backup)
    }
    try output.write(to: settingsURL, options: .atomic)
    print("\(install ? "installed" : "uninstalled") AgentPets hooks in \(settingsURL.path)")
}

/// The command Claude Code will run for each hook event. Uses the resolved CLI path so
/// it works regardless of the user's PATH.
private func hookInstallCommand() -> String {
    let executable = ProcessInfo.processInfo.arguments.first ?? "agent-pets"
    let resolved = URL(fileURLWithPath: executable).standardizedFileURL.path
    return "\(resolved) hook"
}
```

- [ ] **Step 3: Add to usage string**

In `AgentPetsCLI.usage`, add:
```
  agent-pets install-hooks [--project] [--dry-run]
  agent-pets uninstall-hooks [--project] [--dry-run]
```

- [ ] **Step 4: Build + manual smoke against a throwaway HOME**

Run:
```bash
swift build
TMPHOME="$(mktemp -d)"
HOME="$TMPHOME" .build/debug/agent-pets install-hooks
/usr/bin/python3 -c "import json;d=json.load(open('$TMPHOME/.claude/settings.json'));print(sorted(d['hooks'].keys()))"
HOME="$TMPHOME" .build/debug/agent-pets install-hooks   # idempotent
/usr/bin/python3 -c "import json;d=json.load(open('$TMPHOME/.claude/settings.json'));print([len(v) for v in d['hooks'].values()])"
HOME="$TMPHOME" .build/debug/agent-pets uninstall-hooks
/usr/bin/python3 -c "import json;d=json.load(open('$TMPHOME/.claude/settings.json'));print('hooks' in d)"
rm -rf "$TMPHOME"
```
Expected: after install, all 7 event keys present; idempotent re-run keeps each event entry-count at 1; after uninstall, `hooks` key removed (prints `False`). A `.agentpets.bak` backup exists after the second install.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPetsCLI/main.swift
git commit -m "feat: add hook installer to CLI"
```

---

### Task 12: `run` flags + LongRunningMonitor wiring

**Files:**
- Modify: `Sources/AgentPetsCore/Models/RunCommandModels.swift`
- Modify: `Sources/AgentPetsCLI/main.swift`
- Create: `Sources/AgentPets/Services/LongRunningMonitor.swift`
- Modify: `Sources/AgentPets/App/AppDelegate.swift`
- Modify: `Tests/AgentPetsCoreTests/RunCommandTests.swift`

- [ ] **Step 1: Write failing tests for the new run flags**

Add to `Tests/AgentPetsCoreTests/RunCommandTests.swift`:
```swift
func testParsesAppearanceToolAndCoarseFlags() throws {
    let command = try AgentPetsRunCommand.parse(
        ["--name", "Run", "--appearance", "agent-dog", "--tool", "codex", "--coarse", "--", "echo", "hi"])
    XCTAssertEqual(command.appearanceId, "agent-dog")
    XCTAssertEqual(command.tool, "codex")
    XCTAssertTrue(command.coarse)
}

func testRunFlagsDefaultToNil() throws {
    let command = try AgentPetsRunCommand.parse(["--name", "Run", "--", "echo", "hi"])
    XCTAssertNil(command.appearanceId)
    XCTAssertNil(command.tool)
    XCTAssertFalse(command.coarse)
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter RunCommandTests`
Expected: FAIL — no `appearanceId`/`tool`/`coarse` members.

- [ ] **Step 3: Add flags to `AgentPetsRunCommand`**

In `Sources/AgentPetsCore/Models/RunCommandModels.swift`:
- Add stored properties: `public var appearanceId: String?`, `public var tool: String?`, `public var coarse: Bool`.
- Add to `init` (with defaults `appearanceId: String? = nil, tool: String? = nil, coarse: Bool = false`) and assign them.
- In `parse(_:)`, after computing `optionArguments`, set:
```swift
appearanceId: value(after: "--appearance", in: optionArguments),
tool: value(after: "--tool", in: optionArguments),
coarse: optionArguments.contains("--coarse"),
```
  (add these to the returned `AgentPetsRunCommand(...)` initializer call.)
- Update the `usage` string to: `"usage: agent-pets run [--id id] [--name name] [--project path] [--appearance id] [--tool id] [--coarse] -- <command> [args...]"`.

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter RunCommandTests`
Expected: PASS.

- [ ] **Step 5: Use the flags in the CLI `run` spawn**

In `Sources/AgentPetsCLI/main.swift`, in `runCommand`, change the `SpawnPetRequest` to pass appearance + tool:
```swift
let spawnRequest = SpawnPetRequest(
    id: command.id,
    name: command.name,
    projectPath: command.projectPath,
    state: .coding,
    appearanceId: command.appearanceId,
    tool: command.tool
)
```
(`coarse` affects only hook-driven state mapping, not the wrapper's fixed coding→done/error lifecycle, so it is parsed but not used by `run` itself — leave a one-line comment saying so.)

- [ ] **Step 6: Write failing test for the monitor's pure behavior**

The pure logic is already covered by `LongRunningEvaluatorTests` (Task 8). The `LongRunningMonitor` is a thin AppKit timer with no new pure logic, so it has no separate unit test; verify it via the build + the Step 9 smoke. (Do not add a test that only asserts `Timer` scheduling.)

- [ ] **Step 7: Implement `LongRunningMonitor`**

Create `Sources/AgentPets/Services/LongRunningMonitor.swift`:
```swift
import Foundation
import AgentPetsCore

/// Periodically promotes active pets that have gone quiet to `.longRunning`,
/// so a long task does not look frozen. Pure decision lives in `LongRunningEvaluator`.
@MainActor
final class LongRunningMonitor {
    private let store: SessionStore
    private let thresholdSeconds: Double
    private let interval: TimeInterval
    private var timer: Timer?

    init(store: SessionStore, thresholdSeconds: Double = 45, interval: TimeInterval = 10) {
        self.store = store
        self.thresholdSeconds = thresholdSeconds
        self.interval = interval
    }

    func start() {
        timer?.invalidate()
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let ids = LongRunningEvaluator.staleActiveIds(
            sessions: store.sessions, now: Date(), thresholdSeconds: thresholdSeconds)
        guard !ids.isEmpty else { return }
        for id in ids {
            _ = store.updateState(id: id, state: .longRunning, message: store.session(id: id)?.lastMessage)
        }
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }
}
```

- [ ] **Step 8: Wire the monitor into `AppDelegate`**

In `Sources/AgentPets/App/AppDelegate.swift`:
- Add a stored property: `private var longRunningMonitor: LongRunningMonitor?`.
- In `applicationDidFinishLaunching`, after the panel manager is created, add:
```swift
let longRunningMonitor = LongRunningMonitor(store: store)
longRunningMonitor.start()
self.longRunningMonitor = longRunningMonitor
```
- In `applicationWillTerminate`, add `longRunningMonitor?.stop()`.

- [ ] **Step 9: Build + smoke**

Run:
```bash
swift build
swift test
./script/build_and_run.sh --verify
.build/debug/agent-pets run --id run-smoke --name RunSmoke --appearance agent-dog --tool codex -- /bin/sh -c 'exit 0'
.build/debug/agent-pets list
.build/debug/agent-pets remove run-smoke
pkill -x AgentPets || true
```
Expected: `swift test` green; `run` spawns a dog/codex pet that ends `done`; `list` reflects it.

- [ ] **Step 10: Commit**

```bash
git add Sources/AgentPetsCore/Models/RunCommandModels.swift Sources/AgentPetsCLI/main.swift Sources/AgentPets/Services/LongRunningMonitor.swift Sources/AgentPets/App/AppDelegate.swift Tests/AgentPetsCoreTests/RunCommandTests.swift
git commit -m "feat: add run flags and long running monitor"
```

---

### Task 13: M2 End-to-End Verification + Docs

**Files:**
- Modify: `docs/superpowers/agent-pets-full-experience-verification.md`
- Modify: `docs/superpowers/agent-pets-progress-tracker.md`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Full automated queue**

Run:
```bash
git diff --check
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
```
Expected: all exit 0; `swift test` shows the original 87 plus the new M2 tests, 0 failures.

- [ ] **Step 2: End-to-end hook lifecycle smoke** (app running from Step 1)

Run:
```bash
S=hook-e2e
printf '{"hook_event_name":"SessionStart","session_id":"%s","cwd":"%s"}' "$S" "$PWD" | .build/debug/agent-pets hook
printf '{"hook_event_name":"PreToolUse","session_id":"%s","tool_name":"Grep"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: researching
printf '{"hook_event_name":"PreToolUse","session_id":"%s","tool_name":"Edit"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: coding
printf '{"hook_event_name":"Notification","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: waiting_for_user
printf '{"hook_event_name":"PostToolUse","session_id":"%s","tool_name":"Bash","tool_response":{"is_error":true}}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: blocked
printf '{"hook_event_name":"Stop","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: done
printf '{"hook_event_name":"SessionEnd","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # expect: gone
pkill -x AgentPets || true
```
Expected: each `list` shows the state in the comment. Record the actual outputs.

- [ ] **Step 3: Installer round-trip on a throwaway HOME** (repeat Task 11 Step 4) and record the result.

- [ ] **Step 4: Update docs with real results**

- Add an "## M2 Claude Hooks + Config Verification (date)" section to `agent-pets-full-experience-verification.md` with the actual command outputs from Steps 1-3.
- Flip the tracker row to `Complete`.
- Add a handoff section documenting: how to install hooks (`agent-pets install-hooks`), config file locations + example, the `AGENTPETS_APPEARANCE`/`AGENTPETS_STATE_DEPTH`/`AGENTPETS_TOOL`/`AGENTPETS_SOUND` env overrides, and that M3 (Codex + MCP) is the next gated plan.

- [ ] **Step 5: Commit**

```bash
git add docs/superpowers/agent-pets-full-experience-verification.md docs/superpowers/agent-pets-progress-tracker.md docs/superpowers/agent-pets-working-handoff.md
git commit -m "docs: verify M2 Claude hooks and config"
```

---

### Task 14: Final Review Pass

**Files:** All files changed by Tasks 2-13.

- [ ] **Step 1: Dispatch a read-only review** with this focus:
```
Review Agent Pets M2 (Claude hooks + config). Focus: config precedence correctness, hook event→state mapping (esp. PostToolUse error detection and coarse collapse), settings.json merge safety (never clobbers user hooks, idempotent, clean uninstall), hook driver resilience (always exit 0, no host-session impact, silent when app down), back-compat of the new `tool` field, and no overlay/rendering regressions. Do not edit files.
```

- [ ] **Step 2: Fix blocking findings** — for each, write/adjust a focused test first, implement the smallest fix, then re-run:
```bash
git diff --check
swift test
./script/build_and_run.sh --verify
```

- [ ] **Step 3: Leave the app runnable + provide hook smoke commands in the handoff** (the Task 13 Step 2 block).

- [ ] **Step 4: Final status**

```bash
git status --short
git log --oneline main..HEAD
```
Expected: clean tree, no stray files, all M2 commits present.

---

## Self-Review

- **Spec coverage:** Hook driver (Tasks 6, 10), installer (Tasks 7, 11), layered config global+project+explicit (Tasks 3, 4, 5, 10), tool identity + defaults (Task 2), rich/coarse mapping (Task 6), long_running app timer (Tasks 8, 12), back-compat `tool` field (Task 9), `run` flags (Task 12), mid-session attach (covered: `SessionStart` hook fires for every session; spawn is idempotent by session id). All M2 spec items map to a task.
- **Placeholder scan:** No TBD/TODO. Every code step shows complete code; every command shows expected output.
- **Type consistency:** `PetSpawnConfig`, `AgentPetsConfig`, `ProjectPetConfig`, `PetConfigOverrides`, `PetToolDefault`, `StateDepth`, `AgentTool`, `HookEvent`, `HookOutcome`, `AgentStateMapper.outcome(for:depth:)`, `PetConfigResolver.resolve(tool:overrides:project:global:)`, `PetConfigLoader.loadGlobal()/loadProject(startingAt:)`, `HookSettingsMerger.install(into:command:)/uninstall(from:command:)/installedEvents`, `LongRunningEvaluator.staleActiveIds(sessions:now:thresholdSeconds:)`, `PetSession.tool`, `SpawnPetRequest.tool`, `SessionStore.spawn(... tool:)`, `AgentPetsRunCommand.appearanceId/tool/coarse` are used consistently across tasks.
- **Out-of-scope guard:** MCP `set_status` and Codex rich hooks are explicitly deferred to the M3 plan; `coarse` is parsed by `run` but only consumed by hook-mode mapping.
