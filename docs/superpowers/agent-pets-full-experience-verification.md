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

Result: passed.

Note: verification now launches the freshly staged app binary directly from `dist/AgentPets.app/Contents/MacOS/AgentPets`. LaunchServices `open -n dist/AgentPets.app` proved unreliable in this dev setup because the app process started without the local API listener appearing.

### Animation And Appearance Smoke

```bash
.build/debug/agent-pets spawn --id fe --name Frontend --appearance agent-cat --state coding
.build/debug/agent-pets spawn --id rs --name Research --appearance agent-dog --state researching
.build/debug/agent-pets spawn --id wait --name Wait --state waiting_for_user
.build/debug/agent-pets set wait done
.build/debug/agent-pets lineup --edge right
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

## Follow-Ups

- Add true multi-frame cat/dog strips for more obvious mascot animation beyond motion profiles.
- Add periodic long-running stretch reactions while the state persists.
- Consider validating unknown `appearanceId` values at spawn time once the appearance catalog is stable.
- Consider multi-monitor-aware snapping; current behavior follows the existing `NSScreen.main` pattern.
