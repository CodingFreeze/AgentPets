# Agent Pets Animation Sound Polish Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the existing native Agent Pets app visibly animated with cat/dog sprite strips and add one quiet error transition sound.

**Architecture:** Keep the current SwiftPM/AppKit/SwiftUI app architecture intact. Generate deterministic runtime PNG sprite strips from the ignored CC0 CatnDog source cache, point existing manifest v2 files at those strips, wire `AgentPetState.error` to the already downloaded `error.aiff`, and verify with Swift tests, bundle audits, CLI smoke commands, and visual state cycling.

**Tech Stack:** SwiftPM, Swift 5.9, AppKit, SwiftUI, XCTest, local shell scripts, bundled PNG/AIFF resources.

---

## Spec Linkage

This is **M1** of the milestone sequence in `docs/superpowers/specs/2026-06-05-agent-pets-cc-integration-design.md`. M1 (animation/sound polish) is the verified prerequisite gate for M2 (Claude Code hooks + config) and M3 (Codex + MCP). M1 scope is unchanged by that spec — execute and verify this plan first, then proceed to the M2/M3 plan.

## Verified Preconditions (checked 2026-06-05)

These were confirmed against the current code/assets before locking this plan. If any is false at execution time, stop and reconcile:

- **Rendering already animates horizontal strips — no view changes needed.** `Sources/AgentPets/Views/AnimatedSpriteView.swift` (`SpriteFrameView`) offsets a strip by `frameWidth × frameIndex` and clips to one frame; `Sources/AgentPetsCore/Animation/PetAnimationClock.swift` cycles frames by `fps`/`loop`. This plan only supplies real multi-frame strips + manifest frame counts; it must NOT modify the rendering layer.
- **Manifest `scale` is not used by the render path** (only `frameWidth`/`frameHeight` + `PetPanelMetrics`), so changing `64 → 128` and `scale 3 → 1` is render-safe.
- **CC0 CatnDog source frames present** under `Sources/AgentPets/Resources/Pets/downloads/CatnDog/png/{cat,dog}/` with exact counts: `Idle 10, Run 8, Walk 10, Jump 8, Slide 10, Hurt 10` — matching the builder jobs below. If missing, extract `Sources/AgentPets/Resources/Pets/downloads/CatnDog.zip` first; never commit the download cache.
- **`error.aiff` present** at `Sources/AgentPets/Resources/Sounds/error.aiff` (~12KB) and currently in `Package.swift` `exclude`; Task 4 moves it to `resources`.
- **Current `sounds.json`** = `volume 0.25`, events `attention` + `done`; Task 4 sets `0.16` + adds `error`.

---

## Scope Guard

This plan is the next polish milestone only:

- In scope: multi-frame cat/dog animation clips, manifest updates, one quiet `error` sound, verification docs.
- Out of scope: web/Electron prototypes, Claude Code parser, daemon work, marketplace, new pet picker UI, new overlay/windowing architecture.
- Keep one transparent always-on-top `NSPanel` per pet.
- Treat Ruflo as a ledger only. Codex or the next agent edits files and runs tests.

## File Structure

- Create: `scripts/build_sprite_strips.swift` — deterministic local asset builder that stitches CatnDog frame PNGs into horizontal strips.
- Create: `scripts/verify_runtime_assets.sh` — resource smoke test for manifests, committed strips, sound manifest, and bundle exclusions.
- Modify: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json` — cat state-to-clip mapping with real frame counts.
- Modify: `Sources/AgentPets/Resources/Pets/agent-dog/manifest.json` — dog state-to-clip mapping with real frame counts.
- Create/replace generated assets:
  - `Sources/AgentPets/Resources/Pets/agent-cat/idle.png`
  - `Sources/AgentPets/Resources/Pets/agent-cat/run.png`
  - `Sources/AgentPets/Resources/Pets/agent-cat/walk.png`
  - `Sources/AgentPets/Resources/Pets/agent-cat/jump.png`
  - `Sources/AgentPets/Resources/Pets/agent-cat/slide.png`
  - `Sources/AgentPets/Resources/Pets/agent-cat/hurt.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/idle.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/run.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/walk.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/jump.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/slide.png`
  - `Sources/AgentPets/Resources/Pets/agent-dog/hurt.png`
- Modify: `Sources/AgentPetsCore/Models/AgentPetState.swift` — map `.error` to `.error`.
- Modify: `Sources/AgentPets/Resources/Sounds/sounds.json` — add `"error": "error.aiff"` and lower default volume.
- Modify: `Package.swift` — include `Resources/Sounds/error.aiff` in copied resources.
- Modify: `Tests/AgentPetsCoreTests/AgentPetStateTests.swift` — assert sound policy.
- Modify: `docs/superpowers/agent-pets-progress-tracker.md` — mark this polish work and commands.
- Modify: `docs/superpowers/agent-pets-working-handoff.md` — leave resume notes for the next agent.

---

### Task 1: Record the Polish Baseline

**Files:**
- Modify: `docs/superpowers/agent-pets-progress-tracker.md`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Confirm repo state**

Run:

```bash
git status --short --branch
swift test
./script/build_and_run.sh --verify
pkill -x AgentPets || true
```

Expected:

```text
swift test exits 0.
--verify reports AgentPets is listening on 127.0.0.1:47771.
Only known untracked local handoff/context files remain.
```

- [ ] **Step 2: Update tracker with active polish milestone**

Add this lane table row to `docs/superpowers/agent-pets-progress-tracker.md`:

```markdown
| Animation/audio polish | In progress | Plan: `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md`; scope is sprite strips, manifests, quiet error sound, and verification. |
```

- [ ] **Step 3: Update handoff with exact next-plan pointer**

Add this note to `docs/superpowers/agent-pets-working-handoff.md`:

```markdown
- Next approved scope: implement `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md` first. Do not start the comprehensive complete-experience plan until this polish milestone is verified.
```

- [ ] **Step 4: Commit docs baseline**

Run:

```bash
git add docs/superpowers/agent-pets-progress-tracker.md docs/superpowers/agent-pets-working-handoff.md docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md
git commit -m "docs: plan animation and sound polish"
```

Expected: commit succeeds.

---

### Task 2: Add a Deterministic Sprite Strip Builder

**Files:**
- Create: `scripts/build_sprite_strips.swift`

- [ ] **Step 1: Create the builder**

Create `scripts/build_sprite_strips.swift` with this content:

```swift
#!/usr/bin/env swift
import AppKit
import Foundation

struct ClipJob {
    let sourceAnimal: String
    let sourceAction: String
    let outputAppearance: String
    let outputFile: String
    let frames: Int
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sourceRoot = root.appendingPathComponent("Sources/AgentPets/Resources/Pets/downloads/CatnDog/png")
let outputRoot = root.appendingPathComponent("Sources/AgentPets/Resources/Pets")
let targetFrameSize = NSSize(width: 128, height: 128)

let jobs: [ClipJob] = [
    .init(sourceAnimal: "cat", sourceAction: "Idle", outputAppearance: "agent-cat", outputFile: "idle.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Run", outputAppearance: "agent-cat", outputFile: "run.png", frames: 8),
    .init(sourceAnimal: "cat", sourceAction: "Walk", outputAppearance: "agent-cat", outputFile: "walk.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Jump", outputAppearance: "agent-cat", outputFile: "jump.png", frames: 8),
    .init(sourceAnimal: "cat", sourceAction: "Slide", outputAppearance: "agent-cat", outputFile: "slide.png", frames: 10),
    .init(sourceAnimal: "cat", sourceAction: "Hurt", outputAppearance: "agent-cat", outputFile: "hurt.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Idle", outputAppearance: "agent-dog", outputFile: "idle.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Run", outputAppearance: "agent-dog", outputFile: "run.png", frames: 8),
    .init(sourceAnimal: "dog", sourceAction: "Walk", outputAppearance: "agent-dog", outputFile: "walk.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Jump", outputAppearance: "agent-dog", outputFile: "jump.png", frames: 8),
    .init(sourceAnimal: "dog", sourceAction: "Slide", outputAppearance: "agent-dog", outputFile: "slide.png", frames: 10),
    .init(sourceAnimal: "dog", sourceAction: "Hurt", outputAppearance: "agent-dog", outputFile: "hurt.png", frames: 10)
]

func sourceURL(for job: ClipJob, index: Int) -> URL {
    sourceRoot
        .appendingPathComponent(job.sourceAnimal)
        .appendingPathComponent("\(job.sourceAction) (\(index)).png")
}

func draw(_ image: NSImage, in rect: NSRect) {
    let original = image.size
    let scale = min(rect.width / original.width, rect.height / original.height)
    let drawSize = NSSize(width: original.width * scale, height: original.height * scale)
    let drawRect = NSRect(
        x: rect.midX - drawSize.width / 2,
        y: rect.midY - drawSize.height / 2,
        width: drawSize.width,
        height: drawSize.height
    )
    image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
}

func makeStrip(for job: ClipJob) throws {
    let outputDirectory = outputRoot.appendingPathComponent(job.outputAppearance)
    try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)

    let stripSize = NSSize(width: targetFrameSize.width * CGFloat(job.frames), height: targetFrameSize.height)
    let image = NSImage(size: stripSize)
    image.lockFocus()
    NSColor.clear.setFill()
    NSRect(origin: .zero, size: stripSize).fill()

    for index in 1...job.frames {
        let url = sourceURL(for: job, index: index)
        guard let frame = NSImage(contentsOf: url) else {
            throw NSError(domain: "BuildSpriteStrips", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Missing source frame: \(url.path)"
            ])
        }
        let rect = NSRect(
            x: CGFloat(index - 1) * targetFrameSize.width,
            y: 0,
            width: targetFrameSize.width,
            height: targetFrameSize.height
        )
        draw(frame, in: rect)
    }

    image.unlockFocus()

    guard
        let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let png = bitmap.representation(using: .png, properties: [:])
    else {
        throw NSError(domain: "BuildSpriteStrips", code: 2, userInfo: [
            NSLocalizedDescriptionKey: "Could not render strip for \(job.outputAppearance)/\(job.outputFile)"
        ])
    }

    try png.write(to: outputDirectory.appendingPathComponent(job.outputFile), options: .atomic)
    print("wrote \(job.outputAppearance)/\(job.outputFile) frames=\(job.frames)")
}

for job in jobs {
    try makeStrip(for: job)
}
```

- [ ] **Step 2: Make the builder executable and run it**

Run:

```bash
chmod +x scripts/build_sprite_strips.swift
./scripts/build_sprite_strips.swift
```

Expected output includes:

```text
wrote agent-cat/idle.png frames=10
wrote agent-dog/hurt.png frames=10
```

- [ ] **Step 3: Verify generated dimensions**

Run:

```bash
sips -g pixelWidth -g pixelHeight Sources/AgentPets/Resources/Pets/agent-cat/idle.png
sips -g pixelWidth -g pixelHeight Sources/AgentPets/Resources/Pets/agent-dog/run.png
```

Expected:

```text
pixelWidth: 1280
pixelHeight: 128
pixelWidth: 1024
pixelHeight: 128
```

- [ ] **Step 4: Commit the builder and generated strips**

Run:

```bash
git add scripts/build_sprite_strips.swift Sources/AgentPets/Resources/Pets/agent-cat Sources/AgentPets/Resources/Pets/agent-dog
git commit -m "feat: generate pet sprite strips"
```

Expected: commit succeeds and `git status --short` does not show ignored download cache files.

---

### Task 3: Wire Manifests to Animated Clips

**Files:**
- Modify: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json`
- Modify: `Sources/AgentPets/Resources/Pets/agent-dog/manifest.json`

- [ ] **Step 1: Replace cat manifest**

Set `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json` to:

```json
{
  "appearanceId": "agent-cat",
  "displayName": "Agent Cat",
  "frameWidth": 128,
  "frameHeight": 128,
  "scale": 1,
  "defaultClip": "idle",
  "clips": {
    "idle": { "file": "idle.png", "frames": 10, "fps": 6, "loop": true },
    "coding": { "file": "run.png", "frames": 8, "fps": 9, "loop": true },
    "researching": { "file": "walk.png", "frames": 10, "fps": 7, "loop": true },
    "waiting_for_user": { "file": "slide.png", "frames": 10, "fps": 10, "loop": true },
    "done": { "file": "jump.png", "frames": 8, "fps": 10, "loop": false },
    "blocked": { "file": "hurt.png", "frames": 10, "fps": 7, "loop": true },
    "error": { "file": "hurt.png", "frames": 10, "fps": 10, "loop": true },
    "long_running": { "file": "walk.png", "frames": 10, "fps": 4, "loop": true }
  }
}
```

- [ ] **Step 2: Replace dog manifest**

Set `Sources/AgentPets/Resources/Pets/agent-dog/manifest.json` to:

```json
{
  "appearanceId": "agent-dog",
  "displayName": "Agent Dog",
  "frameWidth": 128,
  "frameHeight": 128,
  "scale": 1,
  "defaultClip": "idle",
  "clips": {
    "idle": { "file": "idle.png", "frames": 10, "fps": 6, "loop": true },
    "coding": { "file": "run.png", "frames": 8, "fps": 9, "loop": true },
    "researching": { "file": "walk.png", "frames": 10, "fps": 7, "loop": true },
    "waiting_for_user": { "file": "slide.png", "frames": 10, "fps": 10, "loop": true },
    "done": { "file": "jump.png", "frames": 8, "fps": 10, "loop": false },
    "blocked": { "file": "hurt.png", "frames": 10, "fps": 7, "loop": true },
    "error": { "file": "hurt.png", "frames": 10, "fps": 10, "loop": true },
    "long_running": { "file": "walk.png", "frames": 10, "fps": 4, "loop": true }
  }
}
```

- [ ] **Step 3: Verify manifests decode through existing tests**

Run:

```bash
swift test --filter PetAnimationManifestTests
swift test --filter PetAnimationClockTests
swift test --filter PetAnimationResolverTests
```

Expected: each command exits 0.

- [ ] **Step 4: Commit manifests**

Run:

```bash
git add Sources/AgentPets/Resources/Pets/agent-cat/manifest.json Sources/AgentPets/Resources/Pets/agent-dog/manifest.json
git commit -m "feat: map pet states to animated clips"
```

Expected: commit succeeds.

---

### Task 4: Add Quiet Error Sound Policy

**Files:**
- Modify: `Sources/AgentPetsCore/Models/AgentPetState.swift`
- Modify: `Sources/AgentPets/Resources/Sounds/sounds.json`
- Modify: `Package.swift`
- Modify: `Tests/AgentPetsCoreTests/AgentPetStateTests.swift`

- [ ] **Step 1: Write the failing state sound test**

In `Tests/AgentPetsCoreTests/AgentPetStateTests.swift`, assert this policy in the existing sound-event test:

```swift
XCTAssertEqual(AgentPetState.waitingForUser.soundEvent, .attention)
XCTAssertEqual(AgentPetState.done.soundEvent, .done)
XCTAssertEqual(AgentPetState.error.soundEvent, .error)
XCTAssertNil(AgentPetState.blocked.soundEvent)
XCTAssertNil(AgentPetState.coding.soundEvent)
XCTAssertNil(AgentPetState.researching.soundEvent)
XCTAssertNil(AgentPetState.idle.soundEvent)
XCTAssertNil(AgentPetState.longRunning.soundEvent)
```

- [ ] **Step 2: Run the test and verify it fails**

Run:

```bash
swift test --filter AgentPetStateTests
```

Expected: FAIL because `.error.soundEvent` is currently `nil`.

- [ ] **Step 3: Implement the sound policy**

Change `AgentPetState.soundEvent` to:

```swift
public var soundEvent: PetSoundEvent? {
    switch self {
    case .waitingForUser:
        return .attention
    case .done:
        return .done
    case .error:
        return .error
    case .idle, .coding, .researching, .blocked, .longRunning:
        return nil
    }
}
```

- [ ] **Step 4: Update sound manifest**

Set `Sources/AgentPets/Resources/Sounds/sounds.json` to:

```json
{
  "volume": 0.16,
  "events": {
    "attention": "attention.aiff",
    "done": "done.aiff",
    "error": "error.aiff"
  }
}
```

- [ ] **Step 5: Package `error.aiff`**

In `Package.swift`, remove `"Resources/Sounds/error.aiff"` from the `exclude` array and add:

```swift
.copy("Resources/Sounds/error.aiff")
```

to the `resources` array immediately after `done.aiff`.

- [ ] **Step 6: Run the sound tests**

Run:

```bash
swift test --filter AgentPetStateTests
```

Expected: PASS.

- [ ] **Step 7: Commit sound policy**

Run:

```bash
git add Sources/AgentPetsCore/Models/AgentPetState.swift Sources/AgentPets/Resources/Sounds/sounds.json Package.swift Tests/AgentPetsCoreTests/AgentPetStateTests.swift
git commit -m "feat: add quiet error sound"
```

Expected: commit succeeds.

---

### Task 5: Add Runtime Asset Verification Script

**Files:**
- Create: `scripts/verify_runtime_assets.sh`

- [ ] **Step 1: Create verification script**

Create `scripts/verify_runtime_assets.sh` with:

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

required_pet_files=(
  "Sources/AgentPets/Resources/Pets/agent-cat/idle.png"
  "Sources/AgentPets/Resources/Pets/agent-cat/run.png"
  "Sources/AgentPets/Resources/Pets/agent-cat/walk.png"
  "Sources/AgentPets/Resources/Pets/agent-cat/jump.png"
  "Sources/AgentPets/Resources/Pets/agent-cat/slide.png"
  "Sources/AgentPets/Resources/Pets/agent-cat/hurt.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/idle.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/run.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/walk.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/jump.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/slide.png"
  "Sources/AgentPets/Resources/Pets/agent-dog/hurt.png"
)

for file in "${required_pet_files[@]}"; do
  test -s "$file" || {
    echo "missing runtime pet asset: $file" >&2
    exit 1
  }
done

/usr/bin/python3 - <<'PY'
import json
from pathlib import Path

root = Path.cwd()
for appearance in ("agent-cat", "agent-dog"):
    manifest_path = root / "Sources" / "AgentPets" / "Resources" / "Pets" / appearance / "manifest.json"
    data = json.loads(manifest_path.read_text())
    assert data["frameWidth"] == 128, manifest_path
    assert data["frameHeight"] == 128, manifest_path
    assert set(data["clips"]) == {
        "idle", "coding", "researching", "waiting_for_user",
        "done", "blocked", "error", "long_running"
    }, manifest_path
    assert data["clips"]["idle"]["frames"] > 1, manifest_path
    assert data["clips"]["coding"]["frames"] > 1, manifest_path
    assert data["clips"]["waiting_for_user"]["frames"] > 1, manifest_path

sounds = json.loads((root / "Sources" / "AgentPets" / "Resources" / "Sounds" / "sounds.json").read_text())
assert sounds["volume"] <= 0.2, sounds
assert sounds["events"] == {
    "attention": "attention.aiff",
    "done": "done.aiff",
    "error": "error.aiff",
}, sounds
PY

if test -d dist/AgentPets.app; then
  download_count="$(find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l | tr -d ' ')"
  test "$download_count" = "0" || {
    echo "bundle includes download cache files: $download_count" >&2
    exit 1
  }
fi

echo "runtime assets verified"
```

- [ ] **Step 2: Run verification script**

Run:

```bash
chmod +x scripts/verify_runtime_assets.sh
./scripts/verify_runtime_assets.sh
```

Expected:

```text
runtime assets verified
```

- [ ] **Step 3: Commit verification script**

Run:

```bash
git add scripts/verify_runtime_assets.sh
git commit -m "test: verify runtime pet assets"
```

Expected: commit succeeds.

---

### Task 6: Full Automated Verification

**Files:**
- Modify: `docs/superpowers/agent-pets-full-experience-verification.md`
- Modify: `docs/superpowers/agent-pets-progress-tracker.md`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Run test and build verification queue**

Run:

```bash
git diff --check
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
```

Expected:

```text
git diff --check exits 0.
swift test exits 0.
runtime assets verified
--verify reports AgentPets is listening on 127.0.0.1:47771.
```

- [ ] **Step 2: Run CLI state-cycle smoke**

Run:

```bash
.build/debug/agent-pets spawn --id anim-cat --name AnimCat --state idle --appearance agent-cat
.build/debug/agent-pets spawn --id anim-dog --name AnimDog --state coding --appearance agent-dog
.build/debug/agent-pets set anim-cat coding --message "coding"
sleep 1
.build/debug/agent-pets set anim-cat waiting_for_user --message "needs input"
sleep 1
.build/debug/agent-pets set anim-cat done --message "complete"
sleep 1
.build/debug/agent-pets set anim-dog error --message "failed"
sleep 1
.build/debug/agent-pets list
.build/debug/agent-pets remove anim-cat
.build/debug/agent-pets remove anim-dog
pkill -x AgentPets || true
```

Expected:

```text
Both pets appear.
Animation frames visibly cycle for idle/coding/waiting/done/error states.
The error transition produces one quiet sound after cooldown rules permit playback.
list shows anim-cat and anim-dog before remove commands.
```

- [ ] **Step 3: Audit packaged resources**

Run:

```bash
find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l
du -sh dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle
```

Expected:

```text
0
Bundle size remains small enough for committed runtime assets; document exact size.
```

- [ ] **Step 4: Update verification and handoff docs**

Add the exact command results to `docs/superpowers/agent-pets-full-experience-verification.md`, update the tracker row to `Complete`, and add any visual caveats to the handoff doc.

- [ ] **Step 5: Commit verification docs**

Run:

```bash
git add docs/superpowers/agent-pets-full-experience-verification.md docs/superpowers/agent-pets-progress-tracker.md docs/superpowers/agent-pets-working-handoff.md
git commit -m "docs: verify animated pet polish"
```

Expected: commit succeeds.

---

### Task 7: Final Review Pass

**Files:**
- All files changed by Tasks 1-6

- [ ] **Step 1: Request code review agents**

Use `superpowers:subagent-driven-development` review between tasks or dispatch read-only review agents at the end with this prompt:

```text
Review Agent Pets animation/sound polish changes. Focus on runtime resource packaging, manifest/frame mismatch, sound spam risk, SwiftPM bundle inclusion, and regressions to one transparent NSPanel per pet. Do not edit files.
```

- [ ] **Step 2: Fix any blocking review findings**

For each blocking finding, write or update a focused test/script first, implement the smallest fix, rerun:

```bash
git diff --check
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
```

Expected: all commands exit 0.

- [ ] **Step 3: Leave app runnable and provide smoke commands**

Confirm:

```bash
./script/build_and_run.sh --verify
```

Then leave these CLI smoke commands in the final handoff:

```bash
.build/debug/agent-pets spawn --id anim-cat --name AnimCat --state idle --appearance agent-cat
.build/debug/agent-pets set anim-cat coding --message "coding"
.build/debug/agent-pets set anim-cat waiting_for_user --message "needs input"
.build/debug/agent-pets set anim-cat done --message "complete"
.build/debug/agent-pets set anim-cat error --message "failed"
.build/debug/agent-pets remove anim-cat
```

- [ ] **Step 4: Final commit if fixes were needed**

Run:

```bash
git status --short
git log --oneline -5
```

Expected: no accidental download-cache files are staged or committed.

---

## Self-Review

- Spec coverage: Covers the approved next scope: animation plus one quiet error sound.
- Placeholder scan: No incomplete placeholder or future-only implementation steps are present.
- Type consistency: Uses existing `AgentPetState`, `PetSoundEvent`, `PetAnimationManifest`, `AnimatedSpriteView`, and SwiftPM resource patterns.
- Risk: The sprite builder depends on local ignored CatnDog source files. If they are missing, restore them by running the existing asset-fetch flow or extracting `Sources/AgentPets/Resources/Pets/downloads/CatnDog.zip`; do not commit the download cache.
