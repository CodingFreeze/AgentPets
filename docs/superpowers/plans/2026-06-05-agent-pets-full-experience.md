# Agent Pets Full Experience Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use `superpowers:subagent-driven-development` (recommended) or `superpowers:executing-plans`. Use `superpowers:test-driven-development` for every task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Evolve the verified MVP into a pet-first macOS companion: transparent side-of-screen mascots with real per-state animation, transition reactions, and multiple pet looks—without glass/card chrome or deep Claude integration yet.

**Architecture:** Keep the existing split (`AgentPetsCore` models + `SessionStore`, `AgentPets` overlay, `agent-pets` CLI). Add a testable animation layer in Core (manifest schema, frame timing, reaction rules) and thin SwiftUI views that render sprites only. Session updates still flow `CLI/API → SessionStore → PetPanelManager → PetView`.

**Tech Stack:** SwiftPM, SwiftUI, AppKit, existing CC0 sprite assets, XCTest. No new runtime dependencies.

**Explicitly deferred:** Claude Code log parsing, MCP server, glass/card HUD, marketplace, background daemon.

---

## Prerequisites (read before coding)

- `agent-pets-project-brief.md`
- `docs/superpowers/agent-pets-mvp-verification.md`
- `docs/superpowers/specs/2026-06-05-agent-pets-overlay-mvp-design.md` (baseline architecture)
- Create before Phase 1 execution: `docs/superpowers/specs/2026-06-05-agent-pets-full-experience-design.md` (animation manifest v2, reaction rules, appearance model—1–2 pages)

**Baseline verified:** 26 XCTest cases, overlay/API/CLI/run wrapper, `PetStateVisualStyle`, position persistence, hover details.

---

## Target File Structure (additions / changes)

```text
docs/superpowers/specs/2026-06-05-agent-pets-full-experience-design.md   # create in Phase 0
Sources/AgentPetsCore/Models/PetAppearance.swift                        # appearance id enum + defaults
Sources/AgentPetsCore/Models/PetAnimationManifest.swift                   # manifest v2 types (frames, fps, loop)
Sources/AgentPetsCore/Models/PetMotionProfile.swift                       # per-state motion + reaction amplitudes
Sources/AgentPetsCore/Animation/PetAnimationClock.swift                   # deterministic frame index (testable)
Sources/AgentPetsCore/Animation/PetReaction.swift                         # reaction kind + intensity
Sources/AgentPetsCore/Animation/PetAnimationResolver.swift               # state → clip + overlay reactions
Sources/AgentPets/Views/PetView.swift                                     # slim: sprite + optional badge
Sources/AgentPets/Views/AnimatedSpriteView.swift                          # replaces static SpriteAnimationView logic
Sources/AgentPets/Views/PetMotionModifier.swift                           # SwiftUI scale/offset/bob from profile
Sources/AgentPets/Services/PetAnimationDriver.swift                       # Timer + state transition hooks
Sources/AgentPets/Resources/Pets/agent-cat/manifest.json                  # v2: per-state sheets/clips
Sources/AgentPets/Resources/Pets/agent-dog/manifest.json                  # second appearance
Sources/AgentPets/Resources/Pets/agent-dog/*.png                            # CC0 frames (slice from CatnDog or idle variants)
Sources/AgentPetsCLI/main.swift                                           # spawn --appearance, set appearance
Tests/AgentPetsCoreTests/PetAnimationManifestTests.swift
Tests/AgentPetsCoreTests/PetAnimationClockTests.swift
Tests/AgentPetsCoreTests/PetAnimationResolverTests.swift
Tests/AgentPetsCoreTests/PetMotionProfileTests.swift
Tests/AgentPetsCoreTests/PetAppearanceTests.swift
docs/superpowers/agent-pets-full-experience-verification.md               # final checklist
```

---

## Phase Overview (parallel execution map)

| Phase | Focus | Depends on | Parallel with |
|-------|--------|------------|----------------|
| **0** | Design spec + branch | — | — |
| **1** | Pet-first chrome removal | 0 | 2 (schema only) |
| **2** | Animation manifest v2 + clock (Core, TDD) | 0 | 1 |
| **3** | State mascot clips + motion profiles | 2 | 5 (assets) |
| **4** | Transition reactions (grow/move) | 2, 3 | 6 (partial) |
| **5** | Multiple pet appearances | 2 | 3 |
| **6** | Side-of-screen UX polish | 1 | 4 |
| **7** | Verification + docs | 1–6 | — |

**Multiagent dispatch (recommended):**

1. **Agent A — Core animation:** Phase 2 → support Phase 3 frame resolver tests.
2. **Agent B — Pet-first UI:** Phase 1 → Phase 6 snap/lineup polish.
3. **Agent C — Assets:** Phase 5 asset slicing + manifest population (after manifest v2 merged).
4. **Agent D — Reactions:** Phase 4 after Phase 2 lands.
5. **Orchestrator:** Phase 0 spec, merge order, final Phase 7 verification.

Use `superpowers:using-git-worktrees` if agents edit concurrently.

---

## Phase 0: Design Spec & Branch

**Files:**
- Create: `docs/superpowers/specs/2026-06-05-agent-pets-full-experience-design.md`

- [ ] **Step 1: Document manifest v2** — fields: `appearanceId`, `clips[state]`, `frames`, `fps`, `loop`, optional `reaction` overrides.
- [ ] **Step 2: Document motion profiles** — map each `AgentPetState` to base motion (bob amplitude, period) and attention multiplier when `PetStateVisualStyle.emphasizesAttention`.
- [ ] **Step 3: Document reaction triggers** — on state change: `waiting_for_user`/`blocked`/`error` → scale pulse + lateral nudge; `done` → bounce; `coding`/`researching` → subtle drift; `long_running` → occasional stretch variant.
- [ ] **Step 4: Branch** — `feature/full-experience` from current main.

**Verification:** Spec exists; no code changes required yet.

---

## Phase 1: Pet-First Chrome Removal

**Goal:** Remove glass/card feel; pet is the UI.

**Files:**
- Modify: `Sources/AgentPets/Views/PetView.swift`
- Modify: `Sources/AgentPets/Services/PetPanelManager.swift` (panel size constants)
- Create: `Tests/AgentPetsCoreTests/PetPanelMetricsTests.swift` (pure layout constants if extracted)

**Tasks:**

- [ ] **Task 1.1 — Red: panel content metrics test**
  - Add test asserting target content size ≤ 96×96 sprite area + minimal badge inset (no 88×88 rounded rect padding budget).
  - Run: `swift test --filter PetPanelMetricsTests` → FAIL.

- [ ] **Task 1.2 — Green: strip card chrome**
  - Remove `RoundedRectangle` fill, heavy shadow, and always-visible name label from `PetView`.
  - Keep `StatusBadgeView` only for attention states (`emphasizesAttention == true`) or shrink to 8pt corner dot.
  - Name remains in `.help()` tooltip only (`PetSessionDisplayDetails`).

- [ ] **Task 1.3 — Green: shrink panel**
  - Reduce `petSize` in `PetPanelManager` to fit sprite + badge only (~80×88 or per spec).
  - Re-run lineup: existing `PetLineup.calculate` tests still pass; add one test if spacing constant changes.

**Verification:**
```bash
swift test
./script/build_and_run.sh --verify
# Manual: spawn one pet — no visible card/rectangle, only pixel sprite on desktop
```

**Commit:** `feat(ui): remove pet card chrome for sprite-first overlay`

---

## Phase 2: Animation Manifest v2 + Clock (Core)

**Goal:** Testable frame timing and manifest parsing; foundation for all animation work.

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetAnimationManifest.swift`
- Create: `Sources/AgentPetsCore/Animation/PetAnimationClock.swift`
- Create: `Tests/AgentPetsCoreTests/PetAnimationManifestTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetAnimationClockTests.swift`
- Modify: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json` (schema bump, still single-frame OK initially)

**Tasks:**

- [ ] **Task 2.1 — TDD manifest decode**
  - Test decode of clip with `file`, `frames`, `fps`, `loop`, `frameWidth`, `frameHeight`.
  - Test missing state falls back to `idle` clip.
  - Run: `swift test --filter PetAnimationManifestTests`

- [ ] **Task 2.2 — TDD clock**
  - `PetAnimationClock.frameIndex(at:elapsed:clip:)` wraps correctly, respects fps, handles `frames == 1`.
  - Run: `swift test --filter PetAnimationClockTests`

- [ ] **Task 2.3 — Wire manifest v2 in app bundle**
  - Update `agent-cat/manifest.json` to v2 shape (all states can still point at `idle.png` with `frames: 1` until Phase 3 art lands).

**Verification:**
```bash
swift test --filter 'PetAnimationManifestTests|PetAnimationClockTests'
swift build
```

**Commit:** `feat(animation): add manifest v2 and testable animation clock`

---

## Phase 3: State Mascot Clips & Motion Profiles

**Goal:** Each `AgentPetState` has distinct motion even before final art; coding/research/waiting feel different.

**Depends on:** Phase 2

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetMotionProfile.swift`
- Create: `Sources/AgentPetsCore/Animation/PetAnimationResolver.swift`
- Create: `Sources/AgentPets/Views/AnimatedSpriteView.swift`
- Create: `Sources/AgentPets/Views/PetMotionModifier.swift`
- Modify: `Sources/AgentPets/Views/PetView.swift` (use `AnimatedSpriteView`)
- Deprecate/remove inline catalog from `SpriteAnimationView.swift` (or replace file)
- Create: `Tests/AgentPetsCoreTests/PetMotionProfileTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetAnimationResolverTests.swift`
- Modify: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json` + new PNG strips as available

**Tasks:**

- [ ] **Task 3.1 — TDD motion profiles**
  - Map each state to `bobAmplitude`, `bobPeriod`, `driftX`, `glowOpacity` (numeric only in Core).
  - `waiting_for_user`, `blocked`, `error` have higher amplitudes than `idle`.
  - Run: `swift test --filter PetMotionProfileTests`

- [ ] **Task 3.2 — TDD resolver**
  - `PetAnimationResolver.clip(for:appearance:)` returns correct clip per state.
  - Run: `swift test --filter PetAnimationResolverTests`

- [ ] **Task 3.3 — AnimatedSpriteView**
  - Slice horizontal sprite sheets using `frameWidth` from manifest.
  - Drive frame index via `PetAnimationDriver` (Phase 4) or simple `TimelineView` for MVP of motion.

- [ ] **Task 3.4 — Art pass (minimal)**
  - Slice CC0 cat sheet into at least 3 clips: `idle` (2+ frames), `coding` (2+ frames), `waiting_for_user` (2+ frames).
  - Other states may reuse clips with different motion profiles until more art arrives.

**Parallel split (subagents):**
- **3a:** Core profiles + resolver tests
- **3b:** SwiftUI `AnimatedSpriteView` + sheet slicing
- **3c:** Asset slicing script update in `scripts/fetch_assets.sh` (optional)

**Verification:**
```bash
swift test
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id anim-demo --name Anim --state coding
.build/debug/agent-pets set anim-demo researching
.build/debug/agent-pets set anim-demo waiting_for_user
# Manual: visible frame change and/or bob differs per state
```

**Commit:** `feat(animation): per-state mascot clips and motion profiles`

---

## Phase 4: Transition Reactions (Grow / Move)

**Goal:** On state change, pet briefly scales or shifts to signal what the agent is doing or waiting for.

**Depends on:** Phase 2, Phase 3

**Files:**
- Create: `Sources/AgentPetsCore/Animation/PetReaction.swift`
- Create: `Sources/AgentPets/Services/PetAnimationDriver.swift`
- Modify: `Sources/AgentPets/Services/PetPanelManager.swift` (observe store updates)
- Modify: `Sources/AgentPets/Views/PetMotionModifier.swift`
- Create: `Tests/AgentPetsCoreTests/PetReactionTests.swift`

**Tasks:**

- [ ] **Task 4.1 — TDD reaction rules**
  - `PetReaction.forTransition(from:to:)` returns `.none`, `.pulse(scale:)`, `.nudge(x:y:)`, or `.celebrate`.
  - Examples: any → `waiting_for_user` = pulse; → `done` = celebrate; → `error` = pulse + nudge.

- [ ] **Task 4.2 — Driver hooks**
  - `PetAnimationDriver` listens to session `updatedAt` / state changes (inject from `AppDelegate` or panel sync).
  - Reaction decays over ~0.6s; does not stack annoyingly.

- [ ] **Task 4.3 — Compose with motion profile**
  - Base bob continues during reaction; reaction is multiplicative offset.

**Verification:**
```bash
swift test --filter PetReactionTests
# CLI rapid state changes:
.build/debug/agent-pets set anim-demo coding
.build/debug/agent-pets set anim-demo waiting_for_user
.build/debug/agent-pets set anim-demo done
```

**Commit:** `feat(animation): state transition reactions`

---

## Phase 5: Multiple Pet Appearances

**Goal:** Not just one cat with glow color—selectable mascot packs.

**Depends on:** Phase 2 (manifest v2)

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetAppearance.swift`
- Modify: `Sources/AgentPetsCore/Models/PetSession.swift` (`appearanceId: String`, default `agent-cat`)
- Modify: `Sources/AgentPetsCore/Models/APIModels.swift` (`SpawnPetRequest.appearanceId`)
- Modify: `Sources/AgentPetsCLI/main.swift` (`spawn --appearance agent-dog`)
- Create: `Sources/AgentPets/Resources/Pets/agent-dog/` (manifest + frames)
- Create: `Tests/AgentPetsCoreTests/PetAppearanceTests.swift`
- Modify: `Tests/AgentPetsCoreTests/PetSessionTests.swift`, `APICodingTests.swift`

**Tasks:**

- [ ] **Task 5.1 — TDD appearance model**
  - `PetAppearance` enum or validated string ids: `agent-cat`, `agent-dog`.
  - Spawn round-trip encodes `appearanceId`.

- [ ] **Task 5.2 — Resolver loads per-appearance bundle subdirectory**
  - `Pets/{appearanceId}/manifest.json`

- [ ] **Task 5.3 — Second pack**
  - Add dog frames from existing CC0 CatnDog source (document in `Resources/Pets/LICENSES.md`).

**Parallel with Phase 3** once Phase 2 is merged (asset agent vs animation agent).

**Verification:**
```bash
swift test --filter 'PetAppearanceTests|PetSessionTests|APICodingTests'
.build/debug/agent-pets spawn --id dog1 --name Dog --appearance agent-dog --state idle
.build/debug/agent-pets spawn --id cat1 --name Cat --appearance agent-cat --state idle
```

**Commit:** `feat(pets): multiple appearance packs via appearanceId`

---

## Phase 6: Side-of-Screen UX Polish

**Goal:** Peaceful default: pets rest on screen edge; lineup feels intentional; minimal distraction.

**Depends on:** Phase 1 (chrome removal)

**Files:**
- Modify: `Sources/AgentPetsCore/Models/LayoutModels.swift` (optional snap inset constants)
- Modify: `Sources/AgentPets/Services/PetPanelManager.swift` (`snapToEdge`, default spawn position)
- Modify: `Sources/AgentPets/App/AppDelegate.swift` (auto-lineup on first spawn optional flag)
- Modify: `Sources/AgentPetsCLI/main.swift` (`lineup --edge right` already exists—verify defaults)
- Create: `Tests/AgentPetsCoreTests/PetSnapTests.swift`

**Tasks:**

- [ ] **Task 6.1 — TDD snap-to-edge**
  - Given drag end position near right edge within threshold, snap x to lineup column.
  - Pure function in Core for testability.

- [ ] **Task 6.2 — Default spawn on right edge**
  - New pets without saved position spawn into right-edge stack (use `PetLineup.calculate` with index = count).

- [ ] **Task 6.3 — Peaceful defaults**
  - Reduce default sound volume or limit to `done` / `waiting_for_user` only (config in `sounds.json` metadata).
  - Menu item: "Line up pets" calls existing `lineUp`.

**Verification:**
```bash
swift test --filter 'LayoutTests|PetSnapTests'
.build/debug/agent-pets spawn --id p1 --name One --state idle
.build/debug/agent-pets spawn --id p2 --name Two --state idle
.build/debug/agent-pets lineup --edge right
```

**Commit:** `feat(ux): side-edge spawn, snap, and peaceful defaults`

---

## Phase 7: Verification & Ship Readiness (no Claude deep integration)

**Files:**
- Create: `docs/superpowers/agent-pets-full-experience-verification.md`

- [ ] **Step 1: Full test suite**
```bash
swift test
```

- [ ] **Step 2: Build + launch**
```bash
./script/build_and_run.sh --verify
```

- [ ] **Step 3: Animation + appearance smoke**
```bash
.build/debug/agent-pets spawn --id fe --name Frontend --appearance agent-cat --state coding
.build/debug/agent-pets spawn --id rs --name Research --appearance agent-dog --state researching
.build/debug/agent-pets spawn --id wait --name Wait --state waiting_for_user
.build/debug/agent-pets set wait done
.build/debug/agent-pets lineup --edge right
.build/debug/agent-pets list
```

- [ ] **Step 4: Wrapper unchanged**
```bash
.build/debug/agent-pets run --id wrap-ok --name Runner -- echo ok
```

- [ ] **Step 5: Manual checklist** (record in verification doc)
```text
[ ] No card/glass rectangle behind pet
[ ] Sprite animates (not static single frame for coding/waiting)
[ ] State change triggers visible reaction (pulse/bounce/nudge)
[ ] Cat and dog appearances differ
[ ] Lineup places pets peacefully on right edge
[ ] Hover still shows session details
[ ] Positions persist across relaunch
[ ] Sounds subtle and not on every state
```

- [ ] **Step 6: Code review** — `superpowers:requesting-code-review` against this plan.

**Commit:** `docs: record full experience verification`

---

## Handoff Prompt (paste into execution chat)

```text
Implement Agent Pets full experience in /Users/abdullahrana/Documents/Pets.

Read first:
- docs/superpowers/plans/2026-06-05-agent-pets-full-experience.md
- docs/superpowers/specs/2026-06-05-agent-pets-full-experience-design.md (create if missing)
- docs/superpowers/agent-pets-mvp-verification.md

Use superpowers:subagent-driven-development and TDD per task.

Constraints:
- Pets first: no glass/card chrome; sprite is the UI.
- Prioritize mascot animation + UX polish over Claude parsing/MCP.
- Small incremental commits; do not redesign API or windowing.
- Keep loopback-only local API.

Parallel agents:
- Core animation (Phases 2–4)
- UI chrome + edge UX (Phases 1, 6)
- Assets/appearances (Phase 5)

Finish with docs/superpowers/agent-pets-full-experience-verification.md and all tests green.
```

---

## Success Criteria

| ID | Criterion |
|----|-----------|
| FE-1 | Pet renders without card/glass background; transparent panel |
| FE-2 | At least 3 states show distinct animation or motion (not only badge/glow) |
| FE-3 | State transitions trigger short scale/move reactions |
| FE-4 | Two appearances (`agent-cat`, `agent-dog`) selectable at spawn |
| FE-5 | Default spawn/lineup places pets on screen edge peacefully |
| FE-6 | All XCTest tests pass; MVP CLI/API/run wrapper still work |
| FE-7 | No Claude log parser or MCP in this milestone |

---

## Risk Notes

- **Asset scarcity:** CC0 pack may lack 8 unique poses—use motion profiles + reactions to differentiate states until better art ships.
- **Timer vs TimelineView:** Prefer `TimelineView` or display-link wrapper for testability; keep frame math in Core.
- **Panel size regression:** Shrinking panels affects saved positions—bump layout version or accept one-time user repositioning (document in verification).
