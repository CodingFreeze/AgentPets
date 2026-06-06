# Agent Pets M3: Codex Multi-Tool + MCP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Extend Agent Pets to first-class multi-tool support (Codex pets) and let agents self-declare state via an MCP `set_status` tool, building on M2's hook/config foundation.

**Architecture:** Reuse M2's pure Core (`AgentTool`, `PetConfigResolver`, `AgentStateMapper`, hook driver) and the local HTTP API unchanged. Codex gets a guaranteed coarse path through the existing `run` wrapper and a *conditional* rich-hook path behind a spike. MCP is a small new stdio executable that maps a calling session to its pet through a cwd→petId registry and POSTs to the same local API.

**Tech Stack:** SwiftPM, Swift 5.9, Foundation, XCTest, stdio JSON-RPC (MCP), local HTTP API on `127.0.0.1:47771`.

**Spec:** `docs/superpowers/specs/2026-06-05-agent-pets-cc-integration-design.md` (milestone **M3**).

---

## Hard Gate

**Do not start M3 until M2 is merged and verified.** M3 depends on M2's `AgentTool`, `PetConfigLoader`, `PetConfigResolver`, `AgentStateMapper`, `HookSettingsMerger`, the `tool` session field, and the `agent-pets hook` driver. Confirm with Task 1 before any other work.

## Honest Uncertainty (why two tasks are spikes)

Two M3 areas have unverified external assumptions and are structured as **spikes** — timeboxed investigations with explicit decision gates — rather than pre-written implementation:

1. **Codex lifecycle hooks (Task 5):** Unknown whether the Codex CLI exposes Claude-Code-style lifecycle hooks. If it does, rich Codex state mirrors Claude. If not, the wrapper coarse path (Task 2) is the shipped Codex experience.
2. **MCP session→pet mapping (Task 6):** Claude Code MCP servers are not guaranteed to receive the CC `session_id`. The spike validates the cwd-registry mapping (Task 4) before the MCP server is built (Task 7).

The wrapper coarse path and the session registry are fully knowable and are written in detail below. The spikes gate only the parts that genuinely depend on external behavior.

## Scope Guard

In scope (M3): Codex tool tagging + default appearance (mostly delivered by M2's `tool` field), Codex wrapper coarse path, cwd→petId session registry, Codex rich-hook spike + conditional impl, MCP `set_status`/`set_pet` spike + impl. Out of scope: web/Electron, output parsing, marketplace, any overlay/rendering changes beyond what M1/M2 shipped.

## File Structure

- Modify: `Sources/AgentPetsCore/Hooks/` — add `SessionRegistry.swift` (pure-ish registry model + path logic).
- Modify: `Sources/AgentPetsCLI/main.swift` — hook driver writes/removes registry entries; optional `attach` convenience.
- Create: `Sources/AgentPetsMCP/main.swift` — new executable target, the MCP stdio server.
- Modify: `Package.swift` — add the `agent-pets-mcp` executable target.
- Create tests under `Tests/AgentPetsCoreTests/`.
- Modify: docs.

---

### Task 1: M3 Gate + Baseline

**Files:** Modify `docs/superpowers/agent-pets-progress-tracker.md`.

- [ ] **Step 1: Confirm M2 is merged + green**

Run:
```bash
git checkout main && git pull 2>/dev/null || true
swift test
./scripts/verify_runtime_assets.sh
.build/debug/agent-pets --help 2>/dev/null || true
grep -q "case \"hook\"" Sources/AgentPetsCLI/main.swift && echo "M2 hook driver present"
grep -q "enum AgentTool" Sources/AgentPetsCore/Models/AgentTool.swift && echo "M2 AgentTool present"
```
Expected: tests green; "M2 hook driver present" and "M2 AgentTool present" both print. If M2 is absent, STOP — execute the M2 plan first.

- [ ] **Step 2: Branch + tracker row**

```bash
git checkout -b feature/m3-codex-mcp
```
Add to the tracker Status table:
```markdown
| M3 Codex + MCP | In progress | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-m3-codex-mcp.md`; Codex wrapper coarse, session registry, Codex-hook spike, MCP set_status. |
```

- [ ] **Step 3: Commit**

```bash
git add docs/superpowers/agent-pets-progress-tracker.md
git commit -m "docs: start M3 Codex and MCP milestone"
```
(End every commit body with a blank line then `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`.)

---

### Task 2: Codex Wrapper Coarse Path (verify + document)

The `run` wrapper already spawns a pet, runs the child, and maps exit code → `done`/`error` (M1/M2). With M2's `--tool`/`--appearance` flags, `agent-pets run --tool codex -- codex …` already produces a coarse Codex pet. This task verifies and documents that guaranteed path — no new code unless the smoke fails.

**Files:** Modify `docs/superpowers/agent-pets-working-handoff.md`.

- [ ] **Step 1: Smoke the Codex coarse path**

Run:
```bash
swift build
./script/build_and_run.sh --verify
.build/debug/agent-pets run --id codex-ok --name CodexOK --tool codex --appearance agent-dog -- /bin/sh -c 'exit 0'
.build/debug/agent-pets list   # expect: codex-ok done CodexOK, tool=codex
.build/debug/agent-pets run --id codex-fail --name CodexFail --tool codex -- /bin/sh -c 'exit 2'
printf 'exit=%s\n' "$?"        # expect: exit=2
.build/debug/agent-pets list   # expect: codex-fail error
.build/debug/agent-pets remove codex-ok
.build/debug/agent-pets remove codex-fail
pkill -x AgentPets || true
```
Expected: dog-appearance Codex pets; `done` on exit 0, `error` on exit 2; wrapper preserves the child exit status. If any fails, STOP and report (it indicates an M2 regression, not new M3 work).

- [ ] **Step 2: Verify the pet carries the tool tag**

Run (app still up from Step 1 if you reorder, else relaunch):
```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets run --id codex-tag --name CodexTag --tool codex -- /bin/sh -c 'sleep 0.2'
curl -s http://127.0.0.1:47771/v1/pets | /usr/bin/python3 -c "import sys,json;print([p['tool'] for p in json.load(sys.stdin)['pets'] if p['id']=='codex-tag'])"
.build/debug/agent-pets remove codex-tag
pkill -x AgentPets || true
```
Expected: prints `['codex']`.

- [ ] **Step 3: Document the Codex coarse path**

Add a "## Codex (coarse) usage" section to `docs/superpowers/agent-pets-working-handoff.md`:
```markdown
Run Codex with a pet (coarse lifecycle: coding → done/error):

    agent-pets run --tool codex --appearance agent-dog -- codex <args...>

Rich Codex states require Codex lifecycle hooks (see M3 Task 5 spike).
```

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/agent-pets-working-handoff.md
git commit -m "docs: verify and document Codex coarse path"
```

---

### Task 3: Session Registry (cwd → petId)

A persistent registry mapping a project directory to its active pet id, written by the hook driver on `SessionStart` and removed on `SessionEnd`. The MCP server (Task 7) uses it to find which pet to update from its own cwd. Pure path/serialization logic is unit-tested; the hook driver calls it.

**Files:**
- Create: `Sources/AgentPetsCore/Hooks/SessionRegistry.swift`
- Modify: `Sources/AgentPetsCLI/main.swift`
- Create: `Tests/AgentPetsCoreTests/SessionRegistryTests.swift`

- [ ] **Step 1: Write the failing test**

Create `Tests/AgentPetsCoreTests/SessionRegistryTests.swift`:
```swift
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
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter SessionRegistryTests`
Expected: FAIL — `SessionRegistry` undefined.

- [ ] **Step 3: Implement `SessionRegistry`**

Create `Sources/AgentPetsCore/Hooks/SessionRegistry.swift`:
```swift
import Foundation
import CryptoKit

/// Maps a working directory to the pet id that owns it. One small JSON file per cwd
/// (filename = SHA256 of the cwd) so concurrent sessions never clobber each other.
public struct SessionRegistry {
    public let directory: URL
    private let fileManager: FileManager

    public init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    /// Default: ~/Library/Application Support/AgentPets/sessions
    public static func applicationSupportRegistry() -> SessionRegistry {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return SessionRegistry(directory: base.appendingPathComponent("AgentPets/sessions"))
    }

    public func register(petId: String, cwd: String) {
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let payload = ["petId": petId, "cwd": cwd]
        guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return }
        try? data.write(to: fileURL(forCwd: cwd), options: .atomic)
    }

    public func unregister(cwd: String) {
        try? fileManager.removeItem(at: fileURL(forCwd: cwd))
    }

    public func petId(forCwd cwd: String) -> String? {
        guard let data = try? Data(contentsOf: fileURL(forCwd: cwd)),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: String] else {
            return nil
        }
        return object["petId"]
    }

    private func fileURL(forCwd cwd: String) -> URL {
        let digest = SHA256.hash(data: Data(cwd.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent("\(name).json")
    }
}
```

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter SessionRegistryTests`
Expected: PASS.

- [ ] **Step 5: Wire registry into the hook driver**

In `Sources/AgentPetsCLI/main.swift`, in `runHook`, after a successful spawn add the registration, and on remove add unregistration:
```swift
// in the .spawn(let state) case, after the postQuietly spawn call:
if let cwd = event.cwd {
    SessionRegistry.applicationSupportRegistry().register(petId: sessionId, cwd: cwd)
}
// in the .remove case, before/after the delete:
if let cwd = event.cwd {
    SessionRegistry.applicationSupportRegistry().unregister(cwd: cwd)
}
```

- [ ] **Step 6: Build + smoke**

Run:
```bash
swift build
./script/build_and_run.sh --verify
printf '{"hook_event_name":"SessionStart","session_id":"reg-smoke","cwd":"/tmp/regproj"}' | .build/debug/agent-pets hook
/usr/bin/python3 -c "import json,glob,os;d=os.path.expanduser('~/Library/Application Support/AgentPets/sessions');print([json.load(open(f))['petId'] for f in glob.glob(d+'/*.json') if json.load(open(f))['cwd']=='/tmp/regproj'])"
printf '{"hook_event_name":"SessionEnd","session_id":"reg-smoke","cwd":"/tmp/regproj"}' | .build/debug/agent-pets hook
pkill -x AgentPets || true
```
Expected: after SessionStart, prints `['reg-smoke']`; the entry is removed after SessionEnd.

- [ ] **Step 7: Commit**

```bash
git add Sources/AgentPetsCore/Hooks/SessionRegistry.swift Sources/AgentPetsCLI/main.swift Tests/AgentPetsCoreTests/SessionRegistryTests.swift
git commit -m "feat: add cwd to pet session registry"
```

---

### Task 4: Codex tool default appearance (confirm M2 coverage)

M2's `AgentTool.codex.defaultAppearanceId == "agent-dog"` and `PetConfigResolver` already give Codex pets a dog by default. This task adds one integration test so the multi-tool default is locked, no new product code.

**Files:** Create `Tests/AgentPetsCoreTests/CodexDefaultsTests.swift`.

- [ ] **Step 1: Write the test**

```swift
import XCTest
@testable import AgentPetsCore

final class CodexDefaultsTests: XCTestCase {
    func testCodexResolvesToDogWithRichDefault() {
        let config = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertEqual(config.appearanceId, "agent-dog")
        XCTAssertEqual(config.tool, .codex)
        XCTAssertEqual(config.stateDepth, .rich)
    }

    func testClaudeAndCodexGetDifferentDefaultAppearances() {
        let claude = PetConfigResolver.resolve(tool: .claudeCode, overrides: nil, project: nil, global: nil)
        let codex = PetConfigResolver.resolve(tool: .codex, overrides: nil, project: nil, global: nil)
        XCTAssertNotEqual(claude.appearanceId, codex.appearanceId)
    }
}
```

- [ ] **Step 2: Run, verify pass** (no impl needed — M2 already satisfies it)

Run: `swift test --filter CodexDefaultsTests`
Expected: PASS. If it fails, M2's `AgentTool`/resolver regressed — fix there.

- [ ] **Step 3: Commit**

```bash
git add Tests/AgentPetsCoreTests/CodexDefaultsTests.swift
git commit -m "test: lock codex default appearance"
```

---

### Task 5: SPIKE — Codex lifecycle hooks

**Goal:** Determine whether the Codex CLI can drive rich pet states the way Claude Code hooks do. Timebox: ~1–2 hours of investigation. Produce a written decision, then either implement or close.

**Files:** Create `docs/superpowers/specs/2026-06-06-codex-hooks-spike.md`.

- [ ] **Step 1: Investigate** — Check the installed Codex CLI and its docs for lifecycle/event hooks, plugin events, or a structured event stream:
```bash
codex --help 2>&1 | head -50 || echo "codex not installed"
ls ~/.codex 2>/dev/null; cat ~/.codex/config.* 2>/dev/null | head -40 || true
```
Look specifically for: a hooks/events config analogous to Claude Code's `settings.json` hooks, a JSON event stream, or a notify/callback mechanism. Consult Codex docs (the `codex:codex-cli-runtime` skill / official docs) for any event surface.

- [ ] **Step 2: Write the decision doc** `docs/superpowers/specs/2026-06-06-codex-hooks-spike.md` answering:
  - Does Codex expose lifecycle events/hooks? (yes/no/partial, with evidence)
  - If yes: which events map to which `AgentPetState` (mirror the M2 Claude table)?
  - If yes: how is a hook command registered (the Codex equivalent of `install-hooks`)?
  - Decision: **IMPLEMENT** rich Codex hooks, or **DEFER** (wrapper coarse path is the shipped Codex experience).

- [ ] **Step 3a (only if IMPLEMENT): add a Codex branch to the mapper.** Extend `AgentStateMapper` to take the tool into account (add a `tool: AgentTool` parameter, defaulting existing call sites to `.claudeCode`) and add the Codex event table from the spike doc, TDD-style (failing test per the doc's mapping table first). Add a `--codex` target to `HookSettingsMerger`/installer if Codex uses a settings file. Commit as `feat: add codex rich hooks`.

- [ ] **Step 3b (if DEFER): record the rationale** in the spike doc and the handoff, noting the wrapper coarse path stands. Commit as `docs: defer codex rich hooks (spike)`.

- [ ] **Step 4: Commit the spike doc**

```bash
git add docs/superpowers/specs/2026-06-06-codex-hooks-spike.md
git commit -m "docs: codex lifecycle hooks spike"
```

---

### Task 6: SPIKE — MCP session→pet mapping

**Goal:** Validate how a Claude Code MCP server can identify which pet to update, before building the server. Timebox ~1 hour.

**Files:** Append findings to `docs/superpowers/specs/2026-06-05-agent-pets-cc-integration-design.md` (an "## MCP Mapping Findings" section) or a short note.

- [ ] **Step 1: Validate the cwd-registry assumption.** Confirm that a Claude Code MCP server process launched for a session runs with (or can read) the project working directory, so `SessionRegistry.petId(forCwd:)` resolves the right pet. Check whether Claude Code passes `session_id` or cwd to MCP servers via env or initialization params (inspect the MCP `initialize` request `clientInfo`/`roots`, and the server process `cwd`/env).

- [ ] **Step 2: Decide the mapping source** and record it:
  - **Primary:** MCP server resolves its own cwd → `SessionRegistry.petId(forCwd:)` (registry written by M2/Task-3 hook driver).
  - **Fallback:** if Claude Code exposes `roots` (workspace dirs) in MCP `initialize`, use the first root as the cwd.
  - **Last resort:** an explicit `AGENTPETS_PET_ID` env in the MCP server config (documented for the user to set per-project).
  Pick the most reliable that the spike confirms works. This decision feeds Task 7.

- [ ] **Step 3: Commit the findings**

```bash
git add docs/superpowers/specs/2026-06-05-agent-pets-cc-integration-design.md
git commit -m "docs: MCP session-to-pet mapping findings"
```

---

### Task 7: MCP `set_status` server

Builds a minimal MCP stdio server exposing `set_status(state, message?)` and `set_pet(appearance)`, resolving the target pet via the mapping chosen in Task 6 and POSTing to the local API. Implement the JSON-RPC core test-first; the resolution + API-call planning is pure and unit-tested, the stdio loop is thin.

**Files:**
- Create: `Sources/AgentPetsMCP/main.swift`
- Create: `Sources/AgentPetsCore/MCP/MCPToolPlanner.swift`
- Modify: `Package.swift` (add `agent-pets-mcp` executable target)
- Create: `Tests/AgentPetsCoreTests/MCPToolPlannerTests.swift`

- [ ] **Step 1: Write the failing test for the pure planner**

Create `Tests/AgentPetsCoreTests/MCPToolPlannerTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class MCPToolPlannerTests: XCTestCase {
    func testSetStatusValidStateProducesStateCall() throws {
        let plan = try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "researching", "message": "looking"], petId: "p1")
        XCTAssertEqual(plan, .updateState(petId: "p1", state: .researching, message: "looking"))
    }

    func testSetStatusInvalidStateThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "bogus"], petId: "p1"))
    }

    func testSetPetProducesAppearanceCall() throws {
        let plan = try MCPToolPlanner.plan(tool: "set_pet", arguments: ["appearance": "agent-dog"], petId: "p1")
        XCTAssertEqual(plan, .updateAppearance(petId: "p1", appearanceId: "agent-dog"))
    }

    func testUnknownToolThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "nope", arguments: [:], petId: "p1"))
    }

    func testMissingPetIdThrows() {
        XCTAssertThrowsError(try MCPToolPlanner.plan(tool: "set_status", arguments: ["state": "done"], petId: nil))
    }
}
```

- [ ] **Step 2: Run, verify it fails**

Run: `swift test --filter MCPToolPlannerTests`
Expected: FAIL — `MCPToolPlanner` undefined.

- [ ] **Step 3: Implement the pure planner**

Create `Sources/AgentPetsCore/MCP/MCPToolPlanner.swift`:
```swift
import Foundation

public enum MCPPlan: Equatable, Sendable {
    case updateState(petId: String, state: AgentPetState, message: String?)
    case updateAppearance(petId: String, appearanceId: String)
}

public enum MCPToolError: Error, Equatable {
    case noPet
    case badArguments(String)
    case unknownTool(String)
}

public enum MCPToolPlanner {
    public static func plan(tool: String, arguments: [String: String], petId: String?) throws -> MCPPlan {
        guard let petId else { throw MCPToolError.noPet }
        switch tool {
        case "set_status":
            guard let raw = arguments["state"] else { throw MCPToolError.badArguments("state") }
            guard let state = AgentPetState(rawValue: raw) else { throw MCPToolError.badArguments("state=\(raw)") }
            return .updateState(petId: petId, state: state, message: arguments["message"])
        case "set_pet":
            guard let appearance = arguments["appearance"] else { throw MCPToolError.badArguments("appearance") }
            return .updateAppearance(petId: petId, appearanceId: PetAppearance.resolved(for: appearance))
        default:
            throw MCPToolError.unknownTool(tool)
        }
    }
}
```

Note: `.updateAppearance` requires an appearance-change API route. If the API has no `PATCH appearance` route yet, add a minimal `POST /v1/pets/{id}/appearance` in `LocalStatusServer` + `SessionStore.updateAppearance(id:appearanceId:)` as a small sub-step here (TDD in `SessionStoreTests`), or scope M3 MCP to `set_status` only and defer `set_pet` — decide based on the Task 6 timebox. Prefer shipping `set_status` first.

- [ ] **Step 4: Run, verify pass**

Run: `swift test --filter MCPToolPlannerTests`
Expected: PASS.

- [ ] **Step 5: Add the MCP executable target**

In `Package.swift`:
- Add to `products`: `.executable(name: "agent-pets-mcp", targets: ["AgentPetsMCP"])`.
- Add a target: `.executableTarget(name: "AgentPetsMCP", dependencies: ["AgentPetsCore"], path: "Sources/AgentPetsMCP")`.

- [ ] **Step 6: Implement the MCP stdio server**

Create `Sources/AgentPetsMCP/main.swift` implementing a minimal MCP stdio JSON-RPC server:
- Read newline-delimited (or Content-Length framed, per MCP stdio transport) JSON-RPC messages from stdin.
- Handle `initialize` → return `protocolVersion`, `serverInfo`, `capabilities: { tools: {} }`.
- Handle `tools/list` → return the `set_status` and `set_pet` tool schemas (state enum = `AgentPetState.allCases.map(\.rawValue)`).
- Handle `tools/call` → resolve `petId` via the Task-6 mapping (primary: `SessionRegistry.applicationSupportRegistry().petId(forCwd: FileManager.default.currentDirectoryPath)`; fallback: `AGENTPETS_PET_ID` env), build a plan with `MCPToolPlanner.plan(...)`, then POST to the local API (`/v1/pets/{id}/state` or `/v1/pets/{id}/appearance`). Return a tool result describing the outcome; on error return an MCP error result, never crash.
- Implement against the exact MCP stdio framing confirmed in Task 6; keep the JSON-RPC dispatch small and readable.

- [ ] **Step 7: Build + manual MCP smoke**

Run:
```bash
swift build
./script/build_and_run.sh --verify
printf '{"hook_event_name":"SessionStart","session_id":"mcp-smoke","cwd":"%s"}' "$PWD" | .build/debug/agent-pets hook
# Drive set_status via the MCP server's stdio (use the framing from Task 6; example assumes newline-delimited):
printf '%s\n%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"smoke","version":"0"}}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"set_status","arguments":{"state":"researching","message":"mcp"}}}' \
  | .build/debug/agent-pets-mcp
.build/debug/agent-pets list   # expect: mcp-smoke researching
printf '{"hook_event_name":"SessionEnd","session_id":"mcp-smoke","cwd":"%s"}' "$PWD" | .build/debug/agent-pets hook
pkill -x AgentPets || true
```
Expected: `set_status` flips `mcp-smoke` to `researching` (pet resolved from the cwd registry). Adjust the JSON-RPC framing to match Task 6 findings.

- [ ] **Step 8: Commit**

```bash
git add Package.swift Sources/AgentPetsMCP/main.swift Sources/AgentPetsCore/MCP/MCPToolPlanner.swift Tests/AgentPetsCoreTests/MCPToolPlannerTests.swift
git commit -m "feat: add MCP set_status server"
```

---

### Task 8: M3 Verification + Docs

**Files:** Modify the three docs.

- [ ] **Step 1: Full queue**

```bash
git diff --check
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
```
Expected: all green; `swift test` includes the new M3 tests.

- [ ] **Step 2: Combined smoke** — Codex coarse (Task 2), session registry (Task 3), and MCP `set_status` (Task 7 Step 7) — record actual outputs.

- [ ] **Step 3: Update docs** — verification section with results; tracker row → `Complete` (note if Codex rich hooks were DEFER'd per Task 5 and whether `set_pet` shipped); handoff with the MCP server config snippet for Claude Code (how to register `agent-pets-mcp` in the user's MCP config) and the cwd-registry caveat.

- [ ] **Step 4: Commit**

```bash
git add docs/superpowers/agent-pets-full-experience-verification.md docs/superpowers/agent-pets-progress-tracker.md docs/superpowers/agent-pets-working-handoff.md
git commit -m "docs: verify M3 Codex and MCP"
```

---

### Task 9: Final Review Pass

- [ ] **Step 1: Dispatch a read-only review** focused on: MCP server resilience (never crashes the client, returns proper JSON-RPC errors), session→pet mapping correctness, registry concurrency (multiple cwds), Codex coarse/rich consistency, no overlay/rendering regressions, and API back-compat.
- [ ] **Step 2: Fix blocking findings** test-first, then re-run `swift test` + `./script/build_and_run.sh --verify`.
- [ ] **Step 3: Final status** — `git status --short`, `git log --oneline main..HEAD`; clean tree, all M3 commits present.

---

## Self-Review

- **Spec coverage:** Codex multi-tool tagging + default appearance (Tasks 2, 4; foundation from M2's `tool` field), Codex wrapper coarse (Task 2), Codex rich hooks (Task 5 spike + conditional impl), MCP `set_status`/`set_pet` (Tasks 6 spike, 7 impl), session→pet mapping (Tasks 3, 6). All M3 spec items map to a task.
- **Placeholder scan:** The two spikes (Tasks 5, 6) are deliberate timeboxed investigations with explicit decision gates and concrete artifacts, not hand-waving — their downstream impl steps (Task 5 Step 3a/3b, Task 7) are conditional on documented findings. All non-spike steps contain complete code and exact commands.
- **Type consistency:** `SessionRegistry.register(petId:cwd:)/unregister(cwd:)/petId(forCwd:)`, `MCPToolPlanner.plan(tool:arguments:petId:)`, `MCPPlan`, `MCPToolError` are used consistently. Reuses M2 types (`AgentTool`, `PetConfigResolver`, `AgentStateMapper`, `PetSession.tool`) without redefining them.
- **Gate:** Task 1 hard-gates the whole plan on a merged, verified M2.
- **Dependency honesty:** Genuinely external-dependent work (Codex hook surface, MCP env/cwd behavior) is isolated into spikes so the deterministic parts (wrapper coarse, registry, pure MCP planner) can ship regardless of spike outcomes.
