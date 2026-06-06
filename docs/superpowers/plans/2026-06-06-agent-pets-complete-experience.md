# Agent Pets Complete Experience Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Evolve Agent Pets from the animated MVP into a full native desktop pet experience with multiple pet appearances, richer animation options, controlled sound themes, user preferences, and stronger verification.

**Architecture:** Build on the verified SwiftPM/AppKit/SwiftUI overlay app. Keep the core state model testable in `AgentPetsCore`, keep rendering in SwiftUI/AppKit, keep runtime assets in explicit SwiftPM resources, and introduce future features as independent milestones after the animation/sound polish plan is complete.

**Tech Stack:** SwiftPM, Swift 5.9, AppKit `NSPanel`, SwiftUI, XCTest, JSON manifests, local asset scripts, Kenney CC0 interface sounds, CC0 pet sprite packs.

---

## Scope Guard

Run `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md` first. This complete-experience plan is intentionally broader and should be executed in slices.

Still in scope for the complete native app:

- Multiple animated pet appearances and variants.
- Per-pet animation packs, state clips, reactions, and sound themes.
- Lightweight native controls for choosing appearance, muting sound, and managing active pets.
- CLI/API compatibility with existing smoke commands.
- Verification for overlay behavior, assets, sound policy, and persistence.

Still out of scope unless a later approved spec says otherwise:

- Web/Electron prototype.
- Claude Code parser.
- MCP server.
- Marketplace/distribution backend.
- Always-visible heavy cards or glass HUDs around pets.

## File Structure

- Modify: `Sources/AgentPetsCore/Models/PetAnimationManifest.swift` — add optional clip tags, variant metadata, and sound-theme id fields.
- Create: `Sources/AgentPetsCore/Models/PetAppearanceCatalog.swift` — pure Swift model for available appearances and variants.
- Modify: `Sources/AgentPets/Views/AnimatedSpriteView.swift` — support variant-resolved manifests without changing panel architecture.
- Create: `Sources/AgentPets/Views/PetControlMenuView.swift` — compact native SwiftUI controls for per-pet actions.
- Modify: `Sources/AgentPets/Services/PetPanelManager.swift` — attach controls without adding cards around pet sprites.
- Modify: `Sources/AgentPets/Services/AudioManager.swift` — sound theme resolution, master mute, per-event cooldowns.
- Modify: `Sources/AgentPetsCLI/main.swift` — commands for appearances, sound mute, and pet options.
- Create: `Sources/AgentPets/Resources/Pets/<appearance>/` — additional generated pet packs.
- Create: `Sources/AgentPets/Resources/Sounds/themes/` — explicit small sound-theme resources.
- Create: `Tests/AgentPetsCoreTests/PetAppearanceCatalogTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetSoundPolicyTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetAnimationVariantTests.swift`
- Modify: `docs/superpowers/agent-pets-progress-tracker.md`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

---

### Phase 0: Gate on the Animated MVP

**Files:**
- Read: `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md`
- Read: `docs/superpowers/agent-pets-full-experience-verification.md`

- [ ] **Step 1: Confirm the polish milestone is complete**

Run:

```bash
git status --short --branch
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
pkill -x AgentPets || true
```

Expected:

```text
No uncommitted implementation changes from the polish milestone.
All tests pass.
Runtime assets verify.
The app launches and listens on 127.0.0.1:47771.
```

- [ ] **Step 2: Mark complete-experience work as not started**

Add this row to `docs/superpowers/agent-pets-progress-tracker.md`:

```markdown
| Complete pet experience | Planned | Starts only after animation/audio polish is complete and verified. |
```

- [ ] **Step 3: Commit the gate note**

Run:

```bash
git add docs/superpowers/agent-pets-progress-tracker.md
git commit -m "docs: gate complete pet experience"
```

Expected: commit succeeds.

---

### Phase 1: Appearance Catalog and Variant Model

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetAppearanceCatalog.swift`
- Modify: `Sources/AgentPetsCore/Models/PetAnimationManifest.swift`
- Create: `Tests/AgentPetsCoreTests/PetAppearanceCatalogTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetAnimationVariantTests.swift`

- [ ] **Step 1: Write catalog tests**

Create `Tests/AgentPetsCoreTests/PetAppearanceCatalogTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class PetAppearanceCatalogTests: XCTestCase {
    func testDefaultCatalogContainsCatAndDog() {
        let catalog = PetAppearanceCatalog.defaultCatalog
        XCTAssertEqual(catalog.defaultAppearanceId, "agent-cat")
        XCTAssertNotNil(catalog.appearance(id: "agent-cat"))
        XCTAssertNotNil(catalog.appearance(id: "agent-dog"))
    }

    func testUnknownAppearanceFallsBackToDefault() {
        let catalog = PetAppearanceCatalog.defaultCatalog
        XCTAssertEqual(catalog.resolvedAppearanceId("missing-pack"), "agent-cat")
    }

    func testAppearanceExposesVariantIds() {
        let catalog = PetAppearanceCatalog.defaultCatalog
        let cat = try XCTUnwrap(catalog.appearance(id: "agent-cat"))
        XCTAssertTrue(cat.variants.contains("default"))
    }
}
```

- [ ] **Step 2: Write variant manifest tests**

Create `Tests/AgentPetsCoreTests/PetAnimationVariantTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class PetAnimationVariantTests: XCTestCase {
    func testManifestDecodesOptionalVariantMetadata() throws {
        let json = """
        {
          "appearanceId": "agent-cat",
          "displayName": "Agent Cat",
          "frameWidth": 128,
          "frameHeight": 128,
          "defaultClip": "idle",
          "defaultVariant": "default",
          "variants": ["default", "calico"],
          "soundTheme": "soft",
          "clips": {
            "idle": { "file": "idle.png", "frames": 10, "fps": 6, "loop": true }
          }
        }
        """.data(using: .utf8)!

        let manifest = try JSONDecoder().decode(PetAnimationManifest.self, from: json)
        XCTAssertEqual(manifest.defaultVariant, "default")
        XCTAssertEqual(manifest.variants, ["default", "calico"])
        XCTAssertEqual(manifest.soundTheme, "soft")
    }
}
```

- [ ] **Step 3: Run tests and verify failure**

Run:

```bash
swift test --filter PetAppearanceCatalogTests
swift test --filter PetAnimationVariantTests
```

Expected: FAIL because `PetAppearanceCatalog`, `defaultVariant`, `variants`, and `soundTheme` do not exist.

- [ ] **Step 4: Implement catalog model**

Create `Sources/AgentPetsCore/Models/PetAppearanceCatalog.swift`:

```swift
import Foundation

public struct PetAppearanceEntry: Equatable, Sendable {
    public var id: String
    public var displayName: String
    public var variants: [String]

    public init(id: String, displayName: String, variants: [String] = ["default"]) {
        self.id = id
        self.displayName = displayName
        self.variants = variants.isEmpty ? ["default"] : variants
    }
}

public struct PetAppearanceCatalog: Equatable, Sendable {
    public var defaultAppearanceId: String
    public var appearances: [PetAppearanceEntry]

    public init(defaultAppearanceId: String, appearances: [PetAppearanceEntry]) {
        self.defaultAppearanceId = defaultAppearanceId
        self.appearances = appearances
    }

    public static let defaultCatalog = PetAppearanceCatalog(
        defaultAppearanceId: "agent-cat",
        appearances: [
            PetAppearanceEntry(id: "agent-cat", displayName: "Agent Cat"),
            PetAppearanceEntry(id: "agent-dog", displayName: "Agent Dog")
        ]
    )

    public func appearance(id: String) -> PetAppearanceEntry? {
        appearances.first { $0.id == id }
    }

    public func resolvedAppearanceId(_ id: String?) -> String {
        guard let id, appearance(id: id) != nil else {
            return defaultAppearanceId
        }
        return id
    }
}
```

- [ ] **Step 5: Extend manifest metadata**

Add to `PetAnimationManifest`:

```swift
case defaultVariant
case variants
case soundTheme
```

Add public properties:

```swift
public var defaultVariant: String
public var variants: [String]
public var soundTheme: String?
```

Initialize them with:

```swift
defaultVariant: String = "default",
variants: [String] = ["default"],
soundTheme: String? = nil,
```

Decode them with:

```swift
defaultVariant = try container.decodeIfPresent(String.self, forKey: .defaultVariant) ?? "default"
variants = try container.decodeIfPresent([String].self, forKey: .variants) ?? ["default"]
soundTheme = try container.decodeIfPresent(String.self, forKey: .soundTheme)
```

- [ ] **Step 6: Run catalog and manifest tests**

Run:

```bash
swift test --filter PetAppearanceCatalogTests
swift test --filter PetAnimationVariantTests
swift test --filter PetAnimationManifestTests
```

Expected: PASS.

- [ ] **Step 7: Commit catalog model**

Run:

```bash
git add Sources/AgentPetsCore/Models/PetAppearanceCatalog.swift Sources/AgentPetsCore/Models/PetAnimationManifest.swift Tests/AgentPetsCoreTests/PetAppearanceCatalogTests.swift Tests/AgentPetsCoreTests/PetAnimationVariantTests.swift
git commit -m "feat: add pet appearance catalog"
```

Expected: commit succeeds.

---

### Phase 2: More Appearance Packs and Animation Options

**Files:**
- Modify: `scripts/build_sprite_strips.swift`
- Create: `Sources/AgentPets/Resources/Pets/agent-cat-calico/`
- Create: `Sources/AgentPets/Resources/Pets/agent-dog-brown/`
- Modify: `Package.swift`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Extend the strip builder with variant jobs**

Add variant output jobs that reuse approved CC0 frames with deterministic tinting or selected frame sets. Use appearance ids:

```text
agent-cat-calico
agent-dog-brown
```

Each variant must include these files:

```text
idle.png
run.png
walk.png
jump.png
slide.png
hurt.png
manifest.json
```

- [ ] **Step 2: Generate variant assets**

Run:

```bash
./scripts/build_sprite_strips.swift
sips -g pixelWidth -g pixelHeight Sources/AgentPets/Resources/Pets/agent-cat-calico/idle.png
sips -g pixelWidth -g pixelHeight Sources/AgentPets/Resources/Pets/agent-dog-brown/walk.png
```

Expected:

```text
pixelWidth: 1280
pixelHeight: 128
pixelWidth: 1280
pixelHeight: 128
```

- [ ] **Step 3: Add variant manifests**

Each new manifest must use:

```json
{
  "frameWidth": 128,
  "frameHeight": 128,
  "scale": 1,
  "defaultClip": "idle",
  "defaultVariant": "default",
  "variants": ["default"],
  "soundTheme": "soft"
}
```

and the same eight state keys:

```text
idle, coding, researching, waiting_for_user, done, blocked, error, long_running
```

- [ ] **Step 4: Package new appearances**

In `Package.swift`, add explicit resource copies:

```swift
.copy("Resources/Pets/agent-cat-calico"),
.copy("Resources/Pets/agent-dog-brown"),
```

- [ ] **Step 5: Verify all appearance manifests**

Run:

```bash
./scripts/verify_runtime_assets.sh
swift test --filter PetAppearanceCatalogTests
swift test
```

Expected: PASS after `verify_runtime_assets.sh` is expanded to include the new appearances.

- [ ] **Step 6: Commit appearance packs**

Run:

```bash
git add scripts/build_sprite_strips.swift Sources/AgentPets/Resources/Pets/agent-cat-calico Sources/AgentPets/Resources/Pets/agent-dog-brown Package.swift scripts/verify_runtime_assets.sh docs/superpowers/agent-pets-working-handoff.md
git commit -m "feat: add pet appearance variants"
```

Expected: commit succeeds.

---

### Phase 3: Sound Themes and User Mute

**Files:**
- Create: `Sources/AgentPetsCore/Models/PetSoundPolicy.swift`
- Modify: `Sources/AgentPets/Services/AudioManager.swift`
- Modify: `Sources/AgentPets/Resources/Sounds/sounds.json`
- Create: `Sources/AgentPets/Resources/Sounds/themes/soft.json`
- Create: `Tests/AgentPetsCoreTests/PetSoundPolicyTests.swift`
- Modify: `Package.swift`

- [ ] **Step 1: Write sound policy tests**

Create `Tests/AgentPetsCoreTests/PetSoundPolicyTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class PetSoundPolicyTests: XCTestCase {
    func testDefaultPolicyIsQuietAndTransitionOnly() {
        let policy = PetSoundPolicy.defaultPolicy
        XCTAssertLessThanOrEqual(policy.masterVolume, 0.2)
        XCTAssertEqual(policy.cooldownSeconds, 30)
        XCTAssertTrue(policy.enabledEvents.contains(.attention))
        XCTAssertTrue(policy.enabledEvents.contains(.done))
        XCTAssertTrue(policy.enabledEvents.contains(.error))
        XCTAssertFalse(policy.enabledEvents.contains(.spawned))
        XCTAssertFalse(policy.enabledEvents.contains(.blocked))
    }

    func testMutedPolicyDisablesPlayback() {
        let policy = PetSoundPolicy(masterVolume: 0.16, cooldownSeconds: 30, isMuted: true)
        XCTAssertFalse(policy.shouldPlay(.error))
    }
}
```

- [ ] **Step 2: Implement sound policy**

Create `Sources/AgentPetsCore/Models/PetSoundPolicy.swift`:

```swift
import Foundation

public struct PetSoundPolicy: Equatable, Sendable {
    public var masterVolume: Double
    public var cooldownSeconds: TimeInterval
    public var isMuted: Bool
    public var enabledEvents: Set<PetSoundEvent>

    public init(
        masterVolume: Double,
        cooldownSeconds: TimeInterval,
        isMuted: Bool = false,
        enabledEvents: Set<PetSoundEvent> = [.attention, .done, .error]
    ) {
        self.masterVolume = min(max(masterVolume, 0), 1)
        self.cooldownSeconds = max(cooldownSeconds, 0)
        self.isMuted = isMuted
        self.enabledEvents = enabledEvents
    }

    public static let defaultPolicy = PetSoundPolicy(masterVolume: 0.16, cooldownSeconds: 30)

    public func shouldPlay(_ event: PetSoundEvent) -> Bool {
        !isMuted && masterVolume > 0 && enabledEvents.contains(event)
    }
}
```

- [ ] **Step 3: Run policy tests**

Run:

```bash
swift test --filter PetSoundPolicyTests
```

Expected: PASS.

- [ ] **Step 4: Add theme resource**

Create `Sources/AgentPets/Resources/Sounds/themes/soft.json`:

```json
{
  "id": "soft",
  "volume": 0.16,
  "cooldownSeconds": 30,
  "events": {
    "attention": "../attention.aiff",
    "done": "../done.aiff",
    "error": "../error.aiff"
  }
}
```

- [ ] **Step 5: Package theme resource**

In `Package.swift`, add:

```swift
.copy("Resources/Sounds/themes"),
```

- [ ] **Step 6: Commit sound themes**

Run:

```bash
git add Sources/AgentPetsCore/Models/PetSoundPolicy.swift Sources/AgentPets/Services/AudioManager.swift Sources/AgentPets/Resources/Sounds Sources/AgentPets/Resources/Sounds/themes Package.swift Tests/AgentPetsCoreTests/PetSoundPolicyTests.swift
git commit -m "feat: add quiet sound policy"
```

Expected: commit succeeds.

---

### Phase 4: Native Pet Controls

**Files:**
- Create: `Sources/AgentPets/Views/PetControlMenuView.swift`
- Modify: `Sources/AgentPets/Views/PetView.swift`
- Modify: `Sources/AgentPets/Services/PetPanelManager.swift`
- Modify: `Sources/AgentPetsCore/Stores/SessionStore.swift`
- Modify: `Tests/AgentPetsCoreTests/SessionStoreTests.swift`

- [ ] **Step 1: Write store tests for appearance and mute updates**

Add tests to `Tests/AgentPetsCoreTests/SessionStoreTests.swift`:

```swift
func testUpdatesPetAppearance() {
    var store = SessionStore()
    _ = store.spawn(id: "pet", name: "Pet", projectPath: nil, appearanceId: "agent-cat")
    XCTAssertTrue(store.updateAppearance(id: "pet", appearanceId: "agent-dog"))
    XCTAssertEqual(store.sessions.first?.appearanceId, "agent-dog")
}

func testUnknownAppearanceFallsBackToDefault() {
    var store = SessionStore()
    _ = store.spawn(id: "pet", name: "Pet", projectPath: nil, appearanceId: "agent-cat")
    XCTAssertTrue(store.updateAppearance(id: "pet", appearanceId: "missing-pack"))
    XCTAssertEqual(store.sessions.first?.appearanceId, "agent-cat")
}
```

- [ ] **Step 2: Implement `SessionStore.updateAppearance`**

Add:

```swift
@discardableResult
public mutating func updateAppearance(id: String, appearanceId: String) -> Bool {
    guard let index = sessions.firstIndex(where: { $0.id == id }) else {
        return false
    }

    sessions[index].appearanceId = PetAppearanceCatalog.defaultCatalog.resolvedAppearanceId(appearanceId)
    return true
}
```

- [ ] **Step 3: Create compact controls**

Create `PetControlMenuView` as a SwiftUI menu with icon buttons for:

```text
Change Appearance
Mute/Unmute
Remove Pet
Line Up Pets
```

The menu appears only on secondary click or explicit hover affordance. Do not place the pet sprite inside a card.

- [ ] **Step 4: Verify controls do not break overlay behavior**

Run:

```bash
swift test --filter SessionStoreTests
swift test
./script/build_and_run.sh --verify
```

Expected: PASS and the panel remains transparent/always-on-top.

- [ ] **Step 5: Commit native controls**

Run:

```bash
git add Sources/AgentPets/Views/PetControlMenuView.swift Sources/AgentPets/Views/PetView.swift Sources/AgentPets/Services/PetPanelManager.swift Sources/AgentPetsCore/Stores/SessionStore.swift Tests/AgentPetsCoreTests/SessionStoreTests.swift
git commit -m "feat: add native pet controls"
```

Expected: commit succeeds.

---

### Phase 5: CLI/API Complete Pet Options

**Files:**
- Modify: `Sources/AgentPetsCLI/main.swift`
- Modify: `Sources/AgentPets/Services/AgentPetsServer.swift`
- Modify: `Sources/AgentPetsCore/Models/APICodingModels.swift`
- Modify: `Tests/AgentPetsCoreTests/APICodingTests.swift`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Add API model tests**

Add Codable tests for:

```json
{
  "appearanceId": "agent-dog",
  "soundMuted": true
}
```

Expected Swift properties:

```swift
appearanceId == "agent-dog"
soundMuted == true
```

- [ ] **Step 2: Add CLI commands**

Add commands:

```bash
agent-pets appearances
agent-pets appearance <pet-id> <appearance-id>
agent-pets mute <pet-id>
agent-pets unmute <pet-id>
```

Keep existing commands unchanged:

```bash
agent-pets spawn
agent-pets set
agent-pets run
agent-pets lineup
agent-pets list
agent-pets remove
```

- [ ] **Step 3: Verify CLI smoke**

Run:

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets appearances
.build/debug/agent-pets spawn --id complete-cli --name CompleteCLI --state idle --appearance agent-cat
.build/debug/agent-pets appearance complete-cli agent-dog
.build/debug/agent-pets mute complete-cli
.build/debug/agent-pets set complete-cli error --message "quiet failure"
.build/debug/agent-pets unmute complete-cli
.build/debug/agent-pets set complete-cli done --message "audible success"
.build/debug/agent-pets remove complete-cli
pkill -x AgentPets || true
```

Expected:

```text
appearances lists at least agent-cat and agent-dog.
appearance command changes the running pet.
muted error produces no sound.
unmuted done can play the quiet success sound.
```

- [ ] **Step 4: Commit CLI/API options**

Run:

```bash
git add Sources/AgentPetsCLI/main.swift Sources/AgentPets/Services/AgentPetsServer.swift Sources/AgentPetsCore/Models/APICodingModels.swift Tests/AgentPetsCoreTests/APICodingTests.swift docs/superpowers/agent-pets-working-handoff.md
git commit -m "feat: add complete pet CLI options"
```

Expected: commit succeeds.

---

### Phase 6: Comprehensive Verification and Release Handoff

**Files:**
- Modify: `docs/superpowers/agent-pets-full-experience-verification.md`
- Modify: `docs/superpowers/agent-pets-progress-tracker.md`
- Modify: `docs/superpowers/agent-pets-working-handoff.md`

- [ ] **Step 1: Run full verification**

Run:

```bash
git diff --check
swift test
./scripts/verify_runtime_assets.sh
./script/build_and_run.sh --verify
```

Expected: all commands exit 0.

- [ ] **Step 2: Run complete smoke scenario**

Run:

```bash
.build/debug/agent-pets spawn --id cat1 --name CatOne --state idle --appearance agent-cat
.build/debug/agent-pets spawn --id dog1 --name DogOne --state coding --appearance agent-dog
.build/debug/agent-pets lineup --edge right --spacing 12
.build/debug/agent-pets set cat1 researching --message "looking"
.build/debug/agent-pets set dog1 waiting_for_user --message "needs approval"
.build/debug/agent-pets set dog1 error --message "failed"
.build/debug/agent-pets set cat1 done --message "finished"
.build/debug/agent-pets list
.build/debug/agent-pets remove cat1
.build/debug/agent-pets remove dog1
pkill -x AgentPets || true
```

Expected:

```text
Two pets render in separate transparent panels.
Both animate with state-specific clips.
Attention/done/error sounds are quiet and transition-only.
lineup keeps pets on-screen.
```

- [ ] **Step 3: Record release handoff**

Update docs with:

```markdown
- Final test command results.
- Bundle audit result.
- Visual smoke notes.
- Known caveats that remain out of scope.
- CLI smoke commands for a future maintainer.
```

- [ ] **Step 4: Request final review**

Dispatch read-only review agents with:

```text
Review the complete Agent Pets experience. Focus on overlay-windowing regressions, resource packaging, sound spam risk, CLI/API compatibility, and whether any web/Electron or Claude parser scope slipped in. Do not edit files.
```

- [ ] **Step 5: Commit verification docs**

Run:

```bash
git add docs/superpowers/agent-pets-full-experience-verification.md docs/superpowers/agent-pets-progress-tracker.md docs/superpowers/agent-pets-working-handoff.md
git commit -m "docs: verify complete pet experience"
```

Expected: commit succeeds.

---

## Self-Review

- Spec coverage: Extends the approved full-experience direction into a complete native app roadmap.
- Placeholder scan: No unspecified implementation placeholders are required to start Phase 0 or Phase 1.
- Type consistency: Reuses existing `AgentPetState`, `PetAnimationManifest`, `SessionStore`, `AnimatedSpriteView`, `AudioManager`, and CLI/server boundaries.
- Scope risk: This plan is intentionally broad. Execute it phase by phase after the animation/sound polish plan is complete.
