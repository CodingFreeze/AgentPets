# Agent Pets — Pet Roster & Sprites Design

Date: 2026-06-06
Status: Approved design (pre-implementation)
Supersedes: the Dashboard v1 scope guard line "no new appearances/skins beyond `agent-cat` / `agent-dog`".

## Goal

Replace the two built-in pets (`agent-cat`, `agent-dog`) with a **varied pixel-art roster** —
real animals, fictional creatures, and objects-with-faces — sourced from open-source packs. The
system is **data-driven** so adding a creature is mechanical (a slicer recipe + a roster entry),
and a reusable slicer converts third-party grid sprite sheets into the project's existing
horizontal-strip format. The on-screen overlay rendering and the dashboard live preview are
**unchanged** in mechanism — they already render any `appearanceId` whose `manifest.json` and
clip PNGs exist in the bundle.

## Non-Goals

- No change to the overlay rendering pipeline itself (`SpriteFrameView` windowing,
  `PetPanelMetrics`, `PetView` centering, `.scaleEffect` scale) — fragile, hard-won, preserved.
- No new pet *behaviors* (mood, roaming, social) — separate specs.
- No in-app sprite editor / no runtime download UI. Acquisition is a build-time/dev tool.
- No per-creature custom motion physics beyond the existing `PetMotionProfile` / `PetReaction`
  system (creatures reuse the existing motion + reaction layer keyed by state).

## Decisions (locked)

- **Replace cat/dog entirely.** `PetAppearance.defaultId` becomes **`fox`**. Legacy ids
  (`agent-cat`, `agent-dog`) are *not* in the roster; `PetAppearance.resolved(for:)` already
  coerces any unknown id to the default, so old persisted sessions / configs that reference the
  cat/dog ids render the default `fox` instead of crashing or showing a missing sprite.
- **Full roster (~20)**, variety mix across packs. Mixed pixel scales / palettes are acceptable;
  display size is normalized via per-creature `manifest.scale` + the overlay's existing rescale.
- **License posture:** CC0 preferred; free-for-commercial packs (attribution courteous) allowed
  and recorded in `CREDITS.md`. No NC-only, no NoDerivatives, no paid-commercial packs.
- **Acquisition = Approach A (vendor + slicer).** Sliced strips are committed to
  `Sources/AgentPets/Resources/Pets/<id>/`; a reusable `slice_sprites.py` + per-creature recipes
  reproduce them. No build-time network dependency.
- **Picker UX = category-grouped menu** (icon + name per row), not a scrollable grid.

## Source Packs (verified June 2026)

| Pack | Author | License | Creatures it provides |
|------|--------|---------|----------------------|
| Animated Wild Animals (OGA) | ScratchIO | CC0 | fox, wolf, bear, deer, rabbit, boar |
| Dog / Bird | inmenus (itch) | CC0 | dog, bird |
| Pixel Art Bird 16×16 | ma9ici4n (itch) | free, no-credit | bird (alt) |
| Monsters Creatures Fantasy | LuizMelo (itch) | CC0 | mushroom, flying-eye, goblin, skeleton |
| Fire Worm | LuizMelo (itch) | CC0 | fire-worm |
| DungeonTileset II | 0x72 (itch) | CC0 | slug, imp, lizard, orc (+ many) |
| 16×16 Robot Tileset | 0x72 (itch) | CC0 | robot (object-with-face) |
| Enemy Slime / Enemy Galore | Admurin (itch) | free-commercial; no-resell, no-AI-train, attribution appreciated | spiked-slime + variants |

Excluded after verification: Cute Fantasy RPG (NC-only), Penzilla (paid-commercial), HaarisDev
Slime (CC-BY-ND).

## Target Roster

Grouped by category (category drives the picker sections and is metadata only). The locked id
list is below; final per-creature inclusion is confirmed during slicing (a creature is dropped
only if its frames can't be cleanly sliced or its animation set is unusable — noted in the plan).

- **animal:** `fox` (default), `wolf`, `bear`, `deer`, `rabbit`, `boar`, `bird`, `dog`
- **creature:** `mushroom`, `flying-eye`, `goblin`, `skeleton`, `fire-worm`, `slime` (Admurin
  spiked), `slime-king` (or a 2nd Admurin variant)
- **monster:** `slug`, `imp`, `lizard`, `orc` (0x72; idle/walk only)
- **object:** `robot` (0x72; limited animation — included as a deliberately calm/static-ish
  companion; dropped if it reads as broken)

Ids are lowercase-kebab, stable, used as the folder name and the `appearanceId`.

## State → Clip Mapping (fallback ladder)

The app drives 8 `AgentPetState` values. Each creature's `manifest.json` maps every state to one
of *its* available clips. When a pack lacks a dedicated clip, fall back down this ladder (first
available wins). `‖` = "or fall back to":

| State | Preferred clip → fallbacks |
|-------|----------------------------|
| `idle` | idle |
| `coding` | run ‖ walk ‖ idle |
| `researching` | walk ‖ run ‖ idle |
| `waiting_for_user` | look/idle-special ‖ idle |
| `done` | jump/celebrate (loop:false) ‖ idle |
| `blocked` | hurt/take-hit (loop) ‖ idle |
| `error` | hurt/death-pose (loop) ‖ idle |
| `long_running` | walk (slow fps) ‖ idle |

This guarantees a creature with only `idle` + `walk` (e.g. 0x72) still has all 8 states defined
with no missing-file references. The mapping is fully expressed in each `manifest.json` (no
runtime fallback logic needed — the manifest is the source of truth, the ladder is the authoring
convention).

## Architecture

### Core (`AgentPetsCore`)

- **`roster.json`** (new bundled resource, `Resources/Roster/roster.json`): ordered array of
  entries `{ id, displayName, category, icon, attribution }` where `icon` is an emoji (sidebar +
  picker glyph; a sprite thumbnail is out of scope for v1) and `attribution` is a short credit
  key into `CREDITS.md`.
- **`PetRoster`** (new): loads `roster.json` from the module bundle once; exposes
  - `entries: [PetRosterEntry]` (ordered),
  - `entries(in category:)` / `grouped() -> [(category, [entry])]` for the picker,
  - `icon(for id:) -> String`, `displayName(for id:) -> String`,
  - `ids: Set<String>`, `contains(_:) -> Bool`.
- **`PetAppearance`** is refactored to delegate to `PetRoster`:
  - `defaultId = "fox"`,
  - `knownIds` = `PetRoster.shared.ids`,
  - `isKnown` / `resolved(for:)` unchanged in contract (unknown → default).
  This keeps every existing call site (`LocalStatusServer`, `PetConfigResolver`,
  `MCPToolPlanner`, CLI, `AnimatedSpriteView`, `SessionStore`) working without signature changes.
- `PetAnimationManifest` (existing) is unchanged in shape; each creature ships one.

### Tooling (`scripts/`)

- **`scripts/slice_sprites.py`**: pure-stdlib-ish (Pillow allowed; if Pillow unavailable, the
  plan picks a no-dep approach) CLI that reads a recipe and writes per-clip horizontal strips +
  `manifest.json`. Recipe (`scripts/sprite_recipes/<id>.json`):
  ```json
  {
    "id": "fox", "displayName": "Fox", "category": "animal",
    "source": "downloads/wild-animals/fox.png",
    "frameWidth": 32, "frameHeight": 32, "outputScale": 4,
    "clips": {
      "idle": { "row": 0, "frames": 4, "fps": 6, "loop": true },
      "walk": { "row": 1, "frames": 6, "fps": 8, "loop": true },
      "run":  { "row": 2, "frames": 6, "fps": 10, "loop": true }
    },
    "states": {
      "idle": "idle", "coding": "run", "researching": "walk",
      "waiting_for_user": "idle", "done": "idle", "blocked": "idle",
      "error": "idle", "long_running": "walk"
    }
  }
  ```
  The slicer extracts each clip row into a single horizontal strip PNG (`<clip>.png`), upscales by
  `outputScale` with nearest-neighbor (preserve pixels), and writes `manifest.json` with the
  `states → { file, frames, fps, loop }` map resolved from `clips` + `states`.
- **`scripts/fetch_assets.sh`**: documents each pack's source URL (and, where automatable, an
  optional download into `downloads/`). The committed `Resources/Pets/<id>/` strips are the
  source of truth; `fetch_assets.sh` is for re-acquiring originals, not required at build.
- **`downloads/`** stays git-ignored and is excluded from the app bundle (existing behavior).

### App (`AgentPets`)

- **Dashboard pickers** (`PetDetailView` Appearance row; `DefaultsView` default + per-tool rows):
  replace the hardcoded segmented cat/dog `Picker` with a category-grouped picker built from
  `PetRoster.grouped()` — a SwiftUI `Picker` (menu style) or `Menu` with a `Section` per category,
  each row `Label(displayName, icon)`. Binding still reads/writes the `appearanceId` string.
- **`PetSidebarView`**: `DT.emoji(appearanceId)` → `PetRoster.shared.icon(for:)`.
- **`PetStageView` / `PetView` / `AnimatedSpriteView`**: unchanged — they already render by
  `appearanceId` + manifest. (Per-creature size differences are absorbed by `manifest.scale` and
  the existing overlay rescale; the `.scaleEffect` per-pet scale clamp 0.7–1.6 is untouched.)

## Data Flow

1. **Build/dev:** recipe → `slice_sprites.py` → committed `Resources/Pets/<id>/{<clip>.png,
   manifest.json}` + an entry in `Resources/Roster/roster.json`.
2. **Runtime spawn/resolve:** unchanged. `appearanceId` flows through `PetConfigResolver` /
   `SessionStore` / API; `PetAppearance.resolved` coerces unknown/legacy → `fox`.
3. **Render:** `AnimatedSpriteView` loads `<id>/manifest.json`, maps `state` → clip file, windows
   frames — exactly as today.
4. **Edit (dashboard):** picker writes `appearanceId` via `DashboardModel.setAppearance` →
   `SessionStore` → `.agentPetsStoreChanged` → overlay + dashboard refresh — unchanged path.

## Migration / Back-Compat

- Legacy `agent-cat` / `agent-dog` ids in persisted sessions (`positions.json` carries position
  only; sessions are in-memory) or in `config.json` (`defaultAppearance`, `toolDefaults[].appearance`)
  resolve to `fox` via `resolved(for:)`. No crash, no missing sprite.
- The old `Resources/Pets/agent-cat` and `agent-dog` folders are **removed** (replaced by the
  roster). The OGA CatnDog `downloads/` cache is removed.
- API contract unchanged (`appearanceId` is a free string; unknown coerces). MCP `set_pet`
  description updated to mention the new ids generically.
- Core tests asserting `agent-cat` / `agent-dog` defaults are updated to `fox` / roster ids.

## Packaging / Verification

- **`scripts/verify_runtime_assets.sh`** extended: for every id in `roster.json`, assert the
  `Resources/Pets/<id>/manifest.json` exists, parses, and every clip file it references exists;
  assert no `downloads/` content is staged into the bundle.
- **`script/build_and_run.sh`** already copies the whole `Pets` resource bundle and strips
  `downloads/` — confirm the new folders ship and `downloads/` is still excluded.
- **`CREDITS.md`** (repo root or `docs/`): one entry per pack — name, author, license, URL.
  Attribution-required/appreciated packs (Admurin; any free-commercial pack used) are explicitly
  listed; CC0 packs credited as courtesy.

## Testing

**Core (unit):**
- `PetRoster` loads `roster.json`: non-empty, ordered, `fox` present, all ids unique/kebab.
- `PetAppearance.resolved`: known id → itself; unknown / legacy `agent-cat` / `agent-dog` → `fox`;
  `defaultId == "fox"`; `knownIds == PetRoster.ids`.
- **Roster completeness:** for every roster id, its `manifest.json` decodes, defines all 8
  `AgentPetState` clips, each referenced clip file exists in the bundle, `frames > 0`, `fps > 0`.
- Existing 187 tests stay green (after updating the cat/dog assertions).

**Slicer (tool):** a smoke check (run on one recipe in CI-or-local) that output strip dimensions
== `frameWidth*frames*outputScale × frameHeight*outputScale` and `manifest.json` validates.

**Rendering (visual, MANDATORY — fragile invariant):** per creature, screenshot at scale `0.7`
and `1.6` across `idle / coding / done / error` and confirm **full bodies, no clipping**. Batched
in the plan; this is the heavy QA gate before each batch's commit.

## Phasing (plan will follow this)

1. **Infrastructure + first batch:** `slice_sprites.py`, recipe format, `roster.json` +
   `PetRoster`, `PetAppearance` refactor + migration, picker redesign, `verify` + `CREDITS`
   scaffolding — proven end-to-end with a first batch (~6 creatures: `fox`, `slime`, `mushroom`,
   `flying-eye`, `bird`, `robot`) including the screenshot gate.
2. **Bulk roster:** remaining creatures added via recipes in QA'd batches (each batch: recipes →
   slice → roster entries → `verify` → screenshot gate → commit).

This ordering proves the pipeline and the fragile-renderer safety on a small set before scaling.

## Risks & Mitigations

- **Rendering regression / clipping** from oddly-sized source frames: per-creature `manifest.scale`
  + mandatory screenshot gate at scale extremes; never touch windowing/metrics/centering.
- **Slicer correctness** (off-by-one rows, wrong frame counts): recipe is explicit per clip; the
  slicer smoke test + the roster-completeness Core test catch missing/short clips.
- **License drift:** licenses captured in `CREDITS.md` at vendor time; vendored assets are immune
  to upstream link rot.
- **Style inconsistency:** accepted; normalized display size; palettes vary by design choice.
- **Bundle size growth:** ~20 creatures × several strips; mitigated by modest `outputScale` and
  PNG; `verify` reports bundle size.

## Self-Review

- **Placeholders:** none — roster, mapping ladder, recipe format, Core types, picker, migration,
  packaging, tests, and phasing are all concrete.
- **Consistency:** rendering pipeline untouched; `PetAppearance` keeps its contract so all call
  sites compile unchanged; `appearanceId` stays a string for API back-compat.
- **Scope:** one milestone (roster + pipeline), phased internally; behaviors/skins excluded.
- **Ambiguity:** default (`fox`), picker (grouped menu), acquisition (vendor + slicer), license
  posture, and legacy-id coercion are all pinned.
