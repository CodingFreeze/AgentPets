# Agent Pets Full Experience — Design Spec

**Date:** 2026-06-05  
**Branch:** `feature/full-experience`  
**Status:** Approved for Phase 1+ implementation  
**Baseline:** MVP overlay verified (26 XCTest cases, `PetStateVisualStyle`, position persistence)

---

## Product Direction

| In scope (this milestone) | Out of scope (deferred) |
|---------------------------|-------------------------|
| Pet-first UI: sprite is the product | Glass/card chrome, HUD panels |
| Transparent overlay at screen edge | Deep Claude Code log parsing |
| Per-state sprite clips + motion | MCP server, marketplace |
| Transition reactions (pulse, nudge, bounce) | Background daemon |
| Multiple `appearanceId` packs (`agent-cat`, `agent-dog`) | Always-visible name labels |

**UX intent:** Each pet sits peacefully on the side of the screen—no visible card, rectangle, or heavy shadow. Name and details live in tooltip (`PetSessionDisplayDetails`). Badge appears only when `PetStateVisualStyle.emphasizesAttention` is true (corner dot, not a card). Richer “fun” motion comes from clips, bob profiles, and short transition reactions—not from UI chrome.

**Data flow (unchanged):** `CLI/API → SessionStore → PetPanelManager → PetView`.

---

## Animation Manifest v2

Replaces MVP `animations` key with `clips`. One JSON per appearance under `Resources/Pets/{appearanceId}/manifest.json`.

### Top-level fields

| Field | Type | Required | Notes |
|-------|------|----------|-------|
| `appearanceId` | string | yes | Stable id, e.g. `agent-cat`. Must match directory name. |
| `displayName` | string | yes | Human label for CLI/menu. |
| `frameWidth` | int | yes | Single frame width in pixels (sheet slicing). |
| `frameHeight` | int | yes | Single frame height in pixels. |
| `scale` | number | no | Render scale (default `3`). |
| `clips` | object | yes | Map of `AgentPetState.rawValue` → clip. |
| `defaultClip` | string | no | Fallback state key (default `idle`). |

### Clip object (`clips[state]`)

| Field | Type | Required | Notes |
|-------|------|----------|-------|
| `file` | string | yes | PNG filename relative to appearance folder (horizontal strip). |
| `frames` | int | yes | Frame count in strip (`1` = static). |
| `fps` | number | yes | Playback rate. |
| `loop` | bool | no | Default `true`. `false` for one-shot clips (e.g. celebrate). |
| `reaction` | object | no | Optional per-clip override for transition reactions (see below). |

### Example (v2)

```json
{
  "appearanceId": "agent-cat",
  "displayName": "Agent Cat",
  "frameWidth": 64,
  "frameHeight": 64,
  "scale": 3,
  "defaultClip": "idle",
  "clips": {
    "idle": { "file": "idle.png", "frames": 4, "fps": 6, "loop": true },
    "coding": { "file": "paw.png", "frames": 6, "fps": 8, "loop": true },
    "researching": { "file": "walk.png", "frames": 8, "fps": 7, "loop": true },
    "waiting_for_user": { "file": "alert.png", "frames": 4, "fps": 10, "loop": true },
    "done": { "file": "jump.png", "frames": 6, "fps": 10, "loop": false },
    "blocked": { "file": "scared.png", "frames": 4, "fps": 8, "loop": true },
    "error": { "file": "scared.png", "frames": 4, "fps": 12, "loop": true },
    "long_running": { "file": "walk.png", "frames": 8, "fps": 5, "loop": true }
  }
}
```

### Parsing rules (Core, testable)

1. Missing state → use `defaultClip` clip; if still missing, decode error.
2. `frames < 1` → treat as `1`.
3. `fps <= 0` → treat as `1`.
4. Frame index: `floor(elapsed * fps) % frames` when `loop: true`; clamp to last frame when `loop: false`.
5. MVP manifests may use `frames: 1` on all states until art lands; motion profiles still differentiate states.

### Optional `reaction` override (per clip)

```json
"reaction": {
  "onEnter": "pulse_nudge",
  "scalePeak": 1.15,
  "nudgeX": 6,
  "duration": 0.6
}
```

When present, overrides default transition reaction for transitions *into* this state. Values align with `PetReaction` enum in Phase 4.

---

## Motion Profiles

Defined in Core (`PetMotionProfile`)—numeric only, no SwiftUI. Applied via `PetMotionModifier` as continuous `scale`/`offset` on top of sprite frame.

### Base profile per `AgentPetState`

| State | `bobAmplitude` (pt) | `bobPeriod` (s) | `driftX` (pt/s) | Notes |
|-------|---------------------|-----------------|-----------------|-------|
| `idle` | 2 | 3.0 | 0 | Calm breathing |
| `coding` | 3 | 2.2 | 0 | Slightly busier |
| `researching` | 2.5 | 2.8 | 0.3 | Subtle horizontal drift |
| `waiting_for_user` | 5 | 1.4 | 0 | Urgent bob |
| `done` | 4 | 1.8 | 0 | Satisfied bounce base |
| `blocked` | 4.5 | 1.6 | 0 | Restless |
| `error` | 5 | 1.2 | 0 | Agitated |
| `long_running` | 2 | 4.5 | 0 | Slow, patient |

Bob formula: `offsetY = sin(2π * t / bobPeriod) * bobAmplitude`. Drift: `offsetX += driftX * dt` (wrap or clamp at ±4 pt).

### Attention multiplier

When `PetStateVisualStyle.emphasizesAttention == true` (`waiting_for_user`, `blocked`, `error`):

- `effectiveAmplitude = bobAmplitude * 1.35`
- `effectivePeriod = bobPeriod * 0.85` (faster)
- Badge/glow already emphasized in MVP; motion should match.

### Composition with reactions

Base bob runs always. Transition reactions (Phase 4) are **additive offsets** for ~0.6s, then decay to zero. Do not reset bob phase on state change.

---

## Transition Reaction Triggers

Fired on `AgentPetState` change when `oldState != newState`. Resolved by `PetReaction.forTransition(from:to:)` in Core; driven by `PetAnimationDriver` in app layer.

| Transition into | Reaction | Parameters | Duration |
|-----------------|----------|------------|----------|
| `waiting_for_user` | `pulse` + `nudge` | scale 1.0→1.18→1.0, nudgeX +8pt | 0.6s |
| `blocked` | `pulse` + `nudge` | scale 1.0→1.15→1.0, nudgeX −6pt | 0.6s |
| `error` | `pulse` + `nudge` | scale 1.0→1.20→1.0, nudgeX ±4pt (alternate) | 0.6s |
| `done` | `celebrate` (bounce) | scale 1.0→1.25→0.95→1.0, brief upward nudgeY −10pt | 0.7s |
| `coding` | `drift_hint` | nudgeX +3pt ease-out only (no scale) | 0.4s |
| `researching` | `drift_hint` | nudgeX +3pt ease-out only | 0.4s |
| `long_running` | `stretch` (variant) | scale 1.0→1.08→1.0 on **enter**; then every 45–60s idle timer while state persists | 0.5s |
| `idle` | `.none` | — | — |
| Same-state update | `.none` | — | — |

**Priority:** Per-clip `reaction.onEnter` override wins over table when decoding manifest. Otherwise use table above.

**Anti-spam:** Reactions do not stack; a new transition cancels the previous decay. Sound policy unchanged (MVP cooldown on attention/error).

---

## Appearances

| `appearanceId` | Default | CLI |
|----------------|---------|-----|
| `agent-cat` | yes | `spawn --appearance agent-cat` |
| `agent-dog` | no | `spawn --appearance agent-dog` |

`PetSession.appearanceId` defaults to `agent-cat`. Resolver loads `Pets/{appearanceId}/manifest.json` from bundle. Each pack is self-contained (manifest + PNG strips).

---

## Implementation Map

| Spec section | Core (testable) | App (render) |
|--------------|-----------------|--------------|
| Manifest v2 | `PetAnimationManifest`, `PetAnimationClock` | `AnimatedSpriteView` |
| Motion profiles | `PetMotionProfile` | `PetMotionModifier` |
| Clip resolution | `PetAnimationResolver` | `AnimatedSpriteView` |
| Reactions | `PetReaction` | `PetAnimationDriver` |
| Appearances | `PetAppearance`, `PetSession.appearanceId` | Bundle resources |

**Phase 1** strips `PetView` card chrome per product direction. **Phases 2–5** implement rows above with TDD in `AgentPetsCoreTests`.

---

## Verification Checklist

- [ ] `docs/superpowers/specs/2026-06-05-agent-pets-full-experience-design.md` exists (this file)
- [ ] Manifest v2 fields documented with parsing rules
- [ ] All 8 `AgentPetState` values have motion profile numbers
- [ ] Reaction table covers attention, success, work, and long-running cases
- [ ] Product direction explicitly excludes glass/card and Claude integration

Manual smoke (post-implementation): spawn pet at screen edge → no card visible → state changes show distinct bob and brief reaction.
