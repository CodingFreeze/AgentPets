# Agent Pets Working Handoff

Updated: 2026-06-07 (Codex finish pass)

## Workspace

- Repo: `/Users/abdullahrana/Documents/Pets`
- Branch shown by git: `main`
- Current feature label: `feature/full-experience` also points at Cursor's commit
- Cursor commit under review/fix: `5a93e13 feat: complete pet-first experience`
- Prior verified MVP baseline: `d4c77bd docs: record Agent Pets MVP verification`

## Goal

Keep the native SwiftPM/AppKit/SwiftUI Agent Pets app runnable and scoped to the MVP/full-experience milestone while fixing the approved review findings from Cursor's changes.

## Current State After Codex Finish Pass

- `swift test`: 196 tests, 0 failures.
- `./scripts/verify_runtime_assets.sh`: runtime assets verified + 12 roster creatures verified.
- `python3 scripts/test_slice_sprites.py`: 4 slicer tests passed.
- `./script/build_and_run.sh --verify`: passed; if `open -n` does not bind the API, verify now falls back to the bare binary.
- CLI smoke passed against the launched app: `spawn`, `scale`, `set`, `list`, `remove`.
- Live overlay screenshot gate passed for all 12 roster creatures at scale extremes 0.7 and 1.6 across `idle`, `coding`, `waiting_for_user`, `done`, and `error`. Captures live under `/tmp/agentpets-roster-*.png` and `/tmp/agentpets-roster-wide-*.png`.
- Highest-priority follow-ups closed: max-scale reaction scale is capped by panel headroom, global config sound now gates playback for inherited pets, hooks can carry resolved `soundEnabled`, and scale can be automated through `POST /v1/pets/<id>/scale` / `agent-pets scale`.
- Still separate/owner-gated: signing/bundle relocation decisions around `scripts/setup_codesign_cert.sh`.

## Next Approved Planning Scope

- No urgent coding scope remains after the finish pass.
- Remaining owner-gated scope: app signing / bundle relocation decisions around the untracked
  `scripts/setup_codesign_cert.sh` helper.
- Optional future scope: roster quality/expansion, PNG size reduction, and richer animations for
  idle-only creatures.
- Current Ruflo ledger swarm: `swarm-1780727005179-eg1rqq`

## Current Fix Set

The Codex finish pass currently touches:

- `script/build_and_run.sh`
- `Sources/AgentPets/App/AppDelegate.swift`
- `Sources/AgentPets/Dashboard/DashboardModel.swift`
- `Sources/AgentPets/Dashboard/DefaultsView.swift`
- `Sources/AgentPets/Dashboard/PetDetailView.swift`
- `Sources/AgentPets/Dashboard/PetSidebarView.swift`
- `Sources/AgentPets/Dashboard/DashboardTheme.swift`
- `Sources/AgentPets/Services/AudioManager.swift`
- `Sources/AgentPets/Services/LocalStatusServer.swift`
- `Sources/AgentPets/Views/AnimatedSpriteView.swift`
- `Sources/AgentPets/Views/PetMotionModifier.swift`
- `Sources/AgentPets/Views/PetView.swift`
- `Sources/AgentPetsCLI/main.swift`
- `Sources/AgentPetsCore/Animation/PetReaction.swift`
- `Sources/AgentPetsCore/Models/APIModels.swift`
- `Sources/AgentPetsCore/Stores/SessionStore.swift`
- `Tests/AgentPetsCoreTests/APICodingTests.swift`
- `Tests/AgentPetsCoreTests/PetReactionTests.swift`
- `Tests/AgentPetsCoreTests/SessionStoreTests.swift`
- Superpowers verification/tracker docs

## Important Decisions

- Keep the app native SwiftPM/AppKit/SwiftUI. No web/Electron work.
- Keep one transparent `NSPanel` per pet.
- Do not add Claude Code parsing yet.
- Treat Ruflo as a ledger only; Codex remains the executor.
- Keep sounds quiet and transition-only. Runtime sound manifest now intentionally includes only `attention` and `done`.
- Use explicit resource packaging instead of copying all of `Resources/Pets` and `Resources/Sounds`, so ignored download caches do not ship.
- Use LaunchServices `open -n` first for `--verify`; fall back to the bare binary only when the app bundle does not bind the API in time.
- Persist pet positions after the drag/snap debounce instead of writing JSON on every move event.

## Commands To Re-Run

```bash
swift test
git diff --check
./scripts/verify_runtime_assets.sh
python3 scripts/test_slice_sprites.py
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id smoke-fix --name SmokeFix --state coding --appearance fox
.build/debug/agent-pets scale smoke-fix 1.6
.build/debug/agent-pets set smoke-fix done --message "fixed"
.build/debug/agent-pets list
.build/debug/agent-pets remove smoke-fix
find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l
```

Last verified results in this session:

- `swift test`: passed, 196 XCTest tests, 0 failures.
- `git diff --check`: passed.
- `./scripts/verify_runtime_assets.sh`: passed.
- `python3 scripts/test_slice_sprites.py`: passed.
- `./script/build_and_run.sh --verify`: passed; `AgentPets` listened on `127.0.0.1:47771`.
- CLI smoke: passed (`spawn`, `scale`, `set`, `list`, `remove`).
- Visual screenshot gate: passed for 12 roster creatures at 0.7 and 1.6 scale across `idle`,
  `coding`, `waiting_for_user`, `done`, and `error`.

## Known Caveats

- Multi-monitor placement still uses app/screen heuristics. The current fix validates restored coordinates and snaps against the panel's screen, but it does not infer the user's terminal display.
- Live roster overlay rendering was verified on an awake display, but audio audibility still requires an interactive human check.
- `eye`, `slime`, and `parrot` remain low-expressiveness/idle-only source-art choices; this is an asset quality limit, not a renderer bug.
- Signing/bundle relocation is still an owner decision. Do not commit signing identities, certs, or local keychain artifacts.
- Source download folders may still exist locally as ignored files; they should not be packaged into `dist/AgentPets.app`.
- `agent-pets run` returns the child process exit status. A failed final API update is reported as a warning so the child status is preserved.
- `./script/build_and_run.sh --verify` leaves the app running for CLI smoke. Stop it with `pkill -x AgentPets` after testing if needed.
- `--verify` `wait_for_api` polls for 15 seconds (150 × 0.1 s), then falls back to the bare binary if `open -n` did not bind the API.

## M1 Animation/Sound Smoke (run interactively to confirm visuals)

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id anim-cat --name AnimCat --state idle --appearance agent-cat
.build/debug/agent-pets spawn --id anim-dog --name AnimDog --state coding --appearance agent-dog
.build/debug/agent-pets set anim-cat coding --message "coding"
.build/debug/agent-pets set anim-cat waiting_for_user --message "needs input"
.build/debug/agent-pets set anim-cat done --message "complete"
.build/debug/agent-pets set anim-dog error --message "failed"   # plays one quiet error.aiff
.build/debug/agent-pets remove anim-cat
.build/debug/agent-pets remove anim-dog
pkill -x AgentPets
```

Watch for: sprite frames visibly cycle per state, cat vs dog differ, and the `error` transition plays one quiet sound. These are human-visual checks the headless CLI cannot assert.

## M2 Claude Hooks + Config (complete — branch: feature/m2-claude-hooks)

### Installing Hooks

```bash
# Global (writes ~/.claude/settings.json):
agent-pets install-hooks

# Project-scoped (writes .claude/settings.json under cwd):
agent-pets install-hooks --project

# Preview without writing:
agent-pets install-hooks --dry-run

# Remove:
agent-pets uninstall-hooks
agent-pets uninstall-hooks --project
```

This installs one `agent-pets hook` command entry under each of 7 Claude Code hook events: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Notification`, `Stop`, `SessionEnd`. Existing user hooks are preserved; install is idempotent; uninstall removes only AgentPets entries. A `.agentpets.bak` backup of the previous settings file is kept alongside the new one.

### Config File Locations

Global config: `~/Library/Application Support/AgentPets/config.json`

Project config: `.agentpets.json` in the project root (or any parent directory — the loader walks up to the filesystem root).

Example global `config.json`:

```json
{
  "defaultAppearance": "agent-cat",
  "defaultStateDepth": "rich",
  "sound": true,
  "doneLingerSeconds": 3.0,
  "longRunningThresholdSeconds": 45,
  "toolDefaults": {
    "codex": {
      "appearance": "agent-dog",
      "stateDepth": "rich"
    }
  }
}
```

Example project `.agentpets.json`:

```json
{
  "appearance": "agent-dog",
  "stateDepth": "coarse",
  "sound": false
}
```

Precedence (high to low): explicit env override > project `.agentpets.json` > per-tool default (`toolDefaults[tool]` in global config) > global `config.json` catch-all default > tool built-in default > built-in fallback (`agent-cat`, `rich`, sound `true`).

Note (M3): the per-tool default outranks the global catch-all default, so e.g. a `codex` `toolDefault` of `agent-dog` wins even when a global `defaultAppearance` is set. (This intentionally differs from the original design spec's documented order; the multi-tool use case "codex always gets a dog" requires it.)

### Environment Variable Overrides

These override every config layer for the current hook invocation:

| Variable | Values | Effect |
|---|---|---|
| `AGENTPETS_APPEARANCE` | `agent-cat` / `agent-dog` | Override pet appearance |
| `AGENTPETS_STATE_DEPTH` | `rich` / `coarse` | Override state depth (coarse collapses `researching` to `coding`) |
| `AGENTPETS_TOOL` | `claude-code` / `codex` | Identify which agent is driving |
| `AGENTPETS_SOUND` | `1` / `true` / `0` / `false` | Override sound enabled |

### Hook Smoke Commands

```bash
./script/build_and_run.sh --verify

S=hook-e2e
printf '{"hook_event_name":"SessionStart","session_id":"%s","cwd":"%s"}' "$S" "$PWD" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # coding

printf '{"hook_event_name":"PreToolUse","session_id":"%s","tool_name":"Grep"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # researching

printf '{"hook_event_name":"PreToolUse","session_id":"%s","tool_name":"Edit"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # coding

printf '{"hook_event_name":"Notification","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # waiting_for_user

printf '{"hook_event_name":"PostToolUse","session_id":"%s","tool_name":"Bash","tool_response":{"is_error":true}}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # blocked

printf '{"hook_event_name":"Stop","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # done

printf '{"hook_event_name":"SessionEnd","session_id":"%s"}' "$S" | .build/debug/agent-pets hook
.build/debug/agent-pets list   # M3: state `done` (endedAt set), auto-removed after doneLingerSeconds (~60s); was immediate-remove in M2

pkill -x AgentPets || true
```

### Next: M3 Codex + MCP (gated)

The next milestone is M3 Codex + MCP integration, defined in:

`docs/superpowers/plans/2026-06-06-agent-pets-m3-codex-mcp.md`

Do not start M3 until M2 is merged to `main`. M3 scope: Codex multi-tool rich hooks, MCP `set_status` endpoint.

## Codex (coarse) usage

Run Codex with a pet (coarse lifecycle: coding → done/error):

    agent-pets run --tool codex --appearance agent-dog -- codex <args...>

Rich Codex states require Codex lifecycle hooks (see M3 Task 5 spike).

Verified 2026-06-06 (M3 Task 2): `--tool codex` exit 0 → `done`, exit 2 → `error`
with wrapper exit status `2` preserved; the spawned pet carries `tool=codex`.

## M3 Codex + MCP (complete — branch: feature/m3-codex-mcp)

178 tests, 0 failures. See `agent-pets-full-experience-verification.md` → "M3 Codex + MCP
Verification" for the combined live smoke.

### MCP `set_status` server

`agent-pets-mcp` is a stdio MCP server exposing two tools:
- `set_status(state, message?)` — `state` ∈ the `AgentPetState` raw values (`idle`, `coding`,
  `researching`, `waiting_for_user`, `done`, `blocked`, `error`, `long_running`).
- `set_pet(appearance)` — `agent-cat` / `agent-dog` (unknown → default).

Register it in your Claude Code MCP config (e.g. `~/.claude.json` or project `.mcp.json`):

```json
{
  "mcpServers": {
    "agent-pets": {
      "command": "/ABSOLUTE/PATH/.build/debug/agent-pets-mcp"
    }
  }
}
```

**How it finds the pet** (resolution chain, first hit wins):
1. `AGENTPETS_PET_ID` env (set it in the MCP server `env` block to pin a specific pet).
2. Registry lookup by cwd: `AGENTPETS_PET_CWD` env ?? the server's current directory →
   the pet the hook driver registered on `SessionStart`.

**cwd-registry caveat:** the zero-config path (2) only resolves when AgentPets hooks are
installed (so `SessionStart` wrote the cwd→petId entry) AND the MCP server's working
directory matches the project root the hook saw. If a client launches the MCP server with a
different cwd, set `AGENTPETS_PET_ID` (or `AGENTPETS_PET_CWD`) explicitly. The server never
crashes the client: an unresolved pet / bad args / unreachable app all return an
`isError: true` tool result.

### Codex rich states

Codex 0.125 ships a Claude-compatible hooks system (same JSON schema + payload fields). The
existing `agent-pets hook` driver already parses Codex events; `AgentStateMapper` maps
Codex's `PermissionRequest` → `waiting_for_user`. There is no `--codex` installer yet
(deferred — see `specs/2026-06-06-codex-hooks-spike.md`); add the hook manually to your
Codex hooks config (`~/.codex/hooks.json`, same shape as Claude's `settings.json`) and set
`AGENTPETS_TOOL=codex`. Zero-config Codex pets still work via the wrapper:
`agent-pets run --tool codex -- codex …`.

### SessionEnd done-linger (behavior change vs M2)

`SessionEnd` no longer immediately removes the pet. It now marks the pet `done` (with an
`endedAt` timestamp) and the app-side `DoneLingerMonitor` removes it after
`doneLingerSeconds` (global config; default 60, `0` = never auto-remove / manual only).
`longRunningThresholdSeconds` (default 45) is likewise read from the global config. So the
old M2 hook smoke line "SessionEnd → list empty" is now "SessionEnd → state `done`, removed
~60s later".

### Pet hover/grab cursor

Hovering a pet shows `NSCursor.openHand`; pressing/dragging shows `NSCursor.closedHand`;
leaving restores the arrow. Implemented on `DraggableHostingView` in `PetPanelManager`
(additive — no rendering/layout change). Cursor behavior is a human-visual check.

## Dashboard v1 (complete — branch: feature/dashboard-v1, merged to main)

Native menu-bar SwiftUI control surface to edit live pets + global defaults with a live
animated pet preview, running in-process and binding `SessionStore` directly (no HTTP). 17
atomic commits. Verified: **187 tests, 0 failures**; `git diff --check` clean;
`verify_runtime_assets` ok; `build_and_run.sh --verify` EXIT=0 (listener bound).

### Opening the dashboard

The app is `.accessory` (no Dock icon). Click the **🐾** menu-bar item to toggle the dashboard
window (`MenuBarController` → `DashboardWindowController.toggle()`). The window can become key
while open (text fields editable) via `NSApp.activate()` + `makeKeyAndOrderFront`; a
miniaturized window is restored on re-click.

### What it edits

- **Per pet** (`PetDetailView`, sidebar selection): name (commits on Return, focus-loss, and
  view teardown), roster appearance, tool (claude-code/codex), state (all `AgentPetState`),
  **size** (slider over `SessionStore.scaleRange` 0.7–1.6), **per-pet sound** toggle, Line up,
  and Remove.
- **Defaults & rules** (`DefaultsView`): default appearance, state depth (rich/coarse), sound,
  rotate-appearances, long-running threshold (default 45s), done-linger (default 60s), per-tool
  default appearance (claude-code/codex). Writes `~/Library/Application Support/AgentPets/config.json`
  via `PetConfigWriter` and posts `.agentPetsConfigChanged`.

### Architecture / data flow

`DashboardModel` (`@MainActor ObservableObject`) is the bridge: it reads `store.sessions`,
observes `.agentPetsStoreChanged` (`[weak self]`, removed in `deinit`) to refresh, and every
edit goes `DashboardModel` → `SessionStore` mutation → post `.agentPetsStoreChanged` — the
same path the HTTP API uses, so the overlay and dashboard stay in sync both directions.
`SessionStore` stays a plain class (NOT `ObservableObject`). Timing config changes are
live-applied to `LongRunningMonitor`/`DoneLingerMonitor` (their threshold props are `var`,
read live in `tick()`) via the AppDelegate `.agentPetsConfigChanged` observer.

### New model fields (back-compat)

`PetSession.scale: Double = 1.0` and `soundEnabled: Bool? = nil` are decode-if-present with
safe defaults; encode is symmetric; `==` includes them. Old JSON without them decodes
unchanged. `soundEnabled` semantics: `nil` = inherit; `false` = suppress this pet; `true` =
this pet on (still respects the user's runtime master mute `isMuted`).

### Overlay scale rendering (fragile invariant — preserved)

Per-pet `scale` is applied as a centered SwiftUI `.scaleEffect(session.scale)` on the sprite
in `PetView` ONLY. `SpriteFrameView` windowing, `PetPanelMetrics` (panel 128 > sprite 72), and
centering are UNCHANGED. Steady-state headroom: 72 × 1.6 = 115.2pt < 128pt panel.
**Screenshot gate PASSED** (orchestrator, 2026-06-06): done/error/waiting @1.6 + coding @0.7
all full-bodied, no clipping — see `/tmp/pets-crop.png`.

### Known v1 limitations (documented, not blockers)

- **Reaction bounce at absolute max scale can clip transiently.** `PetView`'s per-pet
  `.scaleEffect` compounds with `AnimatedSpriteView`'s internal reaction scale (`petMotion`).
  Worst case `done`→`.celebrate` (1.25×) at scale 1.6 → 72×1.25×1.6 = 144pt > 128pt panel, so
  the ~0.5s celebration bounce can hard-clip at the very max scale. Steady state is clean. The
  0.7–1.6 clamp is spec-mandated; not narrowed for v1. Mitigation if needed later: tighten the
  clamp max to ~1.4 (128/72/1.25), or apply scale below the reaction layer.
- **DefaultsView `sound` toggle is effectively inert at runtime.** It correctly writes
  `config.sound`, but the runtime audio gate is `isMuted` (menu-bar Mute) + per-pet
  `soundEnabled`; nothing reads `config.sound` to drive playback (pre-existing wiring gap, not
  a branch regression). Per-pet sound (PetDetailView) does work.
- Dashboard windows / sliders / light-dark and the 🐾-click are GUI-interactive and were
  verified by construction (clean launch, reviewed code, overlay-sync confirmed live via API
  state change) rather than scripted UI clicks — confirm interactively if desired.

### Dashboard smoke (run interactively)

```bash
./script/build_and_run.sh --verify         # leaves app on 127.0.0.1:47771
.build/debug/agent-pets spawn --id d1 --name Demo --state coding --appearance agent-cat
# Click 🐾 → dashboard opens; select Demo; stage animates; rename / change appearance /
# state / size → the on-screen pet updates live. Edit a Default → config.json updates.
.build/debug/agent-pets remove d1; pkill -x AgentPets
```

## Pet Roster & Sprites (complete — branch: feature/pet-roster-sprites)

Replaced the two built-in pets (`agent-cat`/`agent-dog`) with a **data-driven 12-creature pixel
roster** spanning categories: animals (fox*, wolf, bear, deer, rabbit, boar, parrot), creatures
(slime, mushroom, eye), monster (ice-spirit `id=ghost`), object (robot). `fox` is the default.
**192 tests, 0 failures**; `verify_runtime_assets.sh` → "verified 12 roster creatures".

### How the roster works
- **`Sources/AgentPetsCore/Resources/roster.json`** = ordered metadata `{id, displayName,
  category, icon, attribution}`. Loaded by **`PetRoster`** (Core, `Bundle.module`).
- **`PetAppearance`** is roster-driven: `defaultId="fox"`, `knownIds = PetRoster.shared.ids`,
  `resolved(for:)` coerces unknown + retired ids (`agent-cat`/`agent-dog`) → `fox`. So old
  persisted sessions / configs referencing cat/dog render the default, never crash.
- **`AgentTool.defaultAppearanceId`**: claude-code→`fox`, codex→`wolf`.
- Each creature ships `Sources/AgentPets/Resources/Pets/<id>/{<clip>.png, manifest.json}`
  (state-keyed, square 128px-ish cells) + a `.copy("Resources/Pets/<id>")` in `Package.swift`.
- Dashboard appearance pickers (`PetDetailView`, `DefaultsView` default + per-tool) use the
  shared category-grouped `AppearancePicker` (in `DashboardTheme.swift`) driven by
  `PetRoster.grouped()`. Sidebar glyphs via `DT.emoji` → `PetRoster.icon(for:)`.

### Adding a new creature (mechanical)
1. Get the source sheet into `downloads/<pack>/` (gitignored). **CC0 OpenGameArt packs are
   directly downloadable** (scrape the `.zip`/PNG link off the content page, `curl` it — see how
   the wild-animals pack was fetched). **itch.io packs are NOT headlessly fetchable** (downloads
   need a per-file `upload_id` from the authenticated flow) — drop those zips in manually.
2. Inspect frame layout (`python3 -c "from PIL import Image;print(Image.open('X').size)"`; count
   transparent-column gaps for frames).
3. Write `scripts/sprite_recipes/<id>.json`. Two modes: **per-clip-file** (each clip has its own
   `source` strip + `frames`) or **grid** (shared top-level `source` + `frameWidth/Height`, each
   clip has `row`+`frames`). Map all 8 states via the fallback ladder. Keep all clips the SAME
   source cell size (verify checks `width == frames * frameWidth`); drop odd-sized clips.
   Pre-process if needed: chroma-key magenta → alpha, GIF → strip, assemble individual frames.
4. `python3 scripts/slice_sprites.py scripts/sprite_recipes/<id>.json` (run from repo root) →
   writes square-padded strips + `manifest.json`.
5. Add `.copy("Resources/Pets/<id>")` to Package.swift; add the roster.json entry; add a
   CREDITS.md row.
6. `./scripts/verify_runtime_assets.sh` + `swift test` green. Screenshot-gate on an awake display.

### Caveats / known limitations
- **All sprites are CC0 OpenGameArt** (authors in `CREDITS.md`). The itch packs originally
  scouted (LuizMelo/Admurin/0x72) were NOT used — itch downloads aren't scriptable headlessly;
  equivalent variety was sourced from CC0 OGA direct-zip packs instead.
- **Live on-screen screenshot pending:** this session's display was asleep (`screencapture`
  returned black), so each creature's art was verified via sliced-strip **contact sheets** (full
  bodies, square cells, no clipping) rather than a live overlay capture. Render math is unchanged
  from the already-verified cat/dog path (128px cell → 72pt panel), so no new clipping risk — but
  do a quick live visual pass on an awake display when convenient.
- **`./script/build_and_run.sh --verify`** is flaky in this env (the `open -n` bundle launch
  sometimes doesn't bind 47771 / display asleep); the bare binary `.build/debug/AgentPets` binds
  reliably. Use it for live testing: `nohup .build/debug/AgentPets & ; poll lsof :47771`.
- **Bundle size:** the committed sprite strips total ~9.5M (square-padded, 2–4× upscaled PNGs).
  Future optimization: lower per-creature `outputScale` or run `pngcrush`/`oxipng`.

## Resume Checklist

1. Read this file and `docs/superpowers/agent-pets-progress-tracker.md`.
2. Run `git status --short --branch`.
3. Run the verification queue above before claiming the fixes are complete.
4. If verification fails, fix the failing item before proceeding to any new product work.
