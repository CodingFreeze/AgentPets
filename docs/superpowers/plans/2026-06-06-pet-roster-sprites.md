# Pet Roster & Sprites Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Give each subagent the full task text; do not make them read the whole plan.

**Goal:** Replace the built-in `agent-cat` / `agent-dog` pets with a data-driven pixel-art roster (~20 animals, creatures, and objects-with-faces) sourced from open-source packs, plus a reusable slicer that converts third-party grid sprite sheets into the project's existing horizontal-strip format.

**Architecture:** A `slice_sprites.py` tool + per-creature recipe JSON produces committed horizontal-strip PNGs + a state-keyed `manifest.json` per creature under `Sources/AgentPets/Resources/Pets/<id>/`. A new Core `roster.json` + `PetRoster` makes the appearance set data-driven; `PetAppearance` keeps its existing contract (default + `resolved(for:)` coercion) so all call sites compile unchanged and legacy `agent-cat`/`agent-dog` ids coerce to the new `fox` default. The overlay/stage rendering pipeline is untouched.

**Tech Stack:** SwiftPM, Swift 5.9, AppKit + SwiftUI, XCTest; Python 3 + Pillow for the slicer. macOS 14+.

**Spec:** `docs/superpowers/specs/2026-06-06-pet-roster-sprites-design.md`.

## Acquisition findings (verified 2026-06-06)

- **OGA "Animated Wild Animals" (CC0)** = direct zip downloads (`Fox.zip`, `Wolf_2.zip`, `Bear.zip`, `Deer_0.zip`, `Boar.zip`, `Rabbit.zip`, or `All.zip`) scraped from the content page. Each animal is delivered as **one horizontal strip PNG per animation** (`Fox_Idle.png` 384×36, `Fox_Run.png` 384×36, `Fox_Walk.png` 512×36, etc.) — **single row, NON-square frames** (frame ≈ 64×36). Already in `downloads/wild-animals/unpacked/Wild Animals/`.
- **itch packs (LuizMelo, Admurin, 0x72)** = grid sprite sheets (rows per animation), reachable but need each pack's download flow; if headless download fails, the executor reports NEEDS_CONTEXT for the orchestrator/human to drop the zip into `downloads/<pack>/`.

**Slicer must therefore support TWO input modes + square padding:**
- **per-clip-file mode** (OGA): each clip entry has its own `source` strip file + `frames`; one row.
- **grid mode** (itch): clips share one `source` sheet, each clip has `row` + `frames`.
- **square padding (REQUIRED):** the renderer (`SpriteFrameView`) windows SQUARE cells, so every output frame MUST be square. The slicer pads each frame to `max(frameW, frameH)` (centered, transparent), then upscales by `outputScale`. Manifest `frameWidth == frameHeight`.

---

## Baseline (must be green before starting)

```bash
git checkout main && swift test            # expect 187 tests, 0 failures
./scripts/verify_runtime_assets.sh          # "runtime assets verified"
git diff --check                            # clean
python3 -c "import PIL; print(PIL.__version__)"   # Pillow present; if not: pip3 install Pillow
```

**Hard invariants (do not regress):** Overlay rendering is fragile — do NOT change `SpriteFrameView` windowing, `PetPanelMetrics`, `PetView` centering, or the per-pet `.scaleEffect` clamp (0.7–1.6). The `manifest.json` format is state-keyed (`clips` dict keyed by `AgentPetState` raw value → `{file, frames, fps, loop}`) — match the existing `agent-cat/manifest.json` exactly. `PetAppearance.resolved(for:)` must keep coercing unknown ids to the default. `appearanceId` stays a free string across the API (back-compat). Atomic conventional commits ending `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`; keep `swift test` green.

## File Structure

**Create:**
- `scripts/slice_sprites.py` — grid-sheet → horizontal-strip slicer + manifest writer.
- `scripts/sprite_recipes/<id>.json` — one recipe per creature (drives the slicer).
- `Sources/AgentPetsCore/Resources/roster.json` — ordered roster metadata (id/name/category/icon/attribution).
- `Sources/AgentPetsCore/Models/PetRoster.swift` — `PetRoster` + `PetRosterEntry` (+ `PetRosterCategory`).
- `Sources/AgentPets/Resources/Pets/<id>/{<state>.png…, manifest.json}` — generated per creature.
- `CREDITS.md` — per-pack attribution.
- `Tests/AgentPetsCoreTests/PetRosterTests.swift` — roster parsing + appearance resolution.

**Modify:**
- `Package.swift` — add Core `resources: [.copy("Resources/roster.json")]`; replace the two `Resources/Pets/agent-cat`/`agent-dog` `.copy` lines with one per roster creature.
- `Sources/AgentPetsCore/Models/PetAppearance.swift` — delegate to `PetRoster`; default `fox`.
- `Sources/AgentPets/Dashboard/PetDetailView.swift` — appearance picker → grouped menu.
- `Sources/AgentPets/Dashboard/DefaultsView.swift` — default + per-tool appearance pickers → grouped menu.
- `Sources/AgentPets/Dashboard/DashboardTheme.swift` — `DT.emoji` → delegate to `PetRoster.icon(for:)`.
- `Sources/AgentPets/Dashboard/PetSidebarView.swift` — use the roster icon (via `DT.emoji`, unchanged call site).
- `scripts/verify_runtime_assets.sh` — assert every roster id has a complete manifest + clip files.
- `scripts/fetch_assets.sh` — document the new source packs.
- `Sources/AgentPetsMCP/main.swift` — update `set_pet` description (generic ids).

**Remove:**
- `Sources/AgentPets/Resources/Pets/agent-cat`, `Sources/AgentPets/Resources/Pets/agent-dog`.
- `Sources/AgentPets/Resources/Pets/downloads/CatnDog` (and any other stale download cache).

**Update tests referencing old ids:** `Tests/AgentPetsCoreTests/PetConfigResolverTests.swift` (and any other) — `agent-cat`/`agent-dog` → `fox` (or another roster id).

Read first for patterns: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json` (manifest shape), `Sources/AgentPetsCore/Models/PetAppearance.swift`, `Sources/AgentPetsCore/Models/PetAnimationManifest.swift` (Codable shape), `Sources/AgentPets/Views/AnimatedSpriteView.swift` (`PetSpriteCatalog`, `PetAnimationResolver`), `Sources/AgentPets/Dashboard/DefaultsView.swift` + `PetDetailView.swift` (existing pickers + `bind`/`section` helpers), `scripts/verify_runtime_assets.sh`, `Package.swift`.

---

## Creature Onboarding Procedure (reusable — referenced by creature tasks)

Each creature task = run this procedure for one `<id>`. The numeric recipe values (`frameWidth/Height`, per-clip `row`/`frames`) MUST be measured from the actual downloaded sheet — they are not guessable. Steps:

1. **Acquire the source sheet.** Download the pack into `downloads/<pack>/` (git-ignored). Try, in order: (a) direct CC0 zip (OpenGameArt — fetch the content page, extract the attached `.zip` link, `curl` it); (b) itch `download_url` POST flow (as `scripts/fetch_assets.sh` does for Last Tick — needs the pack's `upload_id` from its data page); (c) **if neither works headlessly, STOP and report NEEDS_CONTEXT** so the orchestrator/human drops the zip into `downloads/<pack>/`. Never commit `downloads/`.
2. **Inspect** the relevant PNG: open it / use `python3 -c "from PIL import Image; im=Image.open('PATH'); print(im.size)"` and determine per-frame cell size and which grid row holds which animation + each row's frame count.
3. **Write the recipe** `scripts/sprite_recipes/<id>.json` (schema in Task 2). Map this creature's available clips to all 8 states using the spec's fallback ladder (every state MUST resolve to a real clip).
4. **Slice:** `python3 scripts/slice_sprites.py scripts/sprite_recipes/<id>.json`. This writes `Sources/AgentPets/Resources/Pets/<id>/<state>.png` (one strip per state — the same file may back several states) + `Sources/AgentPets/Resources/Pets/<id>/manifest.json`.
5. **Register resources:** add `.copy("Resources/Pets/<id>")` to the `AgentPets` target `resources:` in `Package.swift`.
6. **Add roster entry:** append `{ "id": "<id>", "displayName": "...", "category": "...", "icon": "<emoji>", "attribution": "<pack-key>" }` to `Sources/AgentPetsCore/Resources/roster.json`.
7. **Verify assets:** `./scripts/verify_runtime_assets.sh` → passes (manifest + all referenced clip files present).
8. **Build + Core tests:** `swift build` clean; `swift test` → green (roster-completeness + parsing tests cover the new id).
9. **Screenshot gate (MANDATORY, fragile-renderer):** build the app, spawn this creature at scale `0.7` and `1.6` across `idle/coding/done/error`, `screencapture -x`, crop, confirm full body / no clipping. (Procedure mirrors the orchestrator's gate; see Task 8.)
10. **Commit:** `feat: add <id> pet (<pack>, <license>)`.

CREDITS: if the pack requires/appreciates attribution (Admurin; any free-commercial pack), ensure it has an entry in `CREDITS.md` (Task 7).

---

## Task 1: Branch + gate

- [ ] **Step 1:** Confirm baseline green (commands above). If `swift test` ≠ 187/0 or assets fail, STOP.
- [ ] **Step 2:** `git checkout -b feature/pet-roster-sprites`
- [ ] **Step 3:** Confirm `python3 -c "import PIL"` works; if not, `pip3 install Pillow` (note in commit later). Proceed.

---

## Task 2: Slicer tool + recipe schema + smoke test

**Files:** Create `scripts/slice_sprites.py`; Test `scripts/test_slice_sprites.py`.

- [ ] **Step 1: Write the failing smoke test** — `scripts/test_slice_sprites.py`:
```python
import json, os, subprocess, tempfile
from PIL import Image

def test_slices_grid_into_strips(tmp_path=None):
    d = tempfile.mkdtemp()
    # synthetic 3-frame x 2-row sheet, 8x8 cells (red row0, blue row1)
    cell = 8
    sheet = Image.new("RGBA", (cell*3, cell*2), (0,0,0,0))
    for x in range(cell*3): 
        for y in range(cell):       sheet.putpixel((x,y),(255,0,0,255))
        for y in range(cell,cell*2):sheet.putpixel((x,y),(0,0,255,255))
    src = os.path.join(d,"sheet.png"); sheet.save(src)
    out = os.path.join(d,"out")
    recipe = {
        "id":"test","displayName":"Test","category":"creature","icon":"🧪",
        "source":src,"frameWidth":cell,"frameHeight":cell,"outputScale":2,
        "clips":{"idle":{"row":0,"frames":3,"fps":6,"loop":True},
                 "walk":{"row":1,"frames":3,"fps":8,"loop":True}},
        "states":{"idle":"idle","coding":"walk","researching":"walk",
                  "waiting_for_user":"idle","done":"idle","blocked":"idle",
                  "error":"idle","long_running":"walk"},
        "outputDir":out
    }
    rp = os.path.join(d,"r.json"); open(rp,"w").write(json.dumps(recipe))
    subprocess.run(["python3","scripts/slice_sprites.py",rp],check=True)
    idle = Image.open(os.path.join(out,"idle.png"))
    assert idle.size == (cell*3*2, cell*2)          # 3 frames * scale2 wide, 1 row * scale2 tall
    m = json.load(open(os.path.join(out,"manifest.json")))
    assert m["appearanceId"]=="test" and m["frameWidth"]==cell*2
    assert set(m["clips"].keys())=={"idle","coding","researching","waiting_for_user","done","blocked","error","long_running"}
    assert m["clips"]["coding"]["file"]=="walk.png" and m["clips"]["coding"]["frames"]==3
    print("OK")

if __name__=="__main__": test_slices_grid_into_strips()
```
- [ ] **Step 2: Run, verify it fails** — `python3 scripts/test_slice_sprites.py` → FAIL (no `slice_sprites.py`).
- [ ] **Step 3: Implement** `scripts/slice_sprites.py`:
```python
#!/usr/bin/env python3
"""Slice a grid sprite sheet into per-state horizontal strips + manifest.json.
Usage: python3 scripts/slice_sprites.py <recipe.json>
Recipe: { id, displayName, category, icon, source, frameWidth, frameHeight,
          outputScale, clips:{name:{row,frames,fps,loop}}, states:{state:clipName},
          outputDir? }  (outputDir defaults to Sources/AgentPets/Resources/Pets/<id>)
"""
import json, os, sys
from PIL import Image

STATES = ["idle","coding","researching","waiting_for_user","done","blocked","error","long_running"]

def main(recipe_path):
    r = json.load(open(recipe_path))
    fw, fh, scale = r["frameWidth"], r["frameHeight"], int(r.get("outputScale",1))
    out = r.get("outputDir") or os.path.join("Sources/AgentPets/Resources/Pets", r["id"])
    os.makedirs(out, exist_ok=True)
    sheet = Image.open(r["source"]).convert("RGBA")
    # 1 strip png per distinct clip name
    clip_files = {}
    for name, c in r["clips"].items():
        n = int(c["frames"]); row = int(c["row"])
        strip = Image.new("RGBA",(fw*n, fh),(0,0,0,0))
        for i in range(n):
            cell = sheet.crop((i*fw, row*fh, i*fw+fw, row*fh+fh))
            strip.paste(cell,(i*fw,0))
        if scale != 1:
            strip = strip.resize((fw*n*scale, fh*scale), Image.NEAREST)
        fn = f"{name}.png"; strip.save(os.path.join(out, fn))
        clip_files[name] = (fn, n)
    # state-keyed manifest (every state -> a clip), via states map + fallback to idle
    clips = {}
    for st in STATES:
        cn = r["states"].get(st) or "idle"
        if cn not in clip_files: cn = next(iter(r["clips"]))  # safety
        fn, n = clip_files[cn]; cdef = r["clips"][cn]
        clips[st] = {"file": fn, "frames": n, "fps": int(cdef["fps"]),
                     "loop": bool(cdef.get("loop", st!="done"))}
    manifest = {
        "appearanceId": r["id"], "displayName": r["displayName"],
        "frameWidth": fw*scale, "frameHeight": fh*scale, "scale": r.get("scale",1),
        "defaultClip": "idle", "clips": clips,
    }
    json.dump(manifest, open(os.path.join(out,"manifest.json"),"w"), indent=2)
    print(f"sliced {r['id']} -> {out} ({len(clip_files)} strips)")

if __name__ == "__main__":
    main(sys.argv[1])
```
- [ ] **Step 4: Run, verify pass** — `python3 scripts/test_slice_sprites.py` → prints `OK`.
- [ ] **Step 5: Commit** `feat: add sprite-sheet slicer (grid -> horizontal strips + manifest)`.

---

## Task 3: Acquire + slice the FOX (first real creature, new default)

**Files:** Create `scripts/sprite_recipes/fox.json`, `Sources/AgentPets/Resources/Pets/fox/*`; Modify `Package.swift`.

- [ ] **Step 1:** Follow the **Creature Onboarding Procedure** steps 1–5 for `fox` from the **OpenGameArt "Animated Wild Animals" (CC0)** pack. Source page: `https://opengameart.org/content/animated-wild-animals`. Acquire the zip into `downloads/wild-animals/`, locate the fox sheet, measure cells/rows. Recipe `category: "animal"`, `icon: "🦊"`. Map states with the ladder: `coding→run`, `researching→walk`, `long_running→walk`, `idle/waiting_for_user/done/blocked/error→idle` (this pack has idle/walk/run only).
- [ ] **Step 2:** Slice: `python3 scripts/slice_sprites.py scripts/sprite_recipes/fox.json`.
- [ ] **Step 3:** In `Package.swift`, add `.copy("Resources/Pets/fox")` to the `AgentPets` target `resources:` array (leave agent-cat/agent-dog for now — removed in Task 5).
- [ ] **Step 4:** `swift build` → compiles (fox folder copied). Confirm `Sources/AgentPets/Resources/Pets/fox/manifest.json` has all 8 state keys and the referenced `.png` files exist.
- [ ] **Step 5: Commit** `feat: add fox pet sprites (OGA Animated Wild Animals, CC0)`.

---

## Task 4: roster.json + PetRoster (Core)

**Files:** Create `Sources/AgentPetsCore/Resources/roster.json`, `Sources/AgentPetsCore/Models/PetRoster.swift`, `Tests/AgentPetsCoreTests/PetRosterTests.swift`; Modify `Package.swift`.

- [ ] **Step 1:** Create `Sources/AgentPetsCore/Resources/roster.json` (start with fox only; creatures append later):
```json
[
  { "id": "fox", "displayName": "Fox", "category": "animal", "icon": "🦊", "attribution": "oga-wild-animals" }
]
```
- [ ] **Step 2:** In `Package.swift`, add a `resources:` block to the `AgentPetsCore` target: `resources: [ .copy("Resources/roster.json") ]`.
- [ ] **Step 3: Write the failing test** — `Tests/AgentPetsCoreTests/PetRosterTests.swift`:
```swift
import XCTest
@testable import AgentPetsCore

final class PetRosterTests: XCTestCase {
    func testRosterLoadsAndContainsFox() {
        let r = PetRoster.shared
        XCTAssertFalse(r.entries.isEmpty)
        XCTAssertTrue(r.contains("fox"))
        XCTAssertEqual(r.displayName(for: "fox"), "Fox")
        XCTAssertEqual(r.icon(for: "fox"), "🦊")
    }
    func testIdsAreUniqueKebab() {
        let ids = PetRoster.shared.entries.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for id in ids { XCTAssertEqual(id, id.lowercased()) ; XCTAssertFalse(id.contains(" ")) }
    }
    func testGroupedByCategoryPreservesOrder() {
        let grouped = PetRoster.shared.grouped()
        XCTAssertFalse(grouped.isEmpty)
        XCTAssertTrue(grouped.allSatisfy { !$0.entries.isEmpty })
    }
    func testIconFallbackForUnknownId() {
        XCTAssertFalse(PetRoster.shared.icon(for: "nope").isEmpty)  // non-empty fallback glyph
    }
}
```
- [ ] **Step 4: Run, verify fail** — `swift test --filter PetRosterTests` → FAIL (no `PetRoster`).
- [ ] **Step 5: Implement** `Sources/AgentPetsCore/Models/PetRoster.swift`:
```swift
import Foundation

public enum PetRosterCategory: String, Codable, CaseIterable, Sendable {
    case animal, creature, monster, object
    public var displayName: String {
        switch self {
        case .animal: return "Animals"; case .creature: return "Creatures"
        case .monster: return "Monsters"; case .object: return "Objects"
        }
    }
}

public struct PetRosterEntry: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let displayName: String
    public let category: PetRosterCategory
    public let icon: String
    public let attribution: String?
}

public final class PetRoster: Sendable {
    public static let shared = PetRoster()
    public let entries: [PetRosterEntry]
    private let byId: [String: PetRosterEntry]

    init(entries: [PetRosterEntry]) {
        self.entries = entries
        self.byId = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private convenience init() {
        let loaded: [PetRosterEntry]
        if let url = Bundle.module.url(forResource: "roster", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([PetRosterEntry].self, from: data),
           !decoded.isEmpty {
            loaded = decoded
        } else {
            loaded = [PetRosterEntry(id: "fox", displayName: "Fox", category: .animal, icon: "🦊", attribution: "oga-wild-animals")]
        }
        self.init(entries: loaded)
    }

    public var ids: Set<String> { Set(entries.map(\.id)) }
    public func contains(_ id: String) -> Bool { byId[id] != nil }
    public func entry(_ id: String) -> PetRosterEntry? { byId[id] }
    public func displayName(for id: String) -> String { byId[id]?.displayName ?? id }
    public func icon(for id: String) -> String { byId[id]?.icon ?? "🐾" }

    public func grouped() -> [(category: PetRosterCategory, entries: [PetRosterEntry])] {
        PetRosterCategory.allCases.compactMap { cat in
            let items = entries.filter { $0.category == cat }
            return items.isEmpty ? nil : (cat, items)
        }
    }
}
```
- [ ] **Step 6: Run, verify pass** — `swift test --filter PetRosterTests` → PASS. Full `swift test` → still green.
- [ ] **Step 7: Commit** `feat: add data-driven PetRoster + roster.json`.

---

## Task 5: PetAppearance → roster-driven (default fox) + migration

**Files:** Modify `Sources/AgentPetsCore/Models/PetAppearance.swift`, `Sources/AgentPetsMCP/main.swift`, `Package.swift`; update `Tests/AgentPetsCoreTests/PetConfigResolverTests.swift` (+ any other cat/dog assertions); Remove `Resources/Pets/agent-cat`, `agent-dog`, `Resources/Pets/downloads/CatnDog`.

- [ ] **Step 1: Write/adjust failing tests** — append to `Tests/AgentPetsCoreTests/PetRosterTests.swift`:
```swift
    func testDefaultIsFox() { XCTAssertEqual(PetAppearance.defaultId, "fox") }
    func testKnownIdsMatchRoster() { XCTAssertEqual(PetAppearance.knownIds, PetRoster.shared.ids) }
    func testLegacyIdsCoerceToDefault() {
        XCTAssertEqual(PetAppearance.resolved(for: "agent-cat"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "agent-dog"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "bogus"), "fox")
        XCTAssertEqual(PetAppearance.resolved(for: "fox"), "fox")
    }
```
- [ ] **Step 2: Run, verify fail** — `swift test --filter PetRosterTests` → FAIL (default still agent-cat).
- [ ] **Step 3: Implement** — rewrite `Sources/AgentPetsCore/Models/PetAppearance.swift`:
```swift
import Foundation

public enum PetAppearance {
    public static let defaultId = "fox"
    public static var knownIds: Set<String> { PetRoster.shared.ids }
    public static func isKnown(_ id: String) -> Bool { PetRoster.shared.contains(id) }
    public static func resolved(for id: String) -> String { isKnown(id) ? id : defaultId }
}
```
- [ ] **Step 4: Remove old assets + Package.swift entries.**
  - Delete dirs: `git rm -r Sources/AgentPets/Resources/Pets/agent-cat Sources/AgentPets/Resources/Pets/agent-dog` and `rm -rf Sources/AgentPets/Resources/Pets/downloads/CatnDog`.
  - In `Package.swift`, remove the `.copy("Resources/Pets/agent-cat")` and `.copy("Resources/Pets/agent-dog")` lines (fox `.copy` from Task 3 remains).
- [ ] **Step 5: Update other tests/refs** — in `Tests/AgentPetsCoreTests/PetConfigResolverTests.swift`, replace `agent-cat`/`agent-dog` expectations with `fox` (and roster ids where a tool default is exercised; pick `fox`). Grep `agent-cat\|agent-dog` across `Sources`/`Tests` and fix any remaining default expectations. In `Sources/AgentPetsMCP/main.swift`, change the `set_pet` appearance description from "e.g. agent-cat or agent-dog" to "e.g. fox, slime, mushroom (see roster)".
- [ ] **Step 6: Run** — `swift build` clean; `swift test` → green (defaults now `fox`).
- [ ] **Step 7: Commit** `feat: roster-driven PetAppearance, fox default, drop cat/dog`.

---

## Task 6: Dashboard grouped-menu appearance picker

**Files:** Modify `Sources/AgentPets/Dashboard/DashboardTheme.swift`, `PetDetailView.swift`, `DefaultsView.swift`. (`PetSidebarView` call site `DT.emoji(p.appearanceId)` stays — only `DT.emoji` impl changes.)

- [ ] **Step 1: `DashboardTheme.swift`** — replace `DT.emoji` to delegate to the roster, and add a reusable grouped appearance picker. Replace the `emoji` func and add:
```swift
    static func emoji(_ appearanceId: String) -> String { PetRoster.shared.icon(for: appearanceId) }
```
Add a shared view builder (in `DashboardTheme.swift`, below `DT`):
```swift
struct AppearancePicker: View {
    let selection: String
    let onChange: (String) -> Void
    var body: some View {
        Picker("", selection: Binding(get: { selection }, set: onChange)) {
            ForEach(PetRoster.shared.grouped(), id: \.category) { group in
                Section(group.category.displayName) {
                    ForEach(group.entries) { e in
                        Text("\(e.icon)  \(e.displayName)").tag(e.id)
                    }
                }
            }
        }
        .pickerStyle(.menu).labelsHidden().frame(width: 190)
    }
}
```
(`grouped()` returns tuples; `id: \.category` is `Hashable` via the enum. If the compiler rejects tuple `Identifiable`, map to the category in `ForEach(_, id:)` — `PetRosterCategory` is `Hashable` via `RawRepresentable`.)
- [ ] **Step 2: `PetDetailView.swift`** — replace the segmented appearance `Picker` (the `LabeledContent("Appearance") { Picker… cat/dog… }` block) with:
```swift
                LabeledContent("Appearance") {
                    AppearancePicker(selection: pet.appearanceId) { model.setAppearance(pet.id, $0) }
                }
```
- [ ] **Step 3: `DefaultsView.swift`** — replace the default-appearance segmented picker (lines with `Text("🐱 Cat").tag("agent-cat")…`) with an `AppearancePicker` bound to `defaultAppearance`:
```swift
                    LabeledContent("Default appearance") {
                        AppearancePicker(selection: model.defaults.defaultAppearance ?? PetAppearance.defaultId) {
                            model.defaults.defaultAppearance = $0; model.saveDefaults()
                        }
                    }
```
  And replace the per-tool appearance rows' inner cat/dog picker (`toolAppearanceRow`) so it uses `AppearancePicker` bound to `toolDefaults[tool, default: PetToolDefault()].appearance` (preserve the existing read/write-through-`saveDefaults` pattern; fallback `PetAppearance.defaultId`).
- [ ] **Step 4:** `swift build` → compiles. `swift test` → 187+ green (no Core change here).
- [ ] **Step 5: Manual check (non-blocking note):** the grouped menu lists Animals → Fox (only fox until more creatures land). Full picker QA happens after Task 8.
- [ ] **Step 6: Commit** `feat: category-grouped appearance picker in dashboard`.

---

## Task 7: verify_runtime_assets roster completeness + CREDITS + fetch docs

**Files:** Modify `scripts/verify_runtime_assets.sh`, `scripts/fetch_assets.sh`; Create `CREDITS.md`.

- [ ] **Step 1:** Extend `scripts/verify_runtime_assets.sh` — after its existing checks, add a roster-completeness pass (read the repo files directly, no bundle):
```bash
# --- roster completeness: every roster id has a manifest + all referenced clip files ---
ROSTER="Sources/AgentPetsCore/Resources/roster.json"
PETS="Sources/AgentPets/Resources/Pets"
ids=$(python3 -c "import json;print(' '.join(e['id'] for e in json.load(open('$ROSTER'))))")
for id in $ids; do
  man="$PETS/$id/manifest.json"
  [ -f "$man" ] || { echo "MISSING manifest: $man"; exit 1; }
  files=$(python3 -c "import json;m=json.load(open('$man'));print(' '.join(sorted({c['file'] for c in m['clips'].values()})))")
  # all 8 states present
  python3 -c "import json,sys;m=json.load(open('$man'));req={'idle','coding','researching','waiting_for_user','done','blocked','error','long_running'};sys.exit(0 if req<=set(m['clips']) else 1)" \
    || { echo "INCOMPLETE states in $man"; exit 1; }
  for f in $files; do [ -f "$PETS/$id/$f" ] || { echo "MISSING clip: $PETS/$id/$f"; exit 1; }; done
done
echo "roster assets verified ($(echo $ids | wc -w | tr -d ' ') creatures)"
```
  Run: `./scripts/verify_runtime_assets.sh` → ends with "runtime assets verified" + "roster assets verified (1 creatures)".
- [ ] **Step 2:** Create `CREDITS.md`:
```markdown
# Credits — Pet Sprites

Pixel-art pet sprites are sourced from the following open-source packs. CC0 packs are
credited as a courtesy; packs whose license requests/requires attribution are listed as required.

| Pack | Author | License | URL |
|------|--------|---------|-----|
| Animated Wild Animals | ScratchIO | CC0 | https://opengameart.org/content/animated-wild-animals |
| Monsters Creatures Fantasy | LuizMelo | CC0 | https://luizmelo.itch.io/monsters-creatures-fantasy |
| Fire Worm | LuizMelo | CC0 | https://luizmelo.itch.io/fire-worm |
| DungeonTileset II | 0x72 | CC0 | https://0x72.itch.io/dungeontileset-ii |
| 16x16 Robot Tileset | 0x72 | CC0 | https://0x72.itch.io/16x16-robot-tileset |
| Dog / Bird | inmenus | CC0 | https://inmenus.itch.io/ |
| Enemy Slime / Enemy Galore | Admurin | Free for commercial use; attribution appreciated; no resale, no AI training | https://admurin.itch.io/ |

Add a row here whenever a new pack is introduced. Keep `attribution` keys in
`Sources/AgentPetsCore/Resources/roster.json` aligned with the packs above.
```
- [ ] **Step 3:** Add a documented sources block to `scripts/fetch_assets.sh` (comment header listing the pack URLs above; vendored strips are source of truth — no behavior change required). Keep existing CatnDog/last-tick logic OR replace with a comment noting assets are now vendored; do not break the script's `set -euo pipefail`.
- [ ] **Step 4: Commit** `chore: roster asset verification + CREDITS`.

---

## Task 8: First creature batch (proves the pipeline end-to-end)

**Files:** Per-creature recipes + `Resources/Pets/<id>/*` + `roster.json` + `Package.swift` for: `slime` (Admurin spiked — attribution), `mushroom` (LuizMelo CC0), `flying-eye` (LuizMelo CC0), `bird` (inmenus or ma9ici4n CC0), `robot` (0x72 CC0).

- [ ] **Step 1:** For EACH of the 5 ids, run the **Creature Onboarding Procedure** (steps 1–8): acquire → inspect → recipe (`scripts/sprite_recipes/<id>.json`) → slice → `Package.swift` `.copy` → `roster.json` entry → `verify` → build/test. Categories: `slime`→creature 🟢, `mushroom`→creature 🍄, `flying-eye`→creature 👁️, `bird`→animal 🐦, `robot`→object 🤖. Use the state ladder per pack's available clips (LuizMelo: idle/run/takehit → `coding/long_running→run`, `error/blocked→takehit`, rest→idle; Admurin slime has idle/run/jump/hit → map `done→jump`, `coding→run`, `error/blocked→hit`; 0x72 robot may be near-static → all states→its idle/only frame, mark loop true).
- [ ] **Step 2: `swift test`** → green; `./scripts/verify_runtime_assets.sh` → "roster assets verified (6 creatures)".
- [ ] **Step 3: Screenshot gate (MANDATORY).** Build + run, then for a representative spread spawn pets at scale extremes and confirm no clipping. There is no scale API; use the dashboard size slider OR a temporary throwaway scale hook on the spawn route (revert before commit — do NOT keep it). Procedure:
```bash
swift build && pkill -x AgentPets 2>/dev/null; sleep 1
./script/build_and_run.sh --verify >/dev/null 2>&1; sleep 2
# spawn each new creature (default scale); for scale extremes use the dashboard slider or temp hook
for id in fox slime mushroom flying-eye bird robot; do
  curl -s -X POST 127.0.0.1:47771/v1/pets -d "{\"id\":\"q-$id\",\"name\":\"$id\",\"state\":\"done\",\"appearanceId\":\"$id\"}" >/dev/null
done
sleep 2; screencapture -x /tmp/roster-batch1.png
for id in fox slime mushroom flying-eye bird robot; do curl -s -X DELETE 127.0.0.1:47771/v1/pets/q-$id >/dev/null; done
pkill -x AgentPets
```
  Open `/tmp/roster-batch1.png` (crop with `sips`), confirm each creature renders a full body in its panel; then verify the two scale extremes (0.7, 1.6) on at least `fox` + `slime` via the dashboard slider or a reverted temp hook. If clipping at 1.6, lower that creature's `manifest.scale` and re-verify (NEVER change `PetPanelMetrics`/windowing/centering).
- [ ] **Step 4: Commit** per creature (`feat: add <id> pet (<pack>, <license>)`) — 5 commits, or one per creature as the procedure says.

---

## Task 9: Animals batch

**Files:** recipes + assets + roster + Package.swift for: `wolf`, `bear`, `deer`, `rabbit`, `boar` (all OGA Wild Animals, CC0), `dog` (inmenus, CC0).

- [ ] **Step 1:** Run the **Creature Onboarding Procedure** for each (category `animal`; icons 🐺🐻🦌🐰🐗🐶). All from already-downloaded packs where possible (Wild Animals zip already in `downloads/` from Task 3/8). State ladder: idle/walk/run → `coding→run`, `researching/long_running→walk`, reactions→idle.
- [ ] **Step 2:** `./scripts/verify_runtime_assets.sh` → "(12 creatures)"; `swift test` green.
- [ ] **Step 3: Screenshot gate** for this batch (spawn wolf/bear/deer/rabbit/boar/dog, capture, confirm no clipping; spot-check scale extremes on two).
- [ ] **Step 4: Commit** per creature.

---

## Task 10: Creatures + monsters batch

**Files:** recipes + assets + roster + Package.swift for: `goblin`, `skeleton` (LuizMelo CC0), `fire-worm` (LuizMelo CC0), `slug`, `imp`, `lizard`, `orc` (0x72 DungeonTileset II, CC0; idle/walk only), and one more Admurin slime variant `slime-king` (attribution).

- [ ] **Step 1:** Run the **Creature Onboarding Procedure** for each (categories: goblin/skeleton/fire-worm/slime-king→creature; slug/imp/lizard/orc→monster; icons 👺💀🔥🐌😈🦎👹🟩). 0x72 monsters have idle/walk only → ladder maps all motion→walk, reactions→idle. fire-worm/goblin/skeleton have idle/walk/attack/takehit/death → map `error→death`(loop), `blocked→takehit`, `done→idle`.
- [ ] **Step 2:** `./scripts/verify_runtime_assets.sh` → final count ("~20 creatures"); `swift test` green.
- [ ] **Step 3: Screenshot gate** for this batch.
- [ ] **Step 4: Commit** per creature. If any creature's frames can't be cleanly sliced or it renders broken, DROP it (omit recipe + roster entry + Package.swift line) and note it in the final report — do not ship a broken pet.

---

## Task 11: Final verification + docs + review

- [ ] **Step 1: Full queue:** `git diff --check`; `swift test` (expect 187 + new Core tests, 0 failures); `./scripts/verify_runtime_assets.sh` (runtime + roster assets verified, full count); `./script/build_and_run.sh --verify` (EXIT 0).
- [ ] **Step 2: Combined screenshot gate** across a representative sample spanning all categories at scale 0.7 and 1.6 over `idle/coding/done/error` — confirm full bodies / no clipping. Save evidence to `/tmp/roster-final.png`.
- [ ] **Step 3: Update docs** — `agent-pets-progress-tracker.md` (add "Pet Roster & Sprites — Complete" row with real counts), `agent-pets-working-handoff.md` (new section: roster, how to add a creature via slicer recipe, the state→clip ladder, picker, CREDITS, legacy-id coercion). Record real test counts + creature count + screenshot path.
- [ ] **Step 4: Final review** — dispatch a read-only reviewer over `main..HEAD`: roster/appearance correctness, legacy-id coercion, no rendering regression (manifest format + scale), Package.swift resource correctness (every roster id has a `.copy`; no orphan), no `downloads/` shipped, picker binding correctness, license/CREDITS coverage. Fix blockers test-first.
- [ ] **Step 5: Commit** `docs: verify pet roster & sprites`.

---

## Self-Review

- **Spec coverage:** slicer + recipe (T2), fox default + acquisition (T3), roster.json + PetRoster (T4), PetAppearance refactor + migration + cat/dog removal (T5), grouped-menu picker + sidebar icon (T6), verify + CREDITS + fetch docs (T7), first batch proving pipeline + screenshot gate (T8), animals (T9), creatures/monsters (T10), final verify+docs+review (T11). All spec sections map to a task.
- **Placeholder scan:** tooling/Core/test tasks carry full code. Creature tasks intentionally defer numeric recipe values (frame sizes/rows) to the executor because they MUST be measured from each downloaded sheet — the procedure makes the measurement + mapping concrete; this is data acquisition, not a code placeholder.
- **Type consistency:** `PetRoster`/`PetRosterEntry`/`PetRosterCategory`, `grouped()`, `icon(for:)`/`displayName(for:)`/`contains(_:)`/`ids`, `PetAppearance.defaultId`/`knownIds`/`resolved(for:)`, `AppearancePicker(selection:onChange:)`, manifest state-keyed `clips` are used consistently across tasks. Reuses existing `DashboardModel.setAppearance`, `saveDefaults`, `DefaultsView` helpers, `PetSpriteCatalog`/`PetAnimationResolver`.
- **Rendering invariant:** no change to windowing/metrics/centering/scale-clamp; per-creature fit handled via `manifest.scale`; mandatory screenshot gate per batch (T8–T11).
- **Back-compat:** `appearanceId` stays a string; legacy `agent-cat`/`agent-dog` coerce to `fox` (tested T5); API/MCP unchanged in shape.
