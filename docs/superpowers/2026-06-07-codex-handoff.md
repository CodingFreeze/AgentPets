# Codex Handoff — Agent Pets

Date: 2026-06-07
Purpose: Orient a fresh agent (Codex) taking over this project. Pairs with `AGENTS.md` (commands +
invariants) and `2026-06-07-followups.md` (backlog + caveats).

## Current state (as of handoff)

`main` is green and shippable:
- `swift test` → **196 tests, 0 failures**
- `./scripts/verify_runtime_assets.sh` → "runtime assets verified" + "verified 12 roster creatures"
- `git diff --check` → clean
- Last finish pass closed the live roster screenshot gate, max-scale reaction clipping risk, global
  sound toggle wiring, scale automation, and `build_and_run.sh --verify` fallback.
- Recent milestones merged: **Dashboard v1** (menu-bar SwiftUI control surface) and
  **Pet Roster & Sprites** (data-driven 12-creature pixel roster replacing cat/dog).

The remaining open items are packaging/signing decisions and optional roster/quality expansion, not
breakage. Everything actionable is in `2026-06-07-followups.md`.

## Repo map

```
Package.swift                       4 targets; per-folder .copy resources (one per pet)
AGENTS.md                           agent entry point (read first)
CREDITS.md                          sprite pack attributions (all CC0)
scripts/
  slice_sprites.py                  grid+per-file sprite slicer (square-pad, NEAREST upscale)
  test_slice_sprites.py             slicer self-test (Pillow)
  sprite_recipes/<id>.json          one recipe per pet (drives the slicer)
  verify_runtime_assets.sh          roster-driven asset verification
  fetch_assets.sh                   (re)download CC0 source packs into downloads/
downloads/                          gitignored raw third-party packs (NOT committed)
Sources/
  AgentPetsCore/                    pure logic (tested)
    Models/         PetSession, PetAppearance, PetRoster, AgentTool, AgentPetState,
                    PetConfigModels, PetAnimationManifest, ...
    Config/         PetConfigLoader, PetConfigResolver, PetConfigWriter
    Stores/         SessionStore (plain class; mutate via methods + notification)
    Hooks/          hook event -> state mapping, done-linger / long-running evaluators
    MCP/            MCPToolPlanner
    Resources/      roster.json   (pet roster metadata; Bundle.module)
  AgentPets/                        the macOS app (NOT unit-tested; verify via build+runtime)
    App/            AppDelegate, MenuBarController, DashboardWindowController
    Dashboard/      DashboardModel, DashboardView, PetSidebarView, PetDetailView,
                    PetStageView, DefaultsView, DashboardTheme (DT + AppearancePicker)
    Views/          PetView, AnimatedSpriteView (PetSpriteCatalog, SpriteFrameView) — FRAGILE
    Services/       PetPanelManager, AudioManager, LocalStatusServer, LongRunningMonitor,
                    DoneLingerMonitor, AgentPetsNotifications
    Resources/Pets/<id>/  sliced strips + manifest.json (committed; one .copy each in Package.swift)
  AgentPetsCLI/     agent-pets (spawn/set/scale/run/lineup/list/remove, hook driver, install-hooks)
  AgentPetsMCP/     agent-pets-mcp (set_status, set_pet)
docs/superpowers/   specs/, plans/, trackers, handoffs, this file
```

## How the pieces connect

1. **State in:** a Claude/Codex hook (or the CLI `run` wrapper, or MCP `set_status`, or the HTTP
   API) reports an event → `AgentStateMapper` → `SessionStore` mutation → posts
   `.agentPetsStoreChanged`.
2. **Overlay:** `PetPanelManager` observes the notification, syncs one transparent always-on-top
   `NSPanel` per pet; `PetView` → `AnimatedSpriteView` renders the pet's `manifest.json` clip for
   the current state, with per-pet `.scaleEffect`.
3. **Dashboard:** menu-bar 🐾 → `DashboardWindowController` hosts `DashboardView`. `DashboardModel`
   (the only `ObservableObject`) bridges `SessionStore` ↔ SwiftUI via the same notification. Edits
   go through `SessionStore` + a notification post — identical to the API path, so overlay and
   dashboard stay in sync both ways. Defaults write `~/Library/Application Support/AgentPets/
   config.json` via `PetConfigWriter`; timing changes live-apply to the monitors.
4. **Config resolution** (`PetConfigResolver`): override > project `.agentpets.json` > per-tool
   default > global default > tool builtin (`AgentTool.defaultAppearanceId`: claude-code→fox,
   codex→wolf) > fallback (`fox`). `PetAppearance.resolved(for:)` coerces unknown ids → `fox`.
5. **Sprites:** data-driven roster. `roster.json` lists ids/metadata; each pet has a folder of
   square strip PNGs + a state-keyed `manifest.json`, produced by `slice_sprites.py` from a recipe.
6. **Scale automation:** dashboard scale and `POST /v1/pets/<id>/scale` / `agent-pets scale` all
   use `SessionStore.updateScale`, so the 0.7–1.6 clamp is shared.

## Conventions you should keep

- TDD for Core logic (write the failing XCTest first). App/SwiftUI: build + runtime + screenshot.
- Files focused/small; follow existing patterns; don't restructure unrelated code.
- Vendored sliced strips are the source of truth; `downloads/` is throwaway (gitignored).
- When you change overlay rendering or add a pet, do the **screenshot gate** (see follow-ups for the
  latest capture notes).

## Tooling notes

- Slicer needs Python 3 + Pillow (`pip3 install Pillow`).
- `screencapture -x` returns all-black if the display is asleep — wake it first or run on a real
  session, otherwise visual verification is impossible.
- `git` interactive flags unsupported in the headless harness; use `gh` for GitHub if needed (no
  remote configured currently — work is local-only).
