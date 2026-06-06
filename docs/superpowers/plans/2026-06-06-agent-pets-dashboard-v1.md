# Agent Pets — Pet Dashboard v1 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Give each subagent the full task text; do not make them read the whole plan.

**Goal:** A native menu-bar SwiftUI dashboard to edit live pets + defaults, with a live animated pet preview, all in-process on top of the existing `SessionStore`.

**Architecture:** The dashboard runs inside the AgentPets app process and binds `SessionStore` directly (edits flow through `SessionStore` + the existing `.agentPetsStoreChanged` notification — the same path the HTTP API uses, so overlay and dashboard stay in sync). Two new back-compat `PetSession` fields (`scale`, `soundEnabled`) and a `PetConfigWriter` back the size/sound/defaults editing.

**Tech Stack:** SwiftPM, Swift 5.9, AppKit (`NSStatusItem`, `NSWindow`, `NSHostingView`), SwiftUI (`NavigationSplitView`), XCTest. macOS 14+. Zero external deps.

**Spec:** `docs/superpowers/specs/2026-06-06-agent-pets-dashboard-design.md`.

---

## Baseline (must be green before starting)

```bash
git checkout main && swift test          # expect 180 tests, 0 failures
./scripts/verify_runtime_assets.sh        # "runtime assets verified"
git diff --check                          # clean
```
Hard invariants (do not regress): one transparent NSPanel per pet; pet sprite rendering (SpriteFrameView windowing, PetPanelMetrics panel 128 > sprite 72, PetView centering) — if you touch PetView/AnimatedSpriteView/PetPanelMetrics, rebuild + screenshot pets in done/waiting/error/coding and confirm no clipping. Hook driver always exits 0. API stays back-compat; new model fields decode-if-present with safe defaults. Atomic conventional commits ending `Co-Authored-By: Claude Opus 4.8 <noreply@anthropic.com>`; keep `swift test` green.

## File Structure

- Modify: `Sources/AgentPetsCore/Models/PetSession.swift` — add `scale`, `soundEnabled`.
- Modify: `Sources/AgentPetsCore/Stores/SessionStore.swift` — add edit methods.
- Create: `Sources/AgentPetsCore/Config/PetConfigWriter.swift` — write `config.json`.
- Modify: `Sources/AgentPets/Views/PetView.swift` (+ `PetPanelMetrics`) — apply `scale`.
- Modify: `Sources/AgentPets/Services/AudioManager.swift` — honor per-pet `soundEnabled`.
- Create: `Sources/AgentPets/Dashboard/DashboardModel.swift`
- Create: `Sources/AgentPets/Dashboard/DashboardView.swift`
- Create: `Sources/AgentPets/Dashboard/PetSidebarView.swift`
- Create: `Sources/AgentPets/Dashboard/PetDetailView.swift`
- Create: `Sources/AgentPets/Dashboard/PetStageView.swift`
- Create: `Sources/AgentPets/Dashboard/DefaultsView.swift`
- Create: `Sources/AgentPets/Dashboard/DashboardTheme.swift` — color/spacing tokens.
- Create: `Sources/AgentPets/App/MenuBarController.swift`
- Create: `Sources/AgentPets/App/DashboardWindowController.swift`
- Modify: `Sources/AgentPets/App/AppDelegate.swift` — wire menu bar + config-changed.
- Tests under `Tests/AgentPetsCoreTests/`.

Read these existing files first for patterns: `PetSession.swift` (decode-if-present), `SessionStore.swift` (`updateAppearance`/`markEnded`), `PetConfigLoader.swift`, `Models/PetConfigModels.swift`, `AppDelegate.swift`, `Services/PetPanelManager.swift` (`DraggableHostingView`), `Views/PetView.swift`, `Views/AnimatedSpriteView.swift`, `Services/AudioManager.swift`, `Services/LongRunningMonitor.swift`, `Services/DoneLingerMonitor.swift`.

---

### Task 1: Branch + gate

- [ ] **Step 1:** Confirm baseline green (commands above). If not, STOP.
- [ ] **Step 2:** `git checkout -b feature/dashboard-v1`
- [ ] **Step 3:** Commit a tracker note (optional). Proceed.

---

### Task 2: PetSession — `scale` + `soundEnabled` (back-compat)

**Files:** Modify `Sources/AgentPetsCore/Models/PetSession.swift`; Test `Tests/AgentPetsCoreTests/PetSessionTests.swift` (create if absent).

- [ ] **Step 1: Failing test** — append to `PetSessionTests.swift` (mirror existing decode-if-present tests; if the file doesn't exist, create it with this):
```swift
import XCTest
@testable import AgentPetsCore

final class PetSessionScaleSoundTests: XCTestCase {
    func testDecodeWithoutNewFieldsUsesDefaults() throws {
        let json = #"{"id":"a","name":"A","state":"idle","createdAt":0,"updatedAt":0,"colorIndex":0,"appearanceId":"agent-cat","tool":"claude-code"}"#.data(using: .utf8)!
        let s = try JSONCoding.decoder.decode(PetSession.self, from: json)
        XCTAssertEqual(s.scale, 1.0)
        XCTAssertNil(s.soundEnabled)
    }
    func testRoundTripPreservesNewFields() throws {
        var s = PetSession(id: "a", name: "A")
        s.scale = 1.3; s.soundEnabled = false
        let data = try JSONCoding.encoder.encode(s)
        let back = try JSONCoding.decoder.decode(PetSession.self, from: data)
        XCTAssertEqual(back.scale, 1.3)
        XCTAssertEqual(back.soundEnabled, false)
    }
}
```
- [ ] **Step 2:** `swift test --filter PetSessionScaleSoundTests` → FAIL (no `scale`/`soundEnabled`).
- [ ] **Step 3: Implement** in `PetSession.swift`:
  - Add to `CodingKeys`: `case scale` and `case soundEnabled`.
  - Add stored props: `public var scale: Double` and `public var soundEnabled: Bool?`.
  - Add init params **last**: `scale: Double = 1.0, soundEnabled: Bool? = nil` and assign.
  - In `init(from:)`: `scale = try container.decodeIfPresent(Double.self, forKey: .scale) ?? 1.0` and `soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled)`.
  - In `encode(to:)`: `try container.encode(scale, forKey: .scale)` and `try container.encodeIfPresent(soundEnabled, forKey: .soundEnabled)`.
  - In `==`: add `lhs.scale == rhs.scale && lhs.soundEnabled == rhs.soundEnabled`.
- [ ] **Step 4:** `swift test --filter PetSessionScaleSoundTests` → PASS. Then full `swift test` → 182 tests, 0 failures.
- [ ] **Step 5: Commit** `feat: add back-compat scale and soundEnabled to PetSession`.

---

### Task 3: SessionStore edit methods

**Files:** Modify `Sources/AgentPetsCore/Stores/SessionStore.swift`; Test `Tests/AgentPetsCoreTests/SessionStoreTests.swift`.

- [ ] **Step 1: Failing tests** — append:
```swift
    func testRenameUpdatesName() {
        let store = SessionStore(dateProvider: { Date(timeIntervalSince1970: 300) })
        _ = store.spawn(id: "p", name: "Old")
        XCTAssertEqual(store.rename(id: "p", name: "New")?.name, "New")
        XCTAssertNil(store.rename(id: "missing", name: "X"))
    }
    func testUpdateToolUpdatesTool() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P", tool: "claude-code")
        XCTAssertEqual(store.updateTool(id: "p", tool: "codex")?.tool, "codex")
    }
    func testUpdateScaleClampsAndSets() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P")
        XCTAssertEqual(store.updateScale(id: "p", scale: 1.3)?.scale, 1.3)
        XCTAssertEqual(store.updateScale(id: "p", scale: 9)?.scale, 1.6)   // clamped max
        XCTAssertEqual(store.updateScale(id: "p", scale: 0)?.scale, 0.7)   // clamped min
    }
    func testSetSoundSetsOverride() {
        let store = SessionStore()
        _ = store.spawn(id: "p", name: "P")
        XCTAssertEqual(store.setSound(id: "p", enabled: false)?.soundEnabled, false)
    }
```
- [ ] **Step 2:** `swift test --filter SessionStoreTests` → FAIL.
- [ ] **Step 3: Implement** in `SessionStore.swift` (mirror `updateAppearance`; each bumps `updatedAt = dateProvider()`):
```swift
    public static let scaleRange: ClosedRange<Double> = 0.7...1.6

    @discardableResult public func rename(id: String, name: String) -> PetSession? {
        mutate(id) { $0.name = name }
    }
    @discardableResult public func updateTool(id: String, tool: String) -> PetSession? {
        mutate(id) { $0.tool = tool }
    }
    @discardableResult public func updateScale(id: String, scale: Double) -> PetSession? {
        let clamped = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
        return mutate(id) { $0.scale = clamped }
    }
    @discardableResult public func setSound(id: String, enabled: Bool?) -> PetSession? {
        mutate(id) { $0.soundEnabled = enabled }
    }
    private func mutate(_ id: String, _ block: (inout PetSession) -> Void) -> PetSession? {
        guard var s = sessionsById[id] else { return nil }
        block(&s); s.updatedAt = dateProvider(); sessionsById[id] = s; return s
    }
```
- [ ] **Step 4:** `swift test --filter SessionStoreTests` → PASS. Full `swift test` green.
- [ ] **Step 5: Commit** `feat: add SessionStore rename/tool/scale/sound edit methods`.

---

### Task 4: PetConfigWriter

**Files:** Create `Sources/AgentPetsCore/Config/PetConfigWriter.swift`; Test `Tests/AgentPetsCoreTests/PetConfigWriterTests.swift`.

- [ ] **Step 1: Failing test:**
```swift
import XCTest
@testable import AgentPetsCore

final class PetConfigWriterTests: XCTestCase {
    func testWriteThenLoadRoundTrips() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("apw-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("config.json")
        let config = AgentPetsConfig(defaultAppearance: "agent-dog", defaultStateDepth: .coarse,
            sound: false, doneLingerSeconds: 30, longRunningThresholdSeconds: 20,
            toolDefaults: ["codex": PetToolDefault(appearance: "agent-dog")], rotateAppearances: true)
        try PetConfigWriter.write(config, to: url)
        let loaded = PetConfigLoader(globalConfigURL: url).loadGlobal()
        XCTAssertEqual(loaded, config)
    }
}
```
- [ ] **Step 2:** `swift test --filter PetConfigWriterTests` → FAIL.
- [ ] **Step 3: Implement:**
```swift
import Foundation

public enum PetConfigWriter {
    public static func write(_ config: AgentPetsConfig, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(config).write(to: url, options: .atomic)
    }
    /// Writes the global config to the default Application Support location.
    public static func writeGlobal(_ config: AgentPetsConfig) throws {
        try write(config, to: PetConfigLoader.applicationSupportLoader().globalConfigURL)
    }
}
```
Note: confirm `AgentPetsConfig` encodes all fields (it has a custom `init(from:)` but default `encode` — verify `toolDefaults` etc. round-trip; the test asserts this).
- [ ] **Step 4:** `swift test --filter PetConfigWriterTests` → PASS. Full `swift test` green.
- [ ] **Step 5: Commit** `feat: add PetConfigWriter for global config.json`.

---

### Task 5: Overlay applies per-pet scale + per-pet sound

**Files:** Modify `Sources/AgentPets/Views/PetView.swift` (and `PetPanelMetrics` if separate), `Sources/AgentPets/Services/AudioManager.swift`.

Context: `PetPanelMetrics` panel is 128, sprite 72 → headroom factor ≈ 1.77; clamp 0.7–1.6 (Task 3) keeps the scaled sprite (≤ 115pt) inside the panel. Apply scale as a SwiftUI `.scaleEffect` on the sprite in `PetView`, NOT by changing the panel or sprite frame.

- [ ] **Step 1:** In `PetView`, read the pet's `scale` and apply `.scaleEffect(session.scale)` to the sprite view (centered — ZStack default). Do not alter `SpriteFrameView` windowing, `PetPanelMetrics` constants, or centering.
- [ ] **Step 2:** In `AudioManager.playTransition(...)` (or wherever sound is gated), accept/honor a per-pet `soundEnabled` override when non-nil, else fall back to existing config-driven behavior. (Find the call site in `LocalStatusServer.handle` `/state` route — it calls `audioManager?.playTransition(from:to:)`. Thread the pet's `soundEnabled` through, or have AudioManager look it up.) Keep it minimal; if sound gating is currently global, add an optional `enabled: Bool?` param defaulting to nil = current behavior.
- [ ] **Step 3: Build + visual verify (MANDATORY rendering invariant):**
```bash
swift build && ./script/build_and_run.sh --verify >/dev/null 2>&1; sleep 3
.build/debug/agent-pets spawn --id s1 --name Big --state done --appearance agent-cat
.build/debug/agent-pets spawn --id s2 --name Small --state error --appearance agent-dog
# set scales via the API once Task 6+ wired, OR temporarily via a test; then:
screencapture -x /tmp/scale-check.png
.build/debug/agent-pets remove s1; .build/debug/agent-pets remove s2; pkill -x AgentPets
```
Open `/tmp/scale-check.png`; confirm full bodies, no clipping at scale extremes. If clipping, reduce the clamp max in Task 3 and re-verify.
- [ ] **Step 4: Commit** `feat: apply per-pet scale and sound override in overlay`.

---

### Task 6: DashboardModel (ObservableObject bridge)

**Files:** Create `Sources/AgentPets/Dashboard/DashboardModel.swift`.

This is app-side glue; verify by build + the manual smoke in Task 10. Provide:
```swift
import SwiftUI
import AgentPetsCore

@MainActor
final class DashboardModel: ObservableObject {
    enum Selection: Equatable { case pet(String), defaults }
    @Published private(set) var pets: [PetSession] = []
    @Published var selection: Selection = .defaults
    @Published var defaults: AgentPetsConfig

    private let store: SessionStore
    private var observer: NSObjectProtocol?

    init(store: SessionStore) {
        self.store = store
        self.defaults = PetConfigLoader.applicationSupportLoader().loadGlobal() ?? AgentPetsConfig()
        refresh()
        observer = NotificationCenter.default.addObserver(
            forName: .agentPetsStoreChanged, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        if let first = pets.first { selection = .pet(first.id) }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh() { pets = store.sessions }
    func pet(_ id: String) -> PetSession? { store.session(id: id) }

    // edits → store + notify (same path the API uses)
    private func changed() { NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil) }
    func rename(_ id: String, _ name: String) { store.rename(id: id, name: name); changed() }
    func setAppearance(_ id: String, _ a: String) { store.updateAppearance(id: id, appearanceId: a); changed() }
    func setTool(_ id: String, _ t: String) { store.updateTool(id: id, tool: t); changed() }
    func setState(_ id: String, _ s: AgentPetState) { store.updateState(id: id, state: s); changed() }
    func setScale(_ id: String, _ v: Double) { store.updateScale(id: id, scale: v); changed() }
    func setSound(_ id: String, _ on: Bool) { store.setSound(id: id, enabled: on); changed() }
    func remove(_ id: String) { _ = store.remove(id: id); changed() }
    func spawn() { let p = store.spawn(name: "Pet", initialState: .idle); changed(); selection = .pet(p.id) }

    func saveDefaults() {
        try? PetConfigWriter.writeGlobal(defaults)
        NotificationCenter.default.post(name: .agentPetsConfigChanged, object: nil)
    }
}

extension Notification.Name { static let agentPetsConfigChanged = Notification.Name("agentPetsConfigChanged") }
```
- [ ] **Step 1:** Create the file above. **Step 2:** `swift build` → compiles. **Step 3: Commit** `feat: add DashboardModel bridging SessionStore + config`.

---

### Task 7: DashboardTheme + DashboardView + PetSidebarView

**Files:** Create `DashboardTheme.swift`, `DashboardView.swift`, `PetSidebarView.swift`.

- [ ] **DashboardTheme.swift** — semantic tokens (translate the prototype): warm-coral accent, paper/ink via system-aware colors, spacing, mono font for values:
```swift
import SwiftUI
enum DT {
    static let accent = Color(red: 0.86, green: 0.42, blue: 0.30)     // warm coral
    static let mono = Font.system(.caption, design: .monospaced)
    static func stateColor(_ s: AgentPetState) -> Color {
        switch s { case .coding,.researching: return .green
        case .done: return .blue; case .waitingForUser,.blocked: return .orange
        case .error: return .red; default: return .secondary } }
    static func emoji(_ appearanceId: String) -> String { appearanceId.contains("dog") ? "🐶" : "🐱" }
}
```
- [ ] **DashboardView.swift** — `NavigationSplitView` with sidebar + detail switching on `model.selection`:
```swift
import SwiftUI
import AgentPetsCore
struct DashboardView: View {
    @ObservedObject var model: DashboardModel
    var body: some View {
        NavigationSplitView {
            PetSidebarView(model: model).navigationSplitViewColumnWidth(236)
        } detail: {
            switch model.selection {
            case .pet(let id):
                if let pet = model.pet(id) { PetDetailView(model: model, pet: pet).id(id) }
                else { Text("Pet ended").foregroundStyle(.secondary) }
            case .defaults: DefaultsView(model: model)
            }
        }
        .tint(DT.accent).frame(minWidth: 720, minHeight: 480)
    }
}
```
- [ ] **PetSidebarView.swift** — list of pets (avatar, name, state, tool, status dot) + Defaults + Spawn:
```swift
import SwiftUI
import AgentPetsCore
struct PetSidebarView: View {
    @ObservedObject var model: DashboardModel
    var body: some View {
        List(selection: Binding(
            get: { model.selection },
            set: { if let s = $0 { model.selection = s } })) {
            Section("Running") {
                ForEach(model.pets) { p in
                    HStack(spacing: 10) {
                        Text(DT.emoji(p.appearanceId)).font(.title3)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.name).fontWeight(.semibold)
                            Text("\(p.state.rawValue) · \(p.tool)").font(DT.mono).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Circle().fill(DT.stateColor(p.state)).frame(width: 7, height: 7)
                    }.tag(DashboardModel.Selection.pet(p.id))
                }
            }
            Section {
                Label("Defaults & rules", systemImage: "gearshape").tag(DashboardModel.Selection.defaults)
                Button { model.spawn() } label: { Label("Spawn a pet…", systemImage: "plus") }
            }
        }.listStyle(.sidebar)
    }
}
```
- [ ] **Build** → compiles. **Commit** `feat: dashboard split view + sidebar`.

---

### Task 8: PetStageView (live animated preview) + PetDetailView

**Files:** Create `PetStageView.swift`, `PetDetailView.swift`.

- [ ] **PetStageView.swift** — render the real sprite via the existing animated sprite view, with an idle reaction loop + a reaction trigger. Reuse `AnimatedSpriteView` (read it first to learn its init/API). If reusing the production sprite view is heavy, an acceptable v1 is a `Text(emoji)` stage with the `.scaleEffect(scale)` and SwiftUI animations matching the prototype (idle bob/hop on a timer, reaction on change), clearly TODO-marked to swap to the real sprite. Prefer the real sprite. Provide a `reaction(for state:)` mapping mirroring the prototype (done→celebrate, error/blocked→shake, waiting→look, coding/researching→active). Honor reduced-motion via `@Environment(\.accessibilityReduceMotion)`.
- [ ] **PetDetailView.swift** — stage on top, then sections:
```swift
import SwiftUI
import AgentPetsCore
struct PetDetailView: View {
    @ObservedObject var model: DashboardModel
    let pet: PetSession
    @State private var name: String = ""
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 20) {
            PetStageView(appearanceId: pet.appearanceId, state: pet.state, scale: pet.scale)
                .frame(height: 188).frame(maxWidth: .infinity)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
            section("Identity") {
                LabeledContent("Name") {
                    TextField("Name", text: $name).frame(width: 190)
                        .onSubmit { model.rename(pet.id, name) }
                }
                LabeledContent("Appearance") {
                    Picker("", selection: Binding(get: { pet.appearanceId },
                        set: { model.setAppearance(pet.id, $0) })) {
                        Text("🐱 Cat").tag("agent-cat"); Text("🐶 Dog").tag("agent-dog")
                    }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                }
                LabeledContent("Tool") {
                    Picker("", selection: Binding(get: { pet.tool },
                        set: { model.setTool(pet.id, $0) })) {
                        Text("Claude Code").tag("claude-code"); Text("Codex").tag("codex")
                    }.pickerStyle(.segmented).frame(width: 190).labelsHidden()
                }
            }
            section("Status") {
                LabeledContent("State") {
                    Picker("", selection: Binding(get: { pet.state },
                        set: { model.setState(pet.id, $0) })) {
                        ForEach(AgentPetState.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.frame(width: 190).labelsHidden()
                }
                HStack { Button("Line up") {}; Button("Remove", role: .destructive) { model.remove(pet.id) } }
            }
            section("Appearance quality") {
                LabeledContent("Size") {
                    Slider(value: Binding(get: { pet.scale }, set: { model.setScale(pet.id, $0) }),
                           in: SessionStore.scaleRange).frame(width: 190)
                }
                LabeledContent("Sound on this pet") {
                    Toggle("", isOn: Binding(get: { pet.soundEnabled ?? true },
                        set: { model.setSound(pet.id, $0) })).labelsHidden()
                }
            }
        }.padding(24) }
        .onAppear { name = pet.name }
    }
    @ViewBuilder func section(_ t: String, @ViewBuilder _ c: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t.uppercased()).font(.caption).fontWeight(.semibold)
                .foregroundStyle(.secondary).padding(.bottom, 2)
            Divider(); c()
        }
    }
}
```
- [ ] **Build** → compiles. **Commit** `feat: pet detail editor + live stage`.

---

### Task 9: DefaultsView

**Files:** Create `DefaultsView.swift`. Binds `model.defaults` (an `AgentPetsConfig`), calls `model.saveDefaults()` on change. Fields: default appearance (segmented), state depth (rich/coarse), sound (toggle), rotate (toggle), long-running seconds (TextField/Stepper), done-linger seconds, per-tool default appearance for claude-code + codex, and a footer with the precedence text. Use the same `section` helper pattern. Each control's setter mutates `model.defaults.<field>` then calls `model.saveDefaults()`. (Provide concrete bindings mirroring Task 8's pattern; `toolDefaults` is a `[String: PetToolDefault]` — edit `model.defaults.toolDefaults["codex", default: PetToolDefault()].appearance`.)
- [ ] **Build** → compiles. **Manual:** edit a default, confirm `~/Library/Application Support/AgentPets/config.json` updates (use a throwaway HOME if testing destructively). **Commit** `feat: defaults & rules pane`.

---

### Task 10: MenuBarController + DashboardWindowController + AppDelegate wiring

**Files:** Create `App/MenuBarController.swift`, `App/DashboardWindowController.swift`; modify `App/AppDelegate.swift`.

- [ ] **DashboardWindowController.swift:**
```swift
import AppKit
import SwiftUI
@MainActor
final class DashboardWindowController {
    private var window: NSWindow?
    private let model: DashboardModel
    init(model: DashboardModel) { self.model = model }
    func toggle() {
        if let w = window, w.isVisible { w.orderOut(nil); return }
        show()
    }
    func show() {
        if window == nil {
            let host = NSHostingController(rootView: DashboardView(model: model))
            let w = NSWindow(contentViewController: host)
            w.title = "Agent Pets"; w.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            w.setContentSize(NSSize(width: 820, height: 540)); w.center()
            w.isReleasedWhenClosed = false
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
```
- [ ] **MenuBarController.swift:**
```swift
import AppKit
@MainActor
final class MenuBarController {
    private let item: NSStatusItem
    private let onClick: () -> Void
    init(onClick: @escaping () -> Void) {
        self.onClick = onClick
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "🐾"
        item.button?.target = self
        item.button?.action = #selector(clicked)
    }
    @objc private func clicked() { onClick() }
}
```
- [ ] **AppDelegate.swift** — in `applicationDidFinishLaunching`, after the store/server setup:
```swift
        let dashboardModel = DashboardModel(store: store)
        let windowController = DashboardWindowController(model: dashboardModel)
        self.dashboardWindowController = windowController
        self.menuBarController = MenuBarController { [weak windowController] in windowController?.toggle() }
```
  Add stored props `private var menuBarController: MenuBarController?` and `private var dashboardWindowController: DashboardWindowController?`. Also observe `.agentPetsConfigChanged` to re-apply timing to the monitors (Task 11).
- [ ] **Build + manual smoke:**
```bash
swift build && ./script/build_and_run.sh --verify >/dev/null 2>&1; sleep 3
.build/debug/agent-pets spawn --id d1 --name Demo --state coding --appearance agent-cat
# Click the 🐾 menu-bar item → dashboard window opens; select Demo; the stage animates;
# rename / change appearance / state / size → the on-screen pet updates live.
.build/debug/agent-pets remove d1; pkill -x AgentPets
```
- [ ] **Commit** `feat: menu-bar item opens pet dashboard window`.

---

### Task 11: Config live-apply (timing → monitors)

**Files:** Modify `App/AppDelegate.swift`, hold references to `LongRunningMonitor` / `DoneLingerMonitor` (already stored), and on `.agentPetsConfigChanged` re-read the global config and update thresholds.

- [ ] Add a method on each monitor to update its threshold (or stop+recreate). E.g. `LongRunningMonitor.setThreshold(_:)` and `DoneLingerMonitor.setLinger(_:)` (add a settable stored prop, restart timer not needed — the tick reads it). Simplest: make `thresholdSeconds`/`lingerSeconds` `var` and read live in `tick()`.
- [ ] In AppDelegate's `.agentPetsConfigChanged` observer: `let c = PetConfigLoader.applicationSupportLoader().loadGlobal(); longRunningMonitor.setThreshold(c?.longRunningThresholdSeconds ?? 45); doneLingerMonitor.setLinger(c?.doneLingerSeconds ?? 60)`.
- [ ] **Build** → compiles. **Commit** `feat: live-apply timing config from dashboard`.

---

### Task 12: Verification + docs + final review

- [ ] **Step 1: Full queue:** `git diff --check`; `swift test` (expect ~184+, 0 failures); `./scripts/verify_runtime_assets.sh`; `./script/build_and_run.sh --verify`.
- [ ] **Step 2: Combined manual smoke** — menu bar opens window; live stage idles + reacts; dashboard edit reflects on overlay AND a hook-driven state change reflects in the dashboard; Defaults writes valid config.json; light + dark both correct; scale extremes screenshot shows no clipping.
- [ ] **Step 3: Update docs** — `agent-pets-progress-tracker.md` (add Dashboard v1 row → Complete with results), `agent-pets-working-handoff.md` (menu-bar dashboard usage, new PetSession fields, config-writer). Record real test counts + smoke output.
- [ ] **Step 4: Final review** — dispatch a read-only reviewer over `main..HEAD`: SwiftUI ↔ store sync correctness, no rendering regression (scale clamp), back-compat of new fields, no retain cycles in DashboardModel/observers, accessory-app window focus. Fix blockers test-first.
- [ ] **Step 5: Commit** `docs: verify pet dashboard v1`.

---

## Self-Review

- **Spec coverage:** menu-bar window (T10), master-detail (T7), per-pet edit identity/state/appearance/scale/sound (T2,3,8), live stage (T8), defaults pane + writer (T4,9), in-process store binding (T6), overlay scale + sound (T5), config live-apply (T11), native visual system (T7 theme), verification (T12). All spec sections map to a task.
- **Placeholder scan:** Core/store/writer tasks carry full TDD code. SwiftUI view tasks carry concrete view code; the stage (T8) names a clear acceptable-fallback with a TODO to swap in the real sprite — flagged, not hand-waved.
- **Type consistency:** `scale`/`soundEnabled`, `SessionStore.scaleRange`, `DashboardModel.Selection`, `rename/updateTool/updateScale/setSound`, `PetConfigWriter.write/writeGlobal`, `.agentPetsConfigChanged` are used consistently across tasks. Reuses existing `updateAppearance`/`updateState`/`spawn`/`remove`, `.agentPetsStoreChanged`, `AnimatedSpriteView`, `PetConfigLoader`.
- **Rendering invariant:** scale is a `.scaleEffect` clamped to 0.7–1.6 within panel headroom, with a mandatory screenshot gate (T5, T12). No sprite-windowing/metrics/centering changes.
```
