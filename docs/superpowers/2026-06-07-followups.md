# Follow-ups & Known Caveats — Agent Pets

Date: 2026-06-07
Owner: handed to Codex. These are the open items after the Dashboard v1 + Pet Roster milestones.
`main` is green (192 tests, verify clean); none of these are breakage — they are verification gaps,
polish, and expansion. Ordered roughly by priority.

---

## P0 — verification gaps (do these before trusting the visuals)

### 1. Live on-screen screenshot gate is OUTSTANDING for the roster
**Caveat:** the Pet Roster milestone's sprite art was verified via **sliced-strip contact sheets**,
NOT a live overlay capture. This session's display was asleep, so `screencapture -x` returned an
all-black image. The render math is unchanged from the already-verified cat/dog path (square 128px
cell → 72pt panel) so there is no *new* clipping risk, but a live pass was never done for the 12
new creatures.
**Action:** on an awake display, launch the app (`nohup .build/debug/AgentPets &`), spawn each of the
12 creatures (`fox wolf bear deer rabbit boar parrot slime mushroom eye ghost robot`) across
`idle/coding/done/error`, and at scale extremes 0.7 and 1.6. `screencapture -x`, confirm full bodies
/ no clipping / animations cycle. Fix per-creature `manifest.scale` if any sits too small/large;
NEVER touch `PetPanelMetrics`/windowing/centering.
**There is no HTTP route to set scale** — drive scale via the dashboard size slider, or add a
temporary throwaway scale field on the spawn route and REVERT it (do not commit).

### 2. `build_and_run.sh --verify` is flaky
**Caveat:** the `open -n dist/AgentPets.app` launch intermittently never binds `127.0.0.1:47771`
(returns exit 1 even when healthy), especially with an asleep display. The bare binary
`.build/debug/AgentPets` binds reliably.
**Action (optional):** make `--verify` fall back to launching the bare binary, or extend the
`wait_for_api` window / detect the asleep-display case. Low urgency; documented workaround exists.

---

## P1 — correctness / UX polish

### 3. Reaction bounce can clip at maximum scale
**Caveat:** `PetView` applies the per-pet `.scaleEffect(scale)` OUTSIDE `AnimatedSpriteView`, which
*internally* also applies a reaction `.scaleEffect` via `petMotion`. They compound. Worst case:
`done`→`.celebrate` (peak ~1.25×) at per-pet scale 1.6 → 72 × 1.25 × 1.6 = 144pt > 128pt panel, so
the ~0.5s celebration bounce can hard-clip at the very max scale. Steady state is fine; the 0.7–1.6
clamp is spec-mandated.
**Action:** either tighten the clamp max to ~1.4 (128/72/1.25 ≈ 1.48 headroom) in
`SessionStore.scaleRange` (update the Task-3-era clamp tests), or apply per-pet scale *below* the
reaction layer so they don't multiply. Re-run the screenshot gate after.

### 4. DefaultsView "Sound" toggle is inert at runtime
**Caveat:** the global Defaults "Sound" toggle writes `config.sound`, but nothing reads
`config.sound` to gate playback. Runtime audio is gated only by `AudioManager.isMuted` (the
menu-bar Mute button) + per-pet `soundEnabled`. Pre-existing wiring gap; the new UI surfaces it.
Per-pet sound (PetDetailView) DOES work.
**Action:** thread resolved `config.sound` into the audio gate (e.g. resolve per-spawn into the
pet's effective sound, or have `AudioManager` consult the resolved config), or hide the toggle until
wired. Decide intended precedence vs the master mute first.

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
