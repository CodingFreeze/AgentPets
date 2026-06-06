# Agent Pets — Pet Dashboard v1 Design

Date: 2026-06-06
Status: Approved design (pre-implementation)
Prototype: `.superpowers/brainstorm/57660-1780788141/content/dashboard-hallmark-v2.html` (interactive, Hallmark-styled)

## Goal

A native, menu-bar-launched SwiftUI **control surface** for Agent Pets: edit your live pets and
your defaults without the CLI or hand-written JSON, with a **live animated pet preview** that
reacts as you change appearance, state, and size. This is the spine ("Dashboard v1") that later
behavior milestones (mood, roaming, cursor/window reactions, social) plug their controls into.

## Non-Goals (v1)

- No new behaviors (mood / roaming / cursor-and-window / inter-pet social) — those are separate,
  later specs. The dashboard is built to *host* their controls later, not to implement them now.
- No new appearances/skins or pet types beyond `agent-cat` / `agent-dog`. The v1 "appearance
  quality" lever is **size/scale** only.
- No multi-monitor placement editor, no project `.agentpets.json` editing UI (the dashboard may
  *show* an active project override read-only; editing it is deferred).
- No web/Electron UI — native AppKit/SwiftUI only (project invariant).
- App-bundle relocation / code-signing for the Documents-permission prompt is a separate task,
  not part of this spec.

## Decisions (the three open design questions)

- **Appearance:** follow the macOS system light/dark automatically (no in-app toggle in v1; the
  prototype's toggle was for comparison only).
- **Accent:** keep the **warm coral** (≈ OKLCH hue 35°) as the single accent token.
- **Stage extras:** ship the live stage as prototyped (idle loop + reaction-on-edit). Multiple
  named idle "moods" and a backdrop picker are deferred to a behavior milestone.
- **Type:** the native app uses **SF Pro** (UI) + **SF Mono** (technical values: state names,
  seconds) — the closest native equivalent to the prototype's Hanken Grotesk + JetBrains Mono.

## Architecture

The dashboard runs **inside the existing AgentPets app process** (same process as `SessionStore`
and the overlay). It therefore binds to `SessionStore` **directly** — it does not go through the
HTTP API. This is simpler and keeps the dashboard and the on-screen pets perfectly in sync.

```
NSStatusItem (menu bar)
      │ click → toggle
DashboardWindowController (NSWindow + NSHostingView)
      │
DashboardView (SwiftUI NavigationSplitView)
   ├── PetSidebarView      ← DashboardModel.pets
   ├── PetDetailView
   │      ├── PetStageView (live sprite: AnimatedSpriteView + idle/reaction)
   │      ├── Identity / Status / Appearance sections
   │      └── (later: behavior controls)
   └── DefaultsView        ← DashboardModel.defaults
                              │
DashboardModel (ObservableObject)
   ├── reads SessionStore.sessions, republishes on .agentPetsStoreChanged
   ├── edit intents → SessionStore methods (main actor) → post .agentPetsStoreChanged
   └── defaults → AgentPetsConfig (in memory) → PetConfigWriter.saveGlobal(...)
```

`SessionStore` is a plain `final class` (not `ObservableObject`). The bridge is the existing
`.agentPetsStoreChanged` `NotificationCenter` signal that the overlay already uses:
`DashboardModel` observes it, re-reads `store.sessions`, and publishes. Every dashboard edit goes
through a `SessionStore` mutation + a `.agentPetsStoreChanged` post — the same path the HTTP API
already uses — so the overlay updates live and vice-versa.

## Components (units, each independently testable)

**Core (pure, unit-tested):**
- `PetConfigWriter` — serializes `AgentPetsConfig` → pretty JSON and writes it atomically;
  `PetConfigLoader.saveGlobal(_:)` convenience. Round-trips with the existing loader.
- `PetSession` field additions (back-compat, decode-if-present):
  - `scale: Double` (default `1.0`) — per-pet on-screen size.
  - `soundEnabled: Bool?` (default `nil` → fall through to resolved config) — per-pet sound override.
- `SessionStore` edit methods (each `@discardableResult -> PetSession?`, unit-tested):
  `rename(id:name:)`, `updateTool(id:tool:)`, `updateScale(id:scale:)`, `setSound(id:enabled:)`.
  (`updateState`, `updateAppearance`, `remove`, `spawn` already exist.)

**App (AppKit/SwiftUI, visual + light logic):**
- `MenuBarController` — `NSStatusItem` with the paw icon; click toggles the dashboard window.
- `DashboardWindowController` — an `NSWindow` hosting `DashboardView` via `NSHostingView`;
  manages key/front behavior for the accessory app (window can become key while open).
- `DashboardModel: ObservableObject` — the bridge described above; owns selection + edit intents.
- `DashboardView` — `NavigationSplitView` (sidebar / detail).
- `PetSidebarView` — running pets (avatar, name, state, tool, status dot) + `Defaults & rules` +
  `Spawn a pet…`.
- `PetDetailView` — the stage + Identity (name, appearance, tool) / Status (state picker,
  Respawn / Line up / Remove) / Appearance quality (size slider, per-pet sound).
- `PetStageView` — renders the **real** sprite via the existing `AnimatedSpriteView`; runs an idle
  reaction loop (~2.2s, skip if busy) and plays a reaction clip when appearance/state/size change.
  Reuses the M1 motion/reaction clip system. Honors `prefers-reduced-motion`.
- `DefaultsView` — global config form: default appearance, state depth, sound, rotate-appearances,
  long-running threshold, done-linger, per-tool defaults; shows the precedence rule.

**Overlay touch-points (additive, re-verify rendering):**
- `PetView` / `PetPanelMetrics` apply per-pet `scale`. Scale range is **clamped** so the scaled
  sprite stays inside the panel's transform headroom (panel 128 vs sprite 72) — no clipping.
- `AudioManager` honors per-pet `soundEnabled` when present, else the resolved config value.

## Data Flow

1. **Read:** `DashboardModel` subscribes to `.agentPetsStoreChanged`, reads `store.sessions`,
   publishes `pets`. The overlay reads the same store, so both views always agree.
2. **Edit a pet:** dashboard intent → `SessionStore` method on the main actor → post
   `.agentPetsStoreChanged` → overlay `syncPanels()` + dashboard refresh. Identical to the API path.
3. **Edit defaults:** `DashboardModel` mutates an in-memory `AgentPetsConfig` →
   `PetConfigWriter.saveGlobal` writes `~/Library/Application Support/AgentPets/config.json`.
   Appearance/depth/sound/rotate apply to **future** spawns (resolution is per-spawn). Timing
   values (`longRunningThresholdSeconds`, `doneLingerSeconds`) are re-applied live to the running
   `LongRunningMonitor` / `DoneLingerMonitor` (the model holds references, or posts a
   `.agentPetsConfigChanged` notification the AppDelegate observes to update thresholds).

## Visual System

Translate the prototype's token set to native:
- **Appearance:** SwiftUI follows system light/dark; semantic Color tokens mirror the prototype's
  two OKLCH ramps (paper/ink/line) with the warm-coral accent.
- **Type:** SF Pro for UI, SF Mono for values; keep the prototype's spacing rhythm and section
  rules.
- **Controls:** native SwiftUI controls (segmented `Picker`, `Toggle`, `Slider`, `Button`) tinted
  with the accent, full interaction states + focus rings, restrained motion (transform/opacity).

## Live Stage Behavior

- `PetStageView` shows the selected pet's actual sprite on a small stage with a floor shadow.
- Idle: every ~2.2s, if no reaction is playing, play a random idle clip.
- Reactions: appearance change → spawn/"tada" clip + sprite swap; state change → the state's clip
  (mirrors the existing state→animation mapping: done→celebrate, error/blocked→shake/hurt,
  waiting→look, coding/researching→active); size change → live scale.
- Reduced-motion: idle loop disabled; changes apply without animation.

## Testing

- **Core (unit):** `PetConfigWriter` round-trip (write → `PetConfigLoader.loadGlobal` equals
  input); `SessionStore` edit methods (rename/tool/scale/sound set the field, bump `updatedAt`,
  return nil for unknown id); `PetSession` back-compat (JSON without `scale`/`soundEnabled` decodes
  to `1.0` / `nil`); existing 180 tests stay green.
- **Overlay (visual, mandatory):** per the rendering invariant, screenshot pets at min and max
  `scale` across done/waiting/error/coding and confirm **no clipping** before committing scale.
- **Manual:** menu-bar item opens/toggles the window; stage idles + reacts; a dashboard edit
  reflects on the on-screen pet live (and a hook-driven state change reflects in the dashboard);
  Defaults writes a valid `config.json`; light + dark both correct.

## Risks & Mitigations

- **Rendering regression (scale):** clamp scale to the panel's transform headroom; visual re-verify
  at extremes. Don't touch sprite windowing/metrics/centering otherwise.
- **In-process binding:** `SessionStore` isn't `ObservableObject` → bridge via the existing
  `.agentPetsStoreChanged` notification (proven pattern), not a refactor of Core.
- **Accessory app focus:** the app is `.accessory` (no dock). The dashboard `NSWindow` must be able
  to become key while open (temporarily raise activation, or a window that accepts key without a
  dock presence). Verify text fields are editable.
- **Config live-apply:** timing changes re-applied to the running monitors via a config-changed
  signal; appearance/depth/sound apply on next spawn (resolution is per-spawn) — documented, not a
  bug.
- **Back-compat:** new model fields are decode-if-present with safe defaults; no API breakage.

## Scope Guard

Dashboard v1 = the control surface over **what exists today** (identity, live state, appearance,
size, per-pet sound, defaults/rules) + the live preview stage. Behavior subsystems and new
skins/types are explicitly out, each its own future spec that extends `PetDetailView`.

## Self-Review

- **Placeholders:** none — every component, field, and decision is concrete.
- **Consistency:** edits flow through `SessionStore` + `.agentPetsStoreChanged` exactly like the
  API; new model fields are back-compat defaulted; native visual system mirrors the approved
  prototype.
- **Scope:** focused on v1; behaviors and skins decomposed into later specs.
- **Ambiguity:** light/dark (system-follow), accent (coral), per-pet size+sound storage, and the
  in-process store binding are all pinned explicitly.
