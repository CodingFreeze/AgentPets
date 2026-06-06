# Agent Pets — Claude Code Integration & Multi-Tool Design

Date: 2026-06-05
Status: Approved design (pre-implementation)
Supersedes scope of: `docs/superpowers/plans/2026-06-06-agent-pets-complete-experience.md` (the appearance/sound portions are folded into config here; that plan's `mutating struct` SessionStore steps are obsolete — `SessionStore` is a `final class`).

## Goal

Make real agent sessions drive pets automatically. Today pets are only driven by the manual CLI, the `run` wrapper, and the fake simulator. This design wires **Claude Code** sessions to pets via lifecycle hooks, adds a **layered pet-config** system, generalizes the model to **multiple agent tools** (Codex), and plans an **MCP `set_status`** path — without changing the proven SwiftPM/AppKit/SwiftUI overlay architecture.

## Non-Goals

- No web/Electron rewrite. Native app stays.
- No Claude Code terminal/log output parsing. Hooks replace parsing.
- No always-on heavy cards/HUDs around pets. One transparent `NSPanel` per pet stays.
- No marketplace/distribution backend.

## Core Principle

The app already exposes a clean local HTTP API (`127.0.0.1:47771`) and owns the `SessionStore` + overlay. **Drivers stay dumb; the app owns identity, config, and animation.** A driver is anything that calls the API. We add driver types and a pure config/mapping layer in `AgentPetsCore`; the overlay and API surface stay essentially stable.

```
Claude Code ──hook──▶ agent-pets hook ─┐
Codex / any ─wrapper▶ agent-pets run ──┼─▶ local API ─▶ SessionStore ─▶ NSPanels
Claude (M3) ──MCP───▶ set_status ──────┘
                          ▲
            PetConfigResolver + AgentStateMapper  (Core, pure, testable)
```

## Milestones (gated, like the existing polish→complete pattern)

| Milestone | Scope | Gate |
|-----------|-------|------|
| **M1** | Animation/sound polish | Already specced + planned in `plans/2026-06-06-agent-pets-animation-sound-polish.md`. Execute + verify first. |
| **M2** | Claude Code hook integration + config foundation | Built on M1. The core of this spec. |
| **M3** | Multi-tool (Codex) + MCP `set_status` | Gated on verified M2. |

Each milestone is fully verified (tests + build + CLI smoke + visual) before the next begins.

---

## Components

### Pure Core (no UI, unit-tested)

**`AgentTool`** — identifies the agent CLI behind a pet. Extensible enum/struct: `.claudeCode`, `.codex`. Each carries `id`, `displayName`, `defaultAppearance`, `defaultStateDepth`. Built-in defaults: `claude-code → agent-cat`, `codex → agent-dog`.

**`StateDepth`** — `rich` | `coarse`. Selects which `AgentStateMapper` table is used.

**`PetSpawnConfig`** — resolved result of config resolution: `{ appearance, stateDepth, soundEnabled, tool }`.

**`AgentPetsConfig`** (global) and **`ProjectPetConfig`** — Codable config file shapes (below). All fields optional.

**`PetConfigResolver`** — pure function. Given (explicit overrides, project config, global config, tool) → `PetSpawnConfig`. Precedence high→low:
1. Explicit — wrapper flag (`--appearance`, `--coarse`) or hook env (`AGENTPETS_APPEARANCE`, `AGENTPETS_STATE_DEPTH`).
2. Project — `.agentpets.json` found at cwd, walking up to git root.
3. Global — `~/Library/Application Support/AgentPets/config.json`.
4. Tool default — `AgentTool.defaultAppearance` / `defaultStateDepth`.
5. Builtin — `agent-cat`, `rich`, sound on.

Bad/partial JSON never errors a session: log a warning, fall through to the next layer.

**`AgentStateMapper`** — pure `(tool, event, success, depth) → AgentPetState?` (nil = no change). The brain of the hook driver. Table-driven (see State Mapping).

### App-side (AppKit/SwiftUI)

**`LongRunningMonitor`** — a timer (injected clock, mirroring existing `SessionStore.dateProvider` / `PetAnimationClock`). If a pet sits in an active state (`coding`/`researching`) with no update past `longRunningThresholdSeconds` (default 45), transition it to `long_running`. Any subsequent real event overrides. Lives in the app, needs no driver event.

### Drivers (call the local API)

1. **Hook driver** — `agent-pets hook <event>`. Reads Claude Code hook event JSON on stdin. Extracts only `{ session_id, cwd, hook_event_name, tool_name, success }` and discards the rest. Resolves config (via `PetConfigResolver` reading cwd/global), maps state (via `AgentStateMapper`), issues API calls. Stateless per invocation. Pet id = `session_id`. Pet name = cwd basename. Must always exit 0 and never block the host session.

2. **Wrapper driver** — existing `agent-pets run -- <cmd>`, extended with `--appearance`, `--tool`, `--coarse`. Universal fallback (covers Codex and anything today via process lifecycle: spawn `coding` → exit `done`/`error`).

3. **MCP driver** (M3) — thin MCP server exposing `set_status(state, message?)` and `set_pet(appearance)`; addresses the calling session's pet via an injected `AGENTPETS_PET_ID`.

---

## Layered Config

**Global** `~/Library/Application Support/AgentPets/config.json`:
```json
{
  "defaultAppearance": "agent-cat",
  "defaultStateDepth": "rich",
  "sound": true,
  "doneLingerSeconds": 60,
  "longRunningThresholdSeconds": 45,
  "toolDefaults": { "codex": { "appearance": "agent-dog" } },
  "rotateAppearances": false
}
```

**Project** `.agentpets.json` (cwd → git root):
```json
{ "appearance": "agent-dog", "stateDepth": "coarse", "sound": false }
```

All keys optional with builtin fallbacks; a missing file is normal. `rotateAppearances` (default off): when no explicit/project appearance is chosen, cycle appearances across concurrent pets so multiple sessions don't all look identical.

---

## State Mapping

### Claude Code hooks → rich state

| Hook event | Condition | Resulting state |
|------------|-----------|-----------------|
| `SessionStart` | — | spawn → `coding` |
| `UserPromptSubmit` | — | `coding` |
| `PreToolUse` | Edit / Write / MultiEdit / NotebookEdit / Bash | `coding` |
| `PreToolUse` | Read / Grep / Glob / WebSearch / WebFetch / Task | `researching` |
| `PostToolUse` | tool errored | `blocked` |
| `Notification` | permission / needs input | `waiting_for_user` |
| `Stop` | — | `done` |
| `SessionEnd` | — | remove after linger |

Unlisted tool names default to `coding` (active) in rich mode.

### Coarse collapse

`coding` + `researching` → `coding`; `blocked` → `blocked`; `waiting_for_user` → `waiting_for_user`; `done` → `done`. (Coarse only drops the coding/researching distinction.)

### `long_running`

Not a hook. App-side timer: active pet, no update past `longRunningThresholdSeconds` → `long_running`. Next real event overrides.

### Lifecycle decisions

- `Stop` → `done` (celebrate). Pet stays visible as done.
- `SessionEnd` → remove after `doneLingerSeconds` (default 60s); `0` disables auto-remove (manual only).
- `blocked` vs `error`: `PostToolUse` tool failures → `blocked` (recoverable, agent typically retries). `error` is reserved for the session itself failing (`SessionEnd` with a nonzero/crash signal) and the wrapper's nonzero-exit mapping (already implemented).

---

## Hook Installer

`agent-pets install-hooks [--project] [--dry-run]` and `agent-pets uninstall-hooks [--project]`.

- Target: global `~/.claude/settings.json` (default) or project `.claude/settings.json` (`--project`).
- **Merge, never clobber.** Parse existing JSON; add AgentPets entries into the `hooks` arrays alongside the user's own. Each AgentPets command is tagged (marker) so uninstall removes only ours.
- Idempotent: re-running produces no duplicates.
- Backup original to `settings.json.agentpets.bak` before writing.
- `--dry-run` prints the diff and writes nothing.
- Installs hooks for: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Notification`, `Stop`, `SessionEnd`. Each entry runs `agent-pets hook <event>`; Claude Code pipes event JSON on stdin.

### Safety

- Installer writes only AgentPets command strings into settings.json. It never reads or echoes secrets, never touches `.env*`, and never logs hook payloads (which can contain prompt text / paths).
- Hook driver minimizes payload: keeps only `{ session_id, cwd, hook_event_name, tool_name, success }`.
- Hook driver is fast, non-blocking, and **always exits 0** — a pet failure must never break the host Claude Code session. API unreachable → silent no-op with a short timeout.

---

## Multi-Tool (Codex) — M3

- Pet carries a `tool` tag → default appearance (dog = Codex). `AgentTool` is extensible.
- **Guaranteed path: wrapper.** `agent-pets run --tool codex -- codex ...` gives a coarse pet via process lifecycle today, with no Codex cooperation required.
- **Rich path: conditional research spike.** Codex CLI lifecycle-hook support is uncertain. If Codex exposes hooks/events, add a `codex` branch to `AgentStateMapper` + installer mirroring Claude Code. If not, the wrapper coarse path stands. No M3 work blocks on this.

## MCP `set_status` — M3

- Thin MCP server: `set_status(state, message?)`, `set_pet(appearance)`. Lets Claude self-declare state for maximum accuracy.
- Session→pet mapping: the hook driver exports `AGENTPETS_PET_ID` (= session_id) at session start; the MCP server reads it and addresses that pet via the same local API.
- Purely additive: hooks own lifecycle/spawn/done; MCP provides mid-session semantic overrides. Never required for pets to work.

---

## Data Model & API

### Model (back-compat, all defaulted)

- `PetSession.tool: String` (default `"claude-code"`), decoded with `decodeIfPresent` fallback — same pattern as existing `appearanceId` / `colorIndex`.
- New Core types: `AgentTool`, `StateDepth`, `PetSpawnConfig`, `AgentPetsConfig`, `ProjectPetConfig`, `PetConfigResolver`, `AgentStateMapper`. App: `LongRunningMonitor`.

### API (stable; minimal additions)

- `SpawnPetRequest` gains optional `tool`.
- Attach = spawn with an existing id (already idempotent in `SessionStore`); no new endpoint.
- `state`, `remove`, `lineup`, `demo` unchanged.

### CLI

- New: `agent-pets hook <event>` (stdin JSON); `agent-pets install-hooks` / `uninstall-hooks` `[--project] [--dry-run]`.
- `run` gains `--appearance`, `--tool`, `--coarse`.
- Existing `spawn`, `set`, `remove`, `lineup`, `demo`, `list` unchanged.

---

## Testing

Core is pure → heavy unit coverage:

- `AgentStateMapper`: table-driven over event × depth × tool → expected state, including unknown-tool default and error/blocked split.
- `PetConfigResolver`: precedence ordering, partial files, missing files, malformed JSON → defaults (never throws).
- Installer: against temp `settings.json` fixtures — merge preserves existing hooks, idempotent re-run, uninstall removes only AgentPets entries, `--dry-run` writes nothing, backup created.
- `LongRunningMonitor`: injected-clock timer logic (mirrors existing `dateProvider` / `PetAnimationClock` tests).
- Integration smoke: real CLI hook events → API → `list`; wrapper Codex coarse path; full state cycle.

Existing 87 tests must keep passing.

---

## Risks & Mitigations

- **Hook breaks host session** → driver always exits 0, short API timeout, silent no-op when app is down.
- **Codex rich integration may not exist** → wrapper coarse path is the guaranteed deliverable; rich is conditional.
- **settings.json corruption** → merge + backup + dry-run; never overwrite wholesale.
- **Secret leakage via payload logging** → payload minimization; no payload logging; never read `.env*`.
- **Stale obsolete plan** → this spec explicitly retires the `mutating struct` SessionStore steps from the complete-experience plan.

## Self-Review

- Placeholders: none — every component, file, and decision is concrete.
- Consistency: API stays stable; all model additions are back-compat defaulted; gating mirrors the existing project pattern.
- Scope: large but coherent (one driver/config/animation loop, generalized). Sequenced M1→M2→M3 with gates so each implementation plan stays focused.
- Ambiguity: precedence order, lifecycle calls (`Stop`/`SessionEnd`), and blocked-vs-error are all pinned explicitly.

---

## MCP Mapping Findings (M3 Task 6 spike)

Date: 2026-06-06. Validates how the `agent-pets-mcp` server (Task 7) resolves *which pet* a
`set_status` call should update, before the server is built.

### The design doc's original mechanism doesn't survive process boundaries

The "MCP `set_status`" section above proposed: "the hook driver exports `AGENTPETS_PET_ID` at
session start; the MCP server reads it." That can't work as written — the hook driver and the
MCP server are **separate processes**; a child can't export an env var into a sibling process
that Claude Code launches independently. This is exactly why Task 3's **on-disk
`SessionRegistry`** exists: it's the cross-process channel.

### What a Claude Code stdio MCP server can actually observe

- **cwd (primary signal).** Claude Code launches a stdio MCP server as a child process; the
  child inherits a working directory. In a normal project session that is the project root —
  the same path the hook driver receives in the event's `cwd` field and writes into the
  registry. So `SessionRegistry.petId(forCwd: FileManager.default.currentDirectoryPath)`
  resolves the session's pet. Task 3's cwd **normalization** (`resolvingSymlinksInPath`)
  guarantees the hook-side write and the MCP-side read hash to the same file even across
  `/tmp` ↔ `/private/tmp` symlink drift.
- **`roots` (secondary).** The MCP `initialize` handshake may carry `roots` (workspace dirs)
  in client capabilities. When present, `roots[0]` is an alternative cwd source. Not relied
  upon as primary because availability varies by client/version.
- **`session_id` (not available).** Claude Code does **not** pass its session id to MCP
  servers, so the pet id cannot be the CC session id directly (unlike the hook driver, where
  pet id = `session_id`). The registry indirection (cwd → petId) is what bridges this.

### Decision — resolution chain for `agent-pets-mcp` (Task 7)

Resolve the target pet id in this order (first hit wins):

1. **`AGENTPETS_PET_ID` env** — explicit, most reliable. A user can set it in the MCP server
   entry of their Claude Code MCP config to pin a pet per project. Used verbatim.
2. **Registry by cwd** — `SessionRegistry.applicationSupportRegistry().petId(forCwd: cwd)`
   where `cwd = AGENTPETS_PET_CWD env ?? FileManager.default.currentDirectoryPath`. This is
   the zero-config path that works whenever the hook driver registered the session (which it
   does on `SessionStart`). The optional `AGENTPETS_PET_CWD` override exists for cases where
   the MCP server's cwd differs from the project root.
3. **(future)** `roots[0]` from `initialize` → registry, if/when needed.

If none resolves, `tools/call` returns a non-fatal MCP error result ("no pet for this
session — set AGENTPETS_PET_ID or ensure AgentPets hooks are installed"); the server never
crashes. Pet-id resolution is a small pure function (testable) feeding the already-tested
`SessionRegistry`; `MCPToolPlanner` takes the resolved id as input and stays pure.

### Why this is safe to build on

The cwd-registry path is verified end-to-end by Task 3's smoke (SessionStart writes the
entry, SessionEnd removes it) and unit tests (including the symlink-normalization test). The
`AGENTPETS_PET_ID` escape hatch removes any residual risk from cwd ambiguity. No live Claude
Code MCP round-trip was needed to commit to this design — the registry is the contract, and
it's already proven.
