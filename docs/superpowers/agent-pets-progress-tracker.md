# Agent Pets Progress Tracker

Updated: 2026-06-07 (Codex finish pass)

## Current Objective

Keep Agent Pets shippable after Claude/Cursor work; close the highest-priority verification and
polish gaps while preserving the fragile overlay invariants.

## Coordination

- Ruflo swarm: `swarm-1780727005179-eg1rqq`
- Ruflo lanes: `overlay-windowing`, `api-cli`, `assets-audio`
- Executor: Codex edits files, runs builds/tests, and verifies behavior.

## Status

| Lane | Status | Notes |
|------|--------|-------|
| Cursor delta review | Complete | Reviewed `d4c77bd..HEAD` with three read-only review agents plus local verification. |
| Resource packaging | Complete | Runtime bundle has `0` download files and is `220K` after clean staging. |
| Verify/background launch | Complete | `--verify` launches via `open -n`, waits for API, and leaves `AgentPets` listening on `127.0.0.1:47771`. |
| Overlay positioning | Complete | Persisted positions are validated; drag writes are debounced through snap/final persist. |
| API/CLI polish | Complete | `lineup --edge/--spacing` added; `run` launch/final-update handling tightened. |
| Docs/handoff | Complete | Tracker and handoff docs exist; verification details are recorded here. |
| Animation/audio polish planning | Complete | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md`; scope is sprite strips, manifests, quiet error sound, and verification. |
| Complete pet experience planning | Complete | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-complete-experience.md`; execute only after animation/audio polish is verified. |
| Animation/audio polish | Complete | Tests pass (87/0), assets verified, bundle clean at 1.1M; sprite strips (6 clips × 2 appearances), manifests wired, error.aiff at volume 0.16 confirmed in bundle; manual visual/sound confirmation remains a human check. |
| M2 Claude hooks + config | Complete | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-m2-claude-hooks-config.md`; hook driver, installer, layered config, state mapper, long_running timer. 138 tests, 0 failures; full hook lifecycle smoke verified; installer round-trip verified. |
| M3 Codex + MCP | Complete | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-m3-codex-mcp.md`. 178 tests, 0 failures; combined live smoke green (Codex coarse, registry, MCP set_status, done-linger, 204 headers). Codex rich hooks: mapper supports `PermissionRequest` (Codex 0.125 hooks confirmed); automated `--codex` installer DEFERRED (spike doc). MCP ships `set_status` + `set_pet`. Also folded in 4 deferred M2-review items + a pet hover/grab cursor feature. |
| Pet Roster & Sprites | Complete | Plan: `docs/superpowers/plans/2026-06-06-pet-roster-sprites.md`; branch `feature/pet-roster-sprites`. Replaced agent-cat/agent-dog with a **data-driven 12-creature pixel roster** (fox*default*/wolf/bear/deer/rabbit/boar/parrot + slime/mushroom/eye + ice-spirit + robot) spanning animal/creature/monster/object. Reusable `scripts/slice_sprites.py` (dual-mode grid+per-file, square-pad) + per-creature recipes in `scripts/sprite_recipes/`. New Core `roster.json` + `PetRoster`; `PetAppearance` roster-driven, fox default, legacy-id coercion (`AgentTool` builtins → fox/codex-wolf). Category-grouped dashboard picker. All sprites **CC0 OpenGameArt** (see `CREDITS.md`). **192 tests, 0 failures**; `git diff --check` clean; `verify_runtime_assets.sh` → "verified 12 roster creatures"; slicer self-test green. Art first verified via sliced-strip contact sheets; live on-screen capture completed in Codex finish pass. itch-only packs (LuizMelo/Admurin/0x72) NOT used — itch downloads aren't headlessly fetchable; sourced equivalent variety from CC0 OGA direct-zip packs instead. Pets bundle ~9.5M (PNG strips; future: lower outputScale / pngcrush). |
| Dashboard v1 | Complete | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-dashboard-v1.md`; branch `feature/dashboard-v1` (17 commits, merged to main). Menu-bar 🐾 → SwiftUI NavigationSplitView dashboard editing live pets (name/appearance/tool/state/size/per-pet sound) + global defaults, in-process binding `SessionStore` via `.agentPetsStoreChanged`. New back-compat `PetSession.scale`/`soundEnabled`; `PetConfigWriter`; live PetStageView (real `AnimatedSpriteView`). **187 tests, 0 failures**; `git diff --check` clean; `verify_runtime_assets` ok; `build_and_run.sh --verify` EXIT=0 (listener bound). Scale-extremes screenshot gate PASSED — done/error/waiting@1.6 + coding@0.7 full-bodied, no clipping (`/tmp/pets-crop.png`). Two-stage subagent review per task + final review; 1 blocker found+fixed (done-linger default 8→60). The known v1 reaction-bounce and global sound toggle gaps were resolved in the Codex finish pass. |
| Codex finish pass | Complete | Closed the top follow-ups from `2026-06-07-followups.md`: live roster screenshot gate on an awake display, max-scale reaction scale cap without changing the 0.7–1.6 clamp, global sound config wiring, optional `SpawnPetRequest.soundEnabled`, `POST /v1/pets/<id>/scale` + `agent-pets scale`, and `build_and_run.sh --verify` fallback to the bare binary. **196 tests, 0 failures** after changes; packaged app launched and CLI smoke passed (`spawn`, `scale`, `set`, `list`, `remove`). Visual captures: `/tmp/agentpets-roster-*.png` plus wider max-scale recaptures `/tmp/agentpets-roster-wide-*.png`. |

## Review Findings Being Addressed

1. App bundle included raw `downloads` folders and zips.
2. `./script/build_and_run.sh --verify` returned success without keeping the app available for CLI smoke.
3. Persisted/offscreen positions and main-screen-only snap were fragile on multi-monitor setups.
4. Dragging wrote JSON position data on every window move event.
5. CLI `lineup` ignored arguments and `run` swallowed final state update failures.
6. Verification docs had stale claims and whitespace issues.

## Verification Queue

- `swift test` — passed, 196 XCTest tests, 0 failures.
- `git diff --check` — passed, no whitespace errors.
- `./scripts/verify_runtime_assets.sh` — passed, 12 roster creatures verified.
- `python3 scripts/test_slice_sprites.py` — passed, 4 slicer tests.
- `./script/build_and_run.sh --verify` — passed.
- CLI smoke against the app launched by `--verify` — passed (`spawn`, `scale`, `set`, `list`, `remove`).
- Visual screenshot gate — passed on live overlay captures for 12 roster creatures at 0.7 and 1.6 scale across idle/coding/waiting/done/error.

## CLI Smoke Commands

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id smoke-fix --name SmokeFix --state coding --appearance agent-dog
.build/debug/agent-pets scale smoke-fix 1.6
.build/debug/agent-pets set smoke-fix done --message "fixed"
.build/debug/agent-pets run --id smoke-run --name SmokeRun -- /bin/sh -c 'exit 3'
printf 'run-exit=%s\n' "$?"
.build/debug/agent-pets lineup --edge right --spacing 12
.build/debug/agent-pets list
.build/debug/agent-pets remove smoke-fix
.build/debug/agent-pets remove smoke-run
```
