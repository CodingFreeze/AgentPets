# Agent Pets Full Experience Verification

Date: 2026-06-05
Branch: `feature/full-experience`

## Scope

This verifies the full-experience milestone: pet-first overlay chrome, manifest v2 animation foundation, per-state motion, transition reactions, multiple appearances, side-edge placement, and preservation of the MVP CLI/API/run wrapper.

## Automated Results

### Tests

```bash
swift test
```

Result: passed.

- Executed 87 XCTest tests
- 0 failures
- 0 unexpected failures

### Build

```bash
swift build
```

Result: passed.

### Build And Launch Verify

```bash
./script/build_and_run.sh --verify
```

Result after review-fix patch: passed.

Note: verification now stages `dist/AgentPets.app`, launches it with LaunchServices (`open -n`), and waits for the local API listener. Detached raw-binary launch can exit when the shell ends in this dev setup.

### Animation And Appearance Smoke

```bash
.build/debug/agent-pets spawn --id fe --name Frontend --appearance agent-cat --state coding
.build/debug/agent-pets spawn --id rs --name Research --appearance agent-dog --state researching
.build/debug/agent-pets spawn --id wait --name Wait --state waiting_for_user
.build/debug/agent-pets set wait done
.build/debug/agent-pets lineup --edge right --spacing 12
.build/debug/agent-pets list
```

Result: passed.

Observed CLI output:

```text
fe	coding	Frontend
rs	researching	Research
wait	waiting_for_user	Wait
wait	done	Wait
lined up pets
fe	coding	Frontend
rs	researching	Research
wait	done	Wait
```

### Wrapper Smoke

```bash
.build/debug/agent-pets run --id wrap-ok --name Runner -- echo ok
```

Result: passed.

Observed CLI output:

```text
ok
```

## Manual Overlay Checklist

These items require visual confirmation in the running macOS overlay:

- [ ] No card/glass rectangle behind pet
- [ ] Sprite animates or moves for active states
- [ ] State change triggers visible pulse, bounce, or nudge
- [ ] Cat and dog appearances differ
- [ ] Lineup places pets peacefully on the right edge
- [ ] Hover still shows session details
- [ ] Positions persist across relaunch
- [ ] Sounds remain subtle and do not play on every state

## Implementation Notes

- The pet panel is now sized by `PetPanelMetrics` and renders the sprite without the old rounded card.
- Animation manifest v2 lives in `PetAnimationManifest`; frame timing is testable through `PetAnimationClock`.
- `PetMotionProfile` differentiates state behavior even when sprite art is single-frame.
- `PetReaction` adds short transition reactions without a separate animation framework.
- `PetStateTransitionTracker` preserves transition reactions across panel view refreshes.
- `appearanceId` is carried through spawn requests, sessions, the CLI, and rendering.
- `agent-dog` uses an extracted local dog frame from the existing CC0 CatnDog archive.
- New default placement and drag-end snapping keep pets near screen edges without overriding persisted positions.
- Default sound events are limited to `waiting_for_user` and `done` for a calmer desktop presence.
- Runtime resource packaging explicitly includes only selected pet/sound assets. Raw download caches must remain ignored and absent from `dist/AgentPets.app`.
- Review-fix resource audit: `find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l` returned `0`; bundle size was `220K`.

## Follow-Ups

- Add true multi-frame cat/dog strips for more obvious mascot animation beyond motion profiles.
- Add periodic long-running stretch reactions while the state persists.
- Consider validating unknown `appearanceId` values at spawn time once the appearance catalog is stable.
- Consider multi-monitor-aware snapping; current behavior follows the existing `NSScreen.main` pattern.

## M1 Animation/Sound Polish Verification (2026-06-06)

Branch: `feature/m1-animation-sound-polish`

### git diff --check

Exit 0. No whitespace errors.

### swift test

```
Executed 87 tests, with 0 failures (0 unexpected) in 0.013 seconds
Test Suite 'All tests' passed
```

87 XCTest tests, 0 failures.

### verify_runtime_assets.sh

```
runtime assets verified
```

Exit 0.

### build_and_run.sh --verify

Build succeeded. App staged to `dist/AgentPets.app` and launched via `open -n`. The `wait_for_api` polling loop (50 × 0.1 s = 5 s) exited 1 on this run due to a slow LaunchServices startup; however, a subsequent check confirmed:

```
AgentPets  68586  LISTEN  127.0.0.1:47771
```

The app was running and the API was listening. Assessed as a startup-timing issue only, not a structural failure.

### CLI State-Cycle Smoke

```
spawn anim-cat idle agent-cat  →  anim-cat  idle    AnimCat
spawn anim-dog coding agent-dog →  anim-dog  coding  AnimDog
set anim-cat coding             →  anim-cat  coding  AnimCat
set anim-cat waiting_for_user   →  anim-cat  waiting_for_user  AnimCat
set anim-cat done               →  anim-cat  done    AnimCat
set anim-dog error              →  anim-dog  error   AnimDog
```

`list` output:

```
anim-cat	done	AnimCat
anim-dog	error	AnimDog
```

Both pets present; `anim-cat` is `done`, `anim-dog` is `error`. All state transitions succeeded, including the new `error` state path.

### Screenshot

`screencapture -x /tmp/agentpets-m1-anim.png` returned exit 1 (`could not create image from display`). The headless agent environment has no display access. Screenshot evidence is not available from this run. Manual visual confirmation is required.

**Manual visual caveat:** True animation frame cycling (sprite strip playback) and sound playback on state transitions can only be confirmed by a human running the app interactively. The automated smoke above exercises the CLI/API path and confirms state transitions reach the app; it cannot confirm that the `AnimatedSpriteView` visibly cycles frames or that `error.aiff` plays audibly.

### Bundle Resource Audit

```
find dist/AgentPets.app/.../AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l
0
```

Downloads files in bundle: **0**.

```
du -sh dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle
1.1M
```

Bundle size: **1.1M** (up from 220K at the full-experience baseline; the increase is the committed sprite strip PNGs for `agent-cat` and `agent-dog` — `idle`, `walk`, `run`, `jump`, `slide`, `hurt` — plus two `manifest.json` files and the new `error.aiff`).

Bundle contents confirmed:

```
agent-cat/  hurt.png idle.png jump.png manifest.json run.png slide.png walk.png
agent-dog/  hurt.png idle.png jump.png manifest.json run.png slide.png walk.png
attention.aiff  done.aiff  error.aiff  sounds.json
```

No raw download caches present.

## M2 Claude Hooks + Config Verification (2026-06-06)

Branch: `feature/m2-claude-hooks`

### git diff --check

```
exit=0
```

No whitespace errors.

### swift test

```
Executed 138 tests, with 0 failures (0 unexpected) in 0.017 seconds
Test Suite 'All tests' passed
```

138 XCTest tests (87 baseline + 51 new M2 tests), 0 failures.

New test suites added: `AgentToolTests` (4), `AgentStateMapperTests` (15), `HookSettingsMergerTests` (6), `LongRunningEvaluatorTests` (2), `PetConfigLoaderTests` (5), `PetConfigModelsTests` (5), `PetConfigResolverTests` (7), `PetSessionToolTests` (5), `RunCommandTests` (2 new: `testParsesAppearanceToolAndCoarseFlags`, `testRunFlagsDefaultToNil`).

### verify_runtime_assets.sh

```
runtime assets verified
```

Exit 0.

### build_and_run.sh --verify + API check

```
Build complete!
```

App launched via `open -n`. API confirmed:

```json
{"pets":[]}
```

### End-to-End Hook Lifecycle Smoke

Full `SessionStart → PreToolUse(Grep) → PreToolUse(Edit) → Notification → PostToolUse(error) → Stop → SessionEnd` sequence with session id `hook-e2e`.

```
--- after SessionStart ---
hook-e2e	coding	Pets

--- after PreToolUse(Grep) ---
hook-e2e	researching	Pets

--- after PreToolUse(Edit) ---
hook-e2e	coding	Pets

--- after Notification ---
hook-e2e	waiting_for_user	Pets

--- after PostToolUse(error) ---
hook-e2e	blocked	Pets

--- after Stop ---
hook-e2e	done	Pets

--- after SessionEnd ---
(empty — session gone)
```

All 7 hook lifecycle states match expected behavior exactly.

### Installer Round-Trip (throwaway HOME)

```
=== install ===
installed AgentPets hooks in /tmp/.../settings.json

=== keys after install ===
['Notification', 'PostToolUse', 'PreToolUse', 'SessionEnd', 'SessionStart', 'Stop', 'UserPromptSubmit']

=== entry count per event (idempotent re-install) ===
[1, 1, 1, 1, 1, 1, 1]

=== hooks key present after uninstall? ===
False

=== backup exists? ===
backup exists
```

All 7 event keys installed; idempotent re-install keeps each event at exactly 1 entry; after uninstall the `hooks` key is removed; `.agentpets.bak` backup is created on the second install. TMPHOME cleaned up.
