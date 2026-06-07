# Follow-ups & Known Caveats — Agent Pets

Date: 2026-06-07
Owner: handed to Codex. These are the open items after the Dashboard v1 + Pet Roster milestones.
`main` is green (196 tests, verify clean); the highest-priority verification/polish gaps from the
handoff are now closed. Remaining items are packaging/signing decisions and optional expansion.
Ordered roughly by priority.

---

## P0 — verification gaps

### 1. Live on-screen screenshot gate for the roster — RESOLVED 2026-06-07
The Pet Roster milestone's sprite art now has a live overlay pass on an awake display.
Verification used the packaged app plus CLI/API spawns for all 12 creatures (`fox wolf bear deer
rabbit boar parrot slime mushroom eye ghost robot`) across `idle`, `coding`, `waiting_for_user`,
`done`, and `error`, at scale extremes 0.7 and 1.6. Captures:
`/tmp/agentpets-roster-*.png` and the wider max-scale recaptures
`/tmp/agentpets-roster-wide-*.png`.

Result: full bodies render, attention badges render, and max-scale transition reactions stay inside
the 128pt panel. `PetPanelMetrics`/windowing/centering were not changed.

### 2. `build_and_run.sh --verify` flake — RESOLVED 2026-06-07
`--verify` still prefers `open -n dist/AgentPets.app`; if the app bundle launch does not bind
`127.0.0.1:47771` within the polling window, it kills any partial launch and retries with the bare
binary in the background (`/tmp/agentpets-build-and-run.log`).

---

## P1 — correctness / UX polish

### 3. Reaction bounce at maximum scale — RESOLVED 2026-06-07
The 0.7–1.6 `SessionStore.scaleRange` invariant is unchanged. `PetView` now computes available
panel headroom for the current pet scale and passes a reaction scale limit into `AnimatedSpriteView`
/ `petMotion`; Core `PetReaction` has a tested constrained multiplier helper. This caps only the
transient reaction scale, not steady per-pet size.

### 4. DefaultsView "Sound" toggle — RESOLVED 2026-06-07
`AudioManager` now tracks the live global config sound setting and uses it when a pet has no
explicit per-pet sound override. Hooks carry resolved `soundEnabled` through the optional
back-compatible `SpawnPetRequest.soundEnabled` field. Per-pet `true` still does not bypass the
runtime master mute.

### 5. App-bundle relocation / code-signing pass
**Caveat:** `scripts/setup_codesign_cert.sh` is untracked in the repo root — it was deliberately
left out of the dashboard/roster branches (out of scope). The macOS Documents-permission prompt /
bundle relocation for a signed `.app` is still unaddressed.
**Action:** its own task — decide whether to track `setup_codesign_cert.sh`, wire signing into
`build_and_run.sh`/a release script, and handle the bundle-relocation prompt. Coordinate with the
owner before committing signing identities or certs (NEVER commit secrets/certs).

---

## P2 — sprite roster expansion & quality

### 6. itch.io packs were NOT usable headlessly
**Caveat:** the originally-scouted variety packs (LuizMelo "Monsters Creatures Fantasy" / "Fire
Worm", Admurin slimes, 0x72 DungeonTileset/robots) are on itch.io, whose downloads require an
authenticated per-file `upload_id` not present in the static HTML — not fetchable from the headless
harness. The shipped roster instead used CC0 **OpenGameArt** direct-zip packs (all in `CREDITS.md`).
**Action (if more/odd creatures wanted):** a human downloads the itch zips into `downloads/<pack>/`,
then the per-creature procedure (recipe → slice → roster entry → Package `.copy` → verify) is purely
mechanical. Admurin is free-commercial (NOT CC0): attribution + "no resale / no AI training" — if
used, record it explicitly in `CREDITS.md` and confirm the no-AI-training clause is acceptable.

### 7. Several creatures are idle-only / low expressiveness
**Caveat:** `eye`, `slime`, `parrot` ship with a single animation mapped to all 8 states (the source
packs had only one clip), so they don't visibly change between states. `ghost`/`robot`/`mushroom`
have richer per-state clips.
**Action:** source richer source art for the idle-only ones, or accept as-is. The state→clip map is
just the recipe's `states` block — re-slice to upgrade.

### 8. `mushroom` Attack clip was dropped
**Caveat:** the mushroom pack's Attack strip uses a different cell size (40×18) than its other clips
(29×28). The slicer derives one manifest `frameWidth/frameHeight` per creature, and
`verify_runtime_assets.sh` enforces uniform cell size, so the Attack clip was omitted to keep the
creature consistent.
**Action (optional):** extend `slice_sprites.py` to pad ALL of a creature's clips to a single global
`side = max over clips`, which would let mixed-size clips coexist; then re-add mushroom Attack
(map it to `blocked`/`error`).

### 9. Slicer sets manifest cell size from the primary (idle) clip only
**Caveat:** related to #8 — `frameWidth/frameHeight` come from the idle clip. All 12 shipped pets
happen to have uniform per-creature cells (validated; `verify` would catch drift), so no current
impact.
**Action:** if #8 is done, derive the manifest cell from the global max instead.

### 10. Sprite bundle is ~9.5 MB
**Caveat:** committed strips are square-padded and 2–4× NEAREST-upscaled PNGs → ~9.5 MB total.
**Action:** run `oxipng`/`pngcrush` on `Sources/AgentPets/Resources/Pets/**/*.png`, and/or lower
per-recipe `outputScale` (display only needs ~72–144px cells). Re-run `verify` after (it checks
strip width == frames × frameWidth, so keep that relationship).

### 11. `ghost` id vs "Ice Spirit" display name
**Caveat:** roster id is `ghost` but the art reads as an icy crystal creature, so `displayName` is
"Ice Spirit" / ❄️. Folder, `.copy`, manifest, and recipe all use `ghost` consistently — purely a
label choice.
**Action:** none required; rename the id to `ice-spirit` only if you want id/label alignment (touches
folder, recipe, roster, Package `.copy`).

### 12. Roster balance
**Caveat:** 7 animals, 3 creatures, 1 monster, 1 object. Light on monsters/objects-with-faces.
**Action:** add more from CC0 sources (see #6) if broader variety is desired.

---

## P3 — minor / cosmetic

- **"Line up" button** in `PetDetailView` is an intentional v1 no-op placeholder (TODO) for a later
  layout milestone.
- **Scale control is now available to automation** via `POST /v1/pets/<id>/scale` and
  `agent-pets scale <id> <value>`, using the existing 0.7–1.6 clamp.
- **Dead reaction branches** in `PetStageView.reaction(for:)` (`.coding/.researching/.longRunning`
  are unreachable behind the `isBusy` guard) — harmless, preview-only.
- **`section(_:_:)` helper** is duplicated in `PetDetailView` and `DefaultsView` — extract to
  `DashboardTheme.swift` if touched.
- **`MCPToolPlanner`** passes the raw appearance string through; server-side `PetAppearance.resolved`
  coerces it — so MCP `set_pet` with a bad id silently becomes `fox` (by design).

---

## How to pick up any item

1. Read `AGENTS.md` (commands + hard invariants) and `2026-06-07-codex-handoff.md` (repo map).
2. Branch off `main`; keep `swift test` green per commit; conventional commits.
3. For anything touching overlay rendering or sprites: do the **screenshot gate** (item #1) before
   committing — it is the one safeguard for the fragile renderer.
4. Update `agent-pets-progress-tracker.md` + `agent-pets-working-handoff.md` when an item lands.
