# Agent Pets Overlay MVP Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a native macOS proof of concept where multiple animated Agent Pets can be spawned, dragged, lined up, and updated through a local CLI/API.

**Architecture:** Use a SwiftPM project with one GUI executable (`AgentPets`) and one CLI executable (`agent-pets`). The GUI app owns an in-memory session store, one transparent AppKit `NSPanel` per pet, a local HTTP server, sprite rendering, and optional transition sounds. The CLI is a thin local HTTP client.

**Tech Stack:** SwiftPM, SwiftUI, AppKit, Network.framework, Foundation, AVFoundation/NSSound, XCTest, shell scripts.

---

## Ideal Execution Method For The Next Chat

Use a fresh execution chat and start by reading:

- `agent-pets-project-brief.md`
- `docs/superpowers/specs/2026-06-05-agent-pets-overlay-mvp-design.md`
- this plan file

Then use this workflow:

1. Use `superpowers:using-git-worktrees` or create a feature branch before implementation.
2. Use Ruflo as coordination memory, not as the executor:
   - register/check coordination nodes for `overlay-windowing`, `api-cli`, and `assets-audio`;
   - use `mcp__ruflo.coordination_orchestrate` for planning sync and progress tracking;
   - use Codex directly for file edits, tests, and builds.
3. Use `superpowers:subagent-driven-development` as the primary execution mode.
4. Dispatch parallel no-edit reconnaissance agents first if useful:
   - macOS overlay/windowing review
   - API/CLI contract review
   - asset/audio manifest review
5. Execute implementation tasks sequentially unless agents are in separate worktrees. Each task should be committed after passing tests.
6. After all tasks, run a final code review, `./script/build_and_run.sh --verify`, and CLI smoke tests.

## Handoff Prompt For Next Chat

Paste this into the implementation chat:

```text
We are implementing Agent Pets in /Users/abdullahrana/Documents/Pets.

Use Superpowers. Start by reading:
- agent-pets-project-brief.md
- docs/superpowers/specs/2026-06-05-agent-pets-overlay-mvp-design.md
- docs/superpowers/plans/2026-06-05-agent-pets-overlay-mvp.md

Use superpowers:subagent-driven-development to execute the plan task by task. Use Ruflo as a coordination ledger/swarm tracker only: register or orchestrate nodes for overlay-windowing, api-cli, and assets-audio, but Codex remains the executor that edits files, runs tests, and builds.

Important constraints:
- Build the native SwiftPM/AppKit/SwiftUI MVP, not a web/Electron prototype.
- One transparent always-on-top NSPanel per pet.
- Prove overlay behavior first, then API/CLI, then assets/audio polish.
- Use Last Tick cat assets if the itch free download flow works; otherwise use OpenGameArt CC0 CatnDog.zip fallback.
- Use Kenney CC0 interface sounds, quiet and transition-only.
- Keep all implementation scoped to the MVP. No Claude Code parser yet.

When done, leave the app runnable with ./script/build_and_run.sh and provide the CLI smoke-test commands.
```

## Planned File Structure

Create this structure:

```text
Package.swift
.gitignore
.codex/environments/environment.toml
script/build_and_run.sh
scripts/fetch_assets.sh
Sources/AgentPets/App/AgentPetsApp.swift
Sources/AgentPets/App/AppDelegate.swift
Sources/AgentPets/Services/AudioManager.swift
Sources/AgentPets/Services/LocalStatusServer.swift
Sources/AgentPets/Services/PetPanelManager.swift
Sources/AgentPets/Services/FakeSessionSimulator.swift
Sources/AgentPets/Views/PetView.swift
Sources/AgentPets/Views/SpriteAnimationView.swift
Sources/AgentPets/Views/StatusBadgeView.swift
Sources/AgentPets/Resources/Pets/agent-cat/manifest.json
Sources/AgentPets/Resources/Pets/LICENSES.md
Sources/AgentPets/Resources/Sounds/sounds.json
Sources/AgentPets/Resources/Sounds/LICENSES.md
Sources/AgentPetsCore/Models/AgentPetState.swift
Sources/AgentPetsCore/Models/PetSession.swift
Sources/AgentPetsCore/Models/APIModels.swift
Sources/AgentPetsCore/Models/LayoutModels.swift
Sources/AgentPetsCore/Stores/SessionStore.swift
Sources/AgentPetsCore/Support/JSONCoding.swift
Sources/AgentPetsCLI/main.swift
Tests/AgentPetsCoreTests/AgentPetStateTests.swift
Tests/AgentPetsCoreTests/PetSessionTests.swift
Tests/AgentPetsCoreTests/SessionStoreTests.swift
Tests/AgentPetsCoreTests/LayoutTests.swift
Tests/AgentPetsCoreTests/APICodingTests.swift
```

## Task 1: Scaffold SwiftPM Project And Run Script

**Files:**
- Create: `Package.swift`
- Create: `.gitignore`
- Create: `script/build_and_run.sh`
- Create: `.codex/environments/environment.toml`
- Create: source/test directories listed above

- [ ] **Step 1: Create directory skeleton**

Run:

```bash
mkdir -p \
  .codex/environments \
  script scripts \
  Sources/AgentPets/App \
  Sources/AgentPets/Services \
  Sources/AgentPets/Views \
  Sources/AgentPets/Resources/Pets/agent-cat \
  Sources/AgentPets/Resources/Sounds \
  Sources/AgentPetsCore/Models \
  Sources/AgentPetsCore/Stores \
  Sources/AgentPetsCore/Support \
  Sources/AgentPetsCLI \
  Tests/AgentPetsCoreTests
```

Expected: directories exist.

- [ ] **Step 2: Write `Package.swift`**

Use this exact starting package:

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AgentPets",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "AgentPets", targets: ["AgentPets"]),
        .executable(name: "agent-pets", targets: ["AgentPetsCLI"])
    ],
    targets: [
        .target(
            name: "AgentPetsCore",
            path: "Sources/AgentPetsCore"
        ),
        .executableTarget(
            name: "AgentPets",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPets",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "AgentPetsCLI",
            dependencies: ["AgentPetsCore"],
            path: "Sources/AgentPetsCLI"
        ),
        .testTarget(
            name: "AgentPetsCoreTests",
            dependencies: ["AgentPetsCore"],
            path: "Tests/AgentPetsCoreTests"
        )
    ]
)
```

- [ ] **Step 3: Add `.gitignore`**

Use:

```gitignore
.build/
dist/
.DS_Store
.superpowers/
Sources/AgentPets/Resources/Pets/downloads/
Sources/AgentPets/Resources/Sounds/downloads/
```

- [ ] **Step 4: Add `script/build_and_run.sh`**

Use this project-specific SwiftPM GUI app runner:

```bash
#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="AgentPets"
BUNDLE_ID="dev.agentpets.AgentPets"
MIN_SYSTEM_VERSION="14.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true

swift build
BUILD_BINARY="$(swift build --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
```

Then run:

```bash
chmod +x script/build_and_run.sh
```

- [ ] **Step 5: Add Codex run action**

Write `.codex/environments/environment.toml`:

```toml
# THIS IS AUTOGENERATED. DO NOT EDIT MANUALLY
version = 1
name = "AgentPets"

[setup]
script = ""

[[actions]]
name = "Run"
icon = "run"
command = "./script/build_and_run.sh"
```

- [ ] **Step 6: Add temporary executable entrypoints**

Write `Sources/AgentPets/App/AgentPetsApp.swift`:

```swift
import AppKit
import SwiftUI

@main
struct AgentPetsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Agent Pets", systemImage: "pawprint") {
            Button("Demo") {
                appDelegate.runDemo()
            }
            Button("Line Up") {
                appDelegate.lineUpPets()
            }
            Divider()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}
```

Write `Sources/AgentPets/App/AppDelegate.swift`:

```swift
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func runDemo() {
        print("Demo placeholder")
    }

    func lineUpPets() {
        print("Lineup placeholder")
    }
}
```

Write `Sources/AgentPetsCLI/main.swift`:

```swift
import Foundation

print("agent-pets placeholder")
```

- [ ] **Step 7: Build**

Run:

```bash
swift build
```

Expected: build succeeds.

- [ ] **Step 8: Commit**

```bash
git add Package.swift .gitignore .codex/environments/environment.toml script/build_and_run.sh Sources
git commit -m "chore: scaffold Agent Pets SwiftPM app"
```

## Task 2: Add Core State And Session Model

**Files:**
- Create: `Sources/AgentPetsCore/Models/AgentPetState.swift`
- Create: `Sources/AgentPetsCore/Models/PetSession.swift`
- Create: `Sources/AgentPetsCore/Support/JSONCoding.swift`
- Create: `Tests/AgentPetsCoreTests/AgentPetStateTests.swift`
- Create: `Tests/AgentPetsCoreTests/PetSessionTests.swift`

- [ ] **Step 1: Write failing state tests**

Create `Tests/AgentPetsCoreTests/AgentPetStateTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class AgentPetStateTests: XCTestCase {
    func testAllRawValuesRoundTrip() throws {
        let values = [
            "idle",
            "coding",
            "researching",
            "waiting_for_user",
            "done",
            "blocked",
            "error",
            "long_running"
        ]

        for value in values {
            let state = try XCTUnwrap(AgentPetState(rawValue: value))
            XCTAssertEqual(state.rawValue, value)
        }
    }

    func testAttentionStates() {
        XCTAssertTrue(AgentPetState.waitingForUser.isAttentionState)
        XCTAssertTrue(AgentPetState.blocked.isAttentionState)
        XCTAssertTrue(AgentPetState.error.isAttentionState)
        XCTAssertFalse(AgentPetState.coding.isAttentionState)
    }

    func testSoundEventsOnlyForImportantTransitions() {
        XCTAssertEqual(AgentPetState.waitingForUser.soundEvent, .attention)
        XCTAssertEqual(AgentPetState.done.soundEvent, .done)
        XCTAssertEqual(AgentPetState.blocked.soundEvent, .blocked)
        XCTAssertEqual(AgentPetState.error.soundEvent, .error)
        XCTAssertNil(AgentPetState.coding.soundEvent)
    }
}
```

- [ ] **Step 2: Run tests and verify failure**

Run:

```bash
swift test --filter AgentPetStateTests
```

Expected: fails because `AgentPetState` does not exist.

- [ ] **Step 3: Implement state enum**

Create `Sources/AgentPetsCore/Models/AgentPetState.swift`:

```swift
import Foundation

public enum AgentPetState: String, Codable, CaseIterable, Sendable {
    case idle
    case coding
    case researching
    case waitingForUser = "waiting_for_user"
    case done
    case blocked
    case error
    case longRunning = "long_running"

    public var isAttentionState: Bool {
        switch self {
        case .waitingForUser, .blocked, .error:
            return true
        case .idle, .coding, .researching, .done, .longRunning:
            return false
        }
    }

    public var soundEvent: PetSoundEvent? {
        switch self {
        case .waitingForUser:
            return .attention
        case .done:
            return .done
        case .blocked:
            return .blocked
        case .error:
            return .error
        case .idle, .coding, .researching, .longRunning:
            return nil
        }
    }
}

public enum PetSoundEvent: String, Codable, Sendable {
    case spawned
    case attention
    case done
    case blocked
    case error
}
```

- [ ] **Step 4: Write failing session tests**

Create `Tests/AgentPetsCoreTests/PetSessionTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class PetSessionTests: XCTestCase {
    func testSessionCodableRoundTrip() throws {
        let session = PetSession(
            id: "abc123",
            name: "Frontend",
            projectPath: "/tmp/repo",
            state: .coding,
            createdAt: Date(timeIntervalSince1970: 1),
            updatedAt: Date(timeIntervalSince1970: 2),
            lastMessage: "Editing files",
            colorIndex: 3,
            position: PetPosition(x: 10, y: 20)
        )

        let data = try JSONCoding.encoder.encode(session)
        let decoded = try JSONCoding.decoder.decode(PetSession.self, from: data)

        XCTAssertEqual(decoded.id, "abc123")
        XCTAssertEqual(decoded.name, "Frontend")
        XCTAssertEqual(decoded.projectPath, "/tmp/repo")
        XCTAssertEqual(decoded.state, .coding)
        XCTAssertEqual(decoded.lastMessage, "Editing files")
        XCTAssertEqual(decoded.colorIndex, 3)
        XCTAssertEqual(decoded.position, PetPosition(x: 10, y: 20))
    }
}
```

- [ ] **Step 5: Implement session models and JSON helper**

Create `Sources/AgentPetsCore/Models/PetSession.swift`:

```swift
import Foundation

public struct PetPosition: Codable, Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct PetSession: Codable, Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var projectPath: String?
    public var state: AgentPetState
    public var createdAt: Date
    public var updatedAt: Date
    public var lastMessage: String?
    public var colorIndex: Int
    public var position: PetPosition?

    public init(
        id: String,
        name: String,
        projectPath: String? = nil,
        state: AgentPetState = .idle,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastMessage: String? = nil,
        colorIndex: Int = 0,
        position: PetPosition? = nil
    ) {
        self.id = id
        self.name = name
        self.projectPath = projectPath
        self.state = state
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastMessage = lastMessage
        self.colorIndex = colorIndex
        self.position = position
    }
}
```

Create `Sources/AgentPetsCore/Support/JSONCoding.swift`:

```swift
import Foundation

public enum JSONCoding {
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }()

    public static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
```

- [ ] **Step 6: Run tests**

```bash
swift test --filter AgentPetStateTests
swift test --filter PetSessionTests
```

Expected: both pass.

- [ ] **Step 7: Commit**

```bash
git add Sources/AgentPetsCore Tests/AgentPetsCoreTests
git commit -m "feat: add pet session state model"
```

## Task 3: Add Session Store And Lineup Logic

**Files:**
- Create: `Sources/AgentPetsCore/Models/LayoutModels.swift`
- Create: `Sources/AgentPetsCore/Stores/SessionStore.swift`
- Create: `Tests/AgentPetsCoreTests/SessionStoreTests.swift`
- Create: `Tests/AgentPetsCoreTests/LayoutTests.swift`

- [ ] **Step 1: Write failing store tests**

Create `Tests/AgentPetsCoreTests/SessionStoreTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class SessionStoreTests: XCTestCase {
    func testSpawnUpdateRemoveLifecycle() {
        let store = SessionStore(dateProvider: {
            Date(timeIntervalSince1970: 100)
        })

        let spawned = store.spawn(
            id: "one",
            name: "Frontend",
            projectPath: "/tmp/frontend",
            initialState: .coding
        )

        XCTAssertEqual(spawned.id, "one")
        XCTAssertEqual(store.sessions.count, 1)

        let updated = store.updateState(
            id: "one",
            state: .waitingForUser,
            message: "Approve command"
        )

        XCTAssertEqual(updated?.state, .waitingForUser)
        XCTAssertEqual(updated?.lastMessage, "Approve command")

        XCTAssertTrue(store.remove(id: "one"))
        XCTAssertTrue(store.sessions.isEmpty)
    }

    func testSpawnReplacesExistingIdInsteadOfDuplicating() {
        let store = SessionStore()
        _ = store.spawn(id: "same", name: "First", initialState: .idle)
        _ = store.spawn(id: "same", name: "Second", initialState: .coding)

        XCTAssertEqual(store.sessions.count, 1)
        XCTAssertEqual(store.sessions[0].name, "Second")
        XCTAssertEqual(store.sessions[0].state, .coding)
    }
}
```

- [ ] **Step 2: Write failing lineup tests**

Create `Tests/AgentPetsCoreTests/LayoutTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class LayoutTests: XCTestCase {
    func testRightEdgeLineupPositionsPetsVertically() {
        let sessions = [
            PetSession(id: "a", name: "A"),
            PetSession(id: "b", name: "B"),
            PetSession(id: "c", name: "C")
        ]

        let positions = PetLineup.calculate(
            sessions: sessions,
            request: LineupRequest(edge: .right, spacing: 12),
            visibleFrame: VisibleFrame(x: 0, y: 0, width: 1440, height: 900),
            petSize: PetSize(width: 112, height: 112)
        )

        XCTAssertEqual(positions["a"], PetPosition(x: 1316, y: 776))
        XCTAssertEqual(positions["b"], PetPosition(x: 1316, y: 652))
        XCTAssertEqual(positions["c"], PetPosition(x: 1316, y: 528))
    }
}
```

- [ ] **Step 3: Run tests and verify failure**

```bash
swift test --filter SessionStoreTests
swift test --filter LayoutTests
```

Expected: fails because `SessionStore` and layout types do not exist.

- [ ] **Step 4: Implement layout models**

Create `Sources/AgentPetsCore/Models/LayoutModels.swift`:

```swift
import Foundation

public enum LineupEdge: String, Codable, Sendable {
    case right
    case left
    case top
    case bottom
}

public struct LineupRequest: Codable, Equatable, Sendable {
    public var edge: LineupEdge
    public var spacing: Double

    public init(edge: LineupEdge = .right, spacing: Double = 12) {
        self.edge = edge
        self.spacing = spacing
    }
}

public struct VisibleFrame: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct PetSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public enum PetLineup {
    public static func calculate(
        sessions: [PetSession],
        request: LineupRequest,
        visibleFrame: VisibleFrame,
        petSize: PetSize
    ) -> [String: PetPosition] {
        var result: [String: PetPosition] = [:]

        for (index, session) in sessions.enumerated() {
            let offset = Double(index) * (petSize.height + request.spacing)

            switch request.edge {
            case .right:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + visibleFrame.width - petSize.width - request.spacing,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing - offset
                )
            case .left:
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing - offset
                )
            case .top:
                let horizontalOffset = Double(index) * (petSize.width + request.spacing)
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing + horizontalOffset,
                    y: visibleFrame.y + visibleFrame.height - petSize.height - request.spacing
                )
            case .bottom:
                let horizontalOffset = Double(index) * (petSize.width + request.spacing)
                result[session.id] = PetPosition(
                    x: visibleFrame.x + request.spacing + horizontalOffset,
                    y: visibleFrame.y + request.spacing
                )
            }
        }

        return result
    }
}
```

- [ ] **Step 5: Implement `SessionStore`**

Create `Sources/AgentPetsCore/Stores/SessionStore.swift`:

```swift
import Foundation

public final class SessionStore {
    public typealias DateProvider = () -> Date

    private var sessionsById: [String: PetSession]
    private let dateProvider: DateProvider

    public init(
        sessions: [PetSession] = [],
        dateProvider: @escaping DateProvider = Date.init
    ) {
        self.sessionsById = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
        self.dateProvider = dateProvider
    }

    public var sessions: [PetSession] {
        sessionsById.values.sorted { $0.createdAt < $1.createdAt }
    }

    @discardableResult
    public func spawn(
        id: String = UUID().uuidString,
        name: String,
        projectPath: String? = nil,
        initialState: AgentPetState = .idle
    ) -> PetSession {
        let now = dateProvider()
        let colorIndex = abs(id.hashValue) % 8
        let session = PetSession(
            id: id,
            name: name,
            projectPath: projectPath,
            state: initialState,
            createdAt: sessionsById[id]?.createdAt ?? now,
            updatedAt: now,
            lastMessage: nil,
            colorIndex: colorIndex,
            position: sessionsById[id]?.position
        )
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func updateState(
        id: String,
        state: AgentPetState,
        message: String? = nil
    ) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.state = state
        session.updatedAt = dateProvider()
        session.lastMessage = message
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func updatePosition(id: String, position: PetPosition) -> PetSession? {
        guard var session = sessionsById[id] else { return nil }
        session.position = position
        session.updatedAt = dateProvider()
        sessionsById[id] = session
        return session
    }

    @discardableResult
    public func remove(id: String) -> Bool {
        sessionsById.removeValue(forKey: id) != nil
    }

    public func session(id: String) -> PetSession? {
        sessionsById[id]
    }
}
```

- [ ] **Step 6: Run tests**

```bash
swift test --filter SessionStoreTests
swift test --filter LayoutTests
```

Expected: pass.

- [ ] **Step 7: Commit**

```bash
git add Sources/AgentPetsCore Tests/AgentPetsCoreTests
git commit -m "feat: add session store and lineup logic"
```

## Task 4: Add API Request Models And CLI Client

**Files:**
- Create: `Sources/AgentPetsCore/Models/APIModels.swift`
- Modify: `Sources/AgentPetsCLI/main.swift`
- Create: `Tests/AgentPetsCoreTests/APICodingTests.swift`

- [ ] **Step 1: Write failing API coding tests**

Create `Tests/AgentPetsCoreTests/APICodingTests.swift`:

```swift
import XCTest
@testable import AgentPetsCore

final class APICodingTests: XCTestCase {
    func testSpawnRequestDecodesSnakeCaseState() throws {
        let json = Data("""
        {"id":"abc","name":"Frontend","projectPath":"/tmp/repo","state":"waiting_for_user"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: json)

        XCTAssertEqual(request.id, "abc")
        XCTAssertEqual(request.name, "Frontend")
        XCTAssertEqual(request.projectPath, "/tmp/repo")
        XCTAssertEqual(request.state, .waitingForUser)
    }

    func testStateUpdateRequestDecodesMessage() throws {
        let json = Data("""
        {"state":"blocked","message":"Needs credentials"}
        """.utf8)

        let request = try JSONCoding.decoder.decode(UpdatePetStateRequest.self, from: json)

        XCTAssertEqual(request.state, .blocked)
        XCTAssertEqual(request.message, "Needs credentials")
    }
}
```

- [ ] **Step 2: Implement API models**

Create `Sources/AgentPetsCore/Models/APIModels.swift`:

```swift
import Foundation

public struct SpawnPetRequest: Codable, Equatable, Sendable {
    public var id: String?
    public var name: String
    public var projectPath: String?
    public var state: AgentPetState?

    public init(
        id: String? = nil,
        name: String,
        projectPath: String? = nil,
        state: AgentPetState? = nil
    ) {
        self.id = id
        self.name = name
        self.projectPath = projectPath
        self.state = state
    }
}

public struct UpdatePetStateRequest: Codable, Equatable, Sendable {
    public var state: AgentPetState
    public var message: String?

    public init(state: AgentPetState, message: String? = nil) {
        self.state = state
        self.message = message
    }
}

public struct PetsListResponse: Codable, Equatable, Sendable {
    public var pets: [PetSession]

    public init(pets: [PetSession]) {
        self.pets = pets
    }
}

public struct APIErrorResponse: Codable, Equatable, Sendable {
    public var error: String

    public init(error: String) {
        self.error = error
    }
}
```

- [ ] **Step 3: Run API tests**

```bash
swift test --filter APICodingTests
```

Expected: pass.

- [ ] **Step 4: Replace CLI placeholder with argument parser**

Write `Sources/AgentPetsCLI/main.swift`:

```swift
import Foundation
import AgentPetsCore

enum CLIError: Error, CustomStringConvertible {
    case usage(String)
    case invalidState(String)
    case server(String)

    var description: String {
        switch self {
        case .usage(let message), .invalidState(let message), .server(let message):
            return message
        }
    }
}

struct AgentPetsCLI {
    let baseURL = URL(string: "http://127.0.0.1:47771")!

    func run(arguments: [String]) async throws {
        guard let command = arguments.first else {
            throw CLIError.usage(Self.usage)
        }

        switch command {
        case "spawn":
            try await spawn(Array(arguments.dropFirst()))
        case "set":
            try await set(Array(arguments.dropFirst()))
        case "remove":
            try await remove(Array(arguments.dropFirst()))
        case "lineup":
            try await post(path: "/v1/layout/lineup", body: LineupRequest(edge: .right, spacing: 12))
            print("lined up pets")
        case "demo":
            try await postEmpty(path: "/v1/demo")
            print("started demo")
        case "list":
            let response: PetsListResponse = try await get(path: "/v1/pets")
            for pet in response.pets {
                print("\\(pet.id)\\t\\(pet.state.rawValue)\\t\\(pet.name)")
            }
        default:
            throw CLIError.usage(Self.usage)
        }
    }

    private func spawn(_ args: [String]) async throws {
        let name = value(after: "--name", in: args) ?? "Agent"
        let id = value(after: "--id", in: args)
        let projectPath = value(after: "--project", in: args)
        let stateValue = value(after: "--state", in: args)
        let state = try stateValue.map(parseState)
        let request = SpawnPetRequest(id: id, name: name, projectPath: projectPath, state: state)
        let pet: PetSession = try await post(path: "/v1/pets", body: request)
        print("\\(pet.id)\\t\\(pet.state.rawValue)\\t\\(pet.name)")
    }

    private func set(_ args: [String]) async throws {
        guard args.count >= 2 else {
            throw CLIError.usage("usage: agent-pets set <id> <state> [--message text]")
        }
        let id = args[0]
        let state = try parseState(args[1])
        let message = value(after: "--message", in: args)
        let request = UpdatePetStateRequest(state: state, message: message)
        let pet: PetSession = try await post(path: "/v1/pets/\\(id)/state", body: request)
        print("\\(pet.id)\\t\\(pet.state.rawValue)\\t\\(pet.name)")
    }

    private func remove(_ args: [String]) async throws {
        guard let id = args.first else {
            throw CLIError.usage("usage: agent-pets remove <id>")
        }
        try await delete(path: "/v1/pets/\\(id)")
        print("removed \\(id)")
    }

    private func parseState(_ raw: String) throws -> AgentPetState {
        guard let state = AgentPetState(rawValue: raw) else {
            throw CLIError.invalidState("invalid state: \\(raw)")
        }
        return state
    }

    private func value(after flag: String, in args: [String]) -> String? {
        guard let index = args.firstIndex(of: flag), args.indices.contains(index + 1) else {
            return nil
        }
        return args[index + 1]
    }

    private func get<T: Decodable>(path: String) async throws -> T {
        let (data, response) = try await URLSession.shared.data(from: url(path: path))
        try validate(response: response, data: data)
        return try JSONCoding.decoder.decode(T.self, from: data)
    }

    @discardableResult
    private func post<T: Encodable, U: Decodable>(path: String, body: T) async throws -> U {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONCoding.encoder.encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
        return try JSONCoding.decoder.decode(U.self, from: data)
    }

    private func post<T: Encodable>(path: String, body: T) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONCoding.encoder.encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    private func postEmpty(path: String) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "POST"
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    private func delete(path: String) async throws {
        var request = URLRequest(url: url(path: path))
        request.httpMethod = "DELETE"
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response: response, data: data)
    }

    private func url(path: String) -> URL {
        URL(string: path, relativeTo: baseURL)!
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            if let error = try? JSONCoding.decoder.decode(APIErrorResponse.self, from: data) {
                throw CLIError.server(error.error)
            }
            throw CLIError.server("AgentPets API returned HTTP \\(http.statusCode)")
        }
    }

    static let usage = """
    usage:
      agent-pets spawn [--id id] [--name name] [--project path] [--state state]
      agent-pets set <id> <state> [--message text]
      agent-pets remove <id>
      agent-pets lineup
      agent-pets demo
      agent-pets list
    """
}

do {
    try await AgentPetsCLI().run(arguments: Array(CommandLine.arguments.dropFirst()))
} catch {
    FileHandle.standardError.write(Data("\\(error)\\n".utf8))
    exit(1)
}
```

- [ ] **Step 5: Build CLI**

```bash
swift build --product agent-pets
```

Expected: build succeeds.

- [ ] **Step 6: Commit**

```bash
git add Sources/AgentPetsCore/Models/APIModels.swift Sources/AgentPetsCLI/main.swift Tests/AgentPetsCoreTests/APICodingTests.swift
git commit -m "feat: add local CLI API models"
```

## Task 5: Add Local HTTP Server

**Files:**
- Create: `Sources/AgentPets/Services/LocalStatusServer.swift`
- Modify: `Sources/AgentPets/App/AppDelegate.swift`

- [ ] **Step 1: Implement local server skeleton**

Create `Sources/AgentPets/Services/LocalStatusServer.swift`:

```swift
import Foundation
import Network
import AgentPetsCore

@MainActor
final class LocalStatusServer {
    private let store: SessionStore
    private var listener: NWListener?
    private let port: NWEndpoint.Port

    init(store: SessionStore, port: UInt16 = 47771) {
        self.store = store
        self.port = NWEndpoint.Port(rawValue: port)!
    }

    func start() throws {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters, on: port)
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in
                guard let self else { return }
                connection.start(queue: .main)
                self.receive(on: connection)
            }
        }
        listener.start(queue: .main)
        self.listener = listener
        print("AgentPets API listening on http://127.0.0.1:\\(port)")
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            Task { @MainActor in
                guard let self else { return }
                let response = self.handle(data: data ?? Data())
                connection.send(content: response, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
    }

    private func handle(data: Data) -> Data {
        guard let request = HTTPRequest(data: data) else {
            return HTTPResponse(status: 400, body: APIErrorResponse(error: "invalid HTTP request")).data
        }

        do {
            switch (request.method, request.path) {
            case ("GET", "/v1/pets"):
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            case ("POST", "/v1/pets"):
                let body = try JSONCoding.decoder.decode(SpawnPetRequest.self, from: request.body)
                let pet = store.spawn(
                    id: body.id ?? UUID().uuidString,
                    name: body.name,
                    projectPath: body.projectPath,
                    initialState: body.state ?? .idle
                )
                return HTTPResponse(status: 200, body: pet).data

            case ("POST", let path) where path.hasPrefix("/v1/pets/") && path.hasSuffix("/state"):
                let id = path
                    .replacingOccurrences(of: "/v1/pets/", with: "")
                    .replacingOccurrences(of: "/state", with: "")
                let body = try JSONCoding.decoder.decode(UpdatePetStateRequest.self, from: request.body)
                guard let pet = store.updateState(id: id, state: body.state, message: body.message) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \\(id)")).data
                }
                return HTTPResponse(status: 200, body: pet).data

            case ("DELETE", let path) where path.hasPrefix("/v1/pets/"):
                let id = path.replacingOccurrences(of: "/v1/pets/", with: "")
                guard store.remove(id: id) else {
                    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \\(id)")).data
                }
                return HTTPResponse(status: 204, rawBody: Data()).data

            case ("POST", "/v1/layout/lineup"):
                let lineupRequest = try JSONCoding.decoder.decode(LineupRequest.self, from: request.body)
                NotificationCenter.default.post(name: .agentPetsLineupRequested, object: lineupRequest)
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            case ("POST", "/v1/demo"):
                NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
                return HTTPResponse(status: 200, body: PetsListResponse(pets: store.sessions)).data

            default:
                return HTTPResponse(status: 404, body: APIErrorResponse(error: "route not found")).data
            }
        } catch {
            return HTTPResponse(status: 400, body: APIErrorResponse(error: String(describing: error))).data
        }
    }
}

private struct HTTPRequest {
    var method: String
    var path: String
    var body: Data

    init?(data: Data) {
        guard let text = String(data: data, encoding: .utf8),
              let separator = text.range(of: "\\r\\n\\r\\n"),
              let firstLine = text.components(separatedBy: "\\r\\n").first else {
            return nil
        }

        let parts = firstLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        self.method = String(parts[0])
        self.path = String(parts[1]).components(separatedBy: "?")[0]
        self.body = Data(text[separator.upperBound...].utf8)
    }
}

private struct HTTPResponse {
    var status: Int
    var rawBody: Data

    init<T: Encodable>(status: Int, body: T) {
        self.status = status
        self.rawBody = (try? JSONCoding.encoder.encode(body)) ?? Data()
    }

    init(status: Int, rawBody: Data) {
        self.status = status
        self.rawBody = rawBody
    }

    var data: Data {
        let statusText: String
        switch status {
        case 200: statusText = "OK"
        case 204: statusText = "No Content"
        case 400: statusText = "Bad Request"
        case 404: statusText = "Not Found"
        default: statusText = "OK"
        }

        let header = "HTTP/1.1 \\(status) \\(statusText)\\r\\nContent-Type: application/json\\r\\nContent-Length: \\(rawBody.count)\\r\\n\\r\\n"
        return Data(header.utf8) + rawBody
    }
}

extension Notification.Name {
    static let agentPetsDemoRequested = Notification.Name("agentPetsDemoRequested")
    static let agentPetsLineupRequested = Notification.Name("agentPetsLineupRequested")
}
```

- [ ] **Step 2: Wire server into AppDelegate**

Replace `Sources/AgentPets/App/AppDelegate.swift` with:

```swift
import AppKit
import AgentPetsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SessionStore()
    private var server: LocalStatusServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let server = LocalStatusServer(store: store)
        do {
            try server.start()
            self.server = server
        } catch {
            print("Failed to start AgentPets API: \\(error)")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        server?.stop()
    }

    func runDemo() {
        NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
    }

    func lineUpPets() {
        NotificationCenter.default.post(
            name: .agentPetsLineupRequested,
            object: LineupRequest(edge: .right, spacing: 12)
        )
    }
}
```

- [ ] **Step 3: Build and launch**

```bash
./script/build_and_run.sh --verify
```

Expected: process `AgentPets` exists.

- [ ] **Step 4: Smoke-test API with curl**

```bash
curl -s http://127.0.0.1:47771/v1/pets
curl -s -X POST http://127.0.0.1:47771/v1/pets \
  -H 'Content-Type: application/json' \
  -d '{"id":"test","name":"Test","state":"coding"}'
curl -s http://127.0.0.1:47771/v1/pets
```

Expected: final response includes pet `test`.

- [ ] **Step 5: Commit**

```bash
git add Sources/AgentPets/Services/LocalStatusServer.swift Sources/AgentPets/App/AppDelegate.swift
git commit -m "feat: add local pet status API"
```

## Task 6: Add Pet Panels And Basic SwiftUI Rendering

**Files:**
- Create: `Sources/AgentPets/Services/PetPanelManager.swift`
- Create: `Sources/AgentPets/Views/PetView.swift`
- Create: `Sources/AgentPets/Views/StatusBadgeView.swift`
- Modify: `Sources/AgentPets/App/AppDelegate.swift`

- [ ] **Step 1: Add `PetView`**

Create `Sources/AgentPets/Views/PetView.swift`:

```swift
import SwiftUI
import AgentPetsCore

struct PetView: View {
    let session: PetSession

    var body: some View {
        VStack(spacing: 2) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(glowColor.opacity(0.18))
                    .frame(width: 88, height: 88)
                    .overlay(
                        Text(face)
                            .font(.system(size: 42))
                    )
                    .shadow(color: glowColor.opacity(0.5), radius: session.state.isAttentionState ? 12 : 4)

                StatusBadgeView(state: session.state)
                    .offset(x: 6, y: -6)
            }

            Text(session.name)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .frame(width: 96)
        }
        .padding(8)
        .background(.clear)
        .help(helpText)
    }

    private var face: String {
        switch session.state {
        case .idle: return "zZ"
        case .coding: return "</>"
        case .researching: return "??"
        case .waitingForUser: return "!"
        case .done: return "OK"
        case .blocked: return "!!"
        case .error: return "X"
        case .longRunning: return ".."
        }
    }

    private var glowColor: Color {
        switch session.state {
        case .idle: return .gray
        case .coding: return .blue
        case .researching: return .cyan
        case .waitingForUser: return .yellow
        case .done: return .green
        case .blocked: return .orange
        case .error: return .red
        case .longRunning: return .purple
        }
    }

    private var helpText: String {
        [session.name, session.state.rawValue, session.lastMessage]
            .compactMap { $0 }
            .joined(separator: " - ")
    }
}
```

This placeholder uses text instead of sprites so the windowing behavior can be verified before asset work.

- [ ] **Step 2: Add badge view**

Create `Sources/AgentPets/Views/StatusBadgeView.swift`:

```swift
import SwiftUI
import AgentPetsCore

struct StatusBadgeView: View {
    let state: AgentPetState

    var body: some View {
        Text(symbol)
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(color)
            .clipShape(Circle())
    }

    private var symbol: String {
        switch state {
        case .idle: return "-"
        case .coding: return "<"
        case .researching: return "?"
        case .waitingForUser: return "!"
        case .done: return "+"
        case .blocked: return "!"
        case .error: return "x"
        case .longRunning: return "~"
        }
    }

    private var color: Color {
        switch state {
        case .idle: return .secondary
        case .coding: return .blue
        case .researching: return .cyan
        case .waitingForUser: return .yellow
        case .done: return .green
        case .blocked: return .orange
        case .error: return .red
        case .longRunning: return .purple
        }
    }
}
```

- [ ] **Step 3: Implement panel manager**

Create `Sources/AgentPets/Services/PetPanelManager.swift`:

```swift
import AppKit
import SwiftUI
import AgentPetsCore

@MainActor
final class PetPanelManager {
    private let store: SessionStore
    private var panelsById: [String: NSPanel] = [:]
    private let petSize = NSSize(width: 112, height: 128)

    init(store: SessionStore) {
        self.store = store
    }

    func syncPanels() {
        let sessions = store.sessions
        let activeIds = Set(sessions.map(\\.id))

        for id in panelsById.keys where !activeIds.contains(id) {
            panelsById[id]?.close()
            panelsById[id] = nil
        }

        for session in sessions {
            if let panel = panelsById[session.id] {
                panel.contentView = NSHostingView(rootView: PetView(session: session))
            } else {
                panelsById[session.id] = makePanel(for: session)
            }
        }
    }

    func lineUp(edge: LineupEdge = .right, spacing: Double = 12) {
        guard let screen = NSScreen.main else { return }
        let visible = screen.visibleFrame
        let positions = PetLineup.calculate(
            sessions: store.sessions,
            request: LineupRequest(edge: edge, spacing: spacing),
            visibleFrame: VisibleFrame(
                x: visible.origin.x,
                y: visible.origin.y,
                width: visible.width,
                height: visible.height
            ),
            petSize: PetSize(width: petSize.width, height: petSize.height)
        )

        for (id, position) in positions {
            _ = store.updatePosition(id: id, position: position)
            panelsById[id]?.setFrameOrigin(NSPoint(x: position.x, y: position.y))
        }
        syncPanels()
    }

    private func makePanel(for session: PetSession) -> NSPanel {
        let origin = session.position.map { NSPoint(x: $0.x, y: $0.y) } ?? defaultOrigin()
        let panel = NSPanel(
            contentRect: NSRect(origin: origin, size: petSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary
        ]
        panel.contentView = NSHostingView(rootView: PetView(session: session))
        panel.orderFrontRegardless()
        return panel
    }

    private func defaultOrigin() -> NSPoint {
        guard let screen = NSScreen.main else { return NSPoint(x: 100, y: 100) }
        let frame = screen.visibleFrame
        let index = panelsById.count
        return NSPoint(
            x: frame.maxX - petSize.width - 16,
            y: frame.maxY - petSize.height - 16 - CGFloat(index) * (petSize.height + 12)
        )
    }
}
```

- [ ] **Step 4: Wire panel sync in AppDelegate**

Update `AppDelegate` to own a `PetPanelManager`, sync after API changes, and handle notifications:

```swift
import AppKit
import AgentPetsCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = SessionStore()
    private var server: LocalStatusServer?
    private var panelManager: PetPanelManager?
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        let panelManager = PetPanelManager(store: store)
        self.panelManager = panelManager

        let server = LocalStatusServer(store: store)
        do {
            try server.start()
            self.server = server
        } catch {
            print("Failed to start AgentPets API: \\(error)")
        }

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsStoreChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.panelManager?.syncPanels() }
        })

        observers.append(NotificationCenter.default.addObserver(
            forName: .agentPetsLineupRequested,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let request = notification.object as? LineupRequest ?? LineupRequest()
            Task { @MainActor in self?.panelManager?.lineUp(edge: request.edge, spacing: request.spacing) }
        })
    }

    func applicationWillTerminate(_ notification: Notification) {
        observers.forEach(NotificationCenter.default.removeObserver)
        server?.stop()
    }

    func runDemo() {
        NotificationCenter.default.post(name: .agentPetsDemoRequested, object: nil)
    }

    func lineUpPets() {
        panelManager?.lineUp(edge: .right, spacing: 12)
    }
}
```

Update the existing notification extension in `LocalStatusServer.swift` to include the store-change notification:

```swift
extension Notification.Name {
    static let agentPetsDemoRequested = Notification.Name("agentPetsDemoRequested")
    static let agentPetsLineupRequested = Notification.Name("agentPetsLineupRequested")
    static let agentPetsStoreChanged = Notification.Name("agentPetsStoreChanged")
}
```

After every store mutation in `LocalStatusServer.handle`, post:

```swift
NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
```

- [ ] **Step 5: Build and smoke test panels**

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id one --name Frontend --state coding
.build/debug/agent-pets spawn --id two --name Review --state waiting_for_user
.build/debug/agent-pets lineup
```

Expected: two small transparent pet panels appear and line up on the right edge.

- [ ] **Step 6: Commit**

```bash
git add Sources/AgentPets
git commit -m "feat: add floating pet panels"
```

## Task 7: Add Fake Demo Simulator

**Files:**
- Create: `Sources/AgentPets/Services/FakeSessionSimulator.swift`
- Modify: `Sources/AgentPets/App/AppDelegate.swift`

- [ ] **Step 1: Implement simulator**

Create `Sources/AgentPets/Services/FakeSessionSimulator.swift`:

```swift
import Foundation
import AgentPetsCore

@MainActor
final class FakeSessionSimulator {
    private let store: SessionStore
    private var timer: Timer?
    private let cycle: [AgentPetState] = [
        .coding,
        .researching,
        .longRunning,
        .waitingForUser,
        .done,
        .blocked,
        .error,
        .idle
    ]

    init(store: SessionStore) {
        self.store = store
    }

    func startDemo() {
        _ = store.spawn(id: "frontend", name: "Frontend", projectPath: nil, initialState: .coding)
        _ = store.spawn(id: "research", name: "Research", projectPath: nil, initialState: .researching)
        _ = store.spawn(id: "review", name: "Review", projectPath: nil, initialState: .waitingForUser)
        _ = store.spawn(id: "deploy", name: "Deploy", projectPath: nil, initialState: .done)
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.advance() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func advance() {
        for session in store.sessions {
            guard let currentIndex = cycle.firstIndex(of: session.state) else { continue }
            let next = cycle[(currentIndex + 1) % cycle.count]
            _ = store.updateState(id: session.id, state: next, message: "Demo state: \\(next.rawValue)")
        }
        NotificationCenter.default.post(name: .agentPetsStoreChanged, object: nil)
    }
}
```

- [ ] **Step 2: Wire demo notification**

In `AppDelegate`, add:

```swift
private var simulator: FakeSessionSimulator?
```

After creating the panel manager:

```swift
self.simulator = FakeSessionSimulator(store: store)
```

Add a demo observer:

```swift
observers.append(NotificationCenter.default.addObserver(
    forName: .agentPetsDemoRequested,
    object: nil,
    queue: .main
) { [weak self] _ in
    Task { @MainActor in
        self?.simulator?.startDemo()
        self?.panelManager?.lineUp(edge: .right, spacing: 12)
    }
})
```

Call `simulator?.stop()` in `applicationWillTerminate`.

- [ ] **Step 3: Smoke test demo**

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets demo
```

Expected: four pets appear, line up, and change state about every 4 seconds.

- [ ] **Step 4: Commit**

```bash
git add Sources/AgentPets/Services/FakeSessionSimulator.swift Sources/AgentPets/App/AppDelegate.swift
git commit -m "feat: add fake session simulator"
```

## Task 8: Add Asset Fetching, Sprite Manifest, And Pixel Renderer

**Files:**
- Create: `scripts/fetch_assets.sh`
- Create: `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json`
- Create: `Sources/AgentPets/Resources/Pets/LICENSES.md`
- Create: `Sources/AgentPets/Views/SpriteAnimationView.swift`
- Modify: `Sources/AgentPets/Views/PetView.swift`

- [ ] **Step 1: Add asset fetch script**

Create `scripts/fetch_assets.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PET_DIR="$ROOT_DIR/Sources/AgentPets/Resources/Pets"
SOUND_DIR="$ROOT_DIR/Sources/AgentPets/Resources/Sounds"
DOWNLOAD_DIR="$PET_DIR/downloads"
SOUND_DOWNLOAD_DIR="$SOUND_DIR/downloads"

mkdir -p "$DOWNLOAD_DIR" "$SOUND_DOWNLOAD_DIR" "$PET_DIR/agent-cat"

LAST_TICK_DOWNLOAD_JSON="$(curl -sS -X POST -d 'upload_id=1335936' https://last-tick.itch.io/animated-pixel-cats-64x64/download_url || true)"
LAST_TICK_URL="$(printf '%s' "$LAST_TICK_DOWNLOAD_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("url",""))' 2>/dev/null || true)"

if [[ -n "$LAST_TICK_URL" ]]; then
  echo "Downloading Last Tick cat pack"
  curl -L "$LAST_TICK_URL" -o "$DOWNLOAD_DIR/last-tick-pack.zip"
  unzip -o "$DOWNLOAD_DIR/last-tick-pack.zip" -d "$DOWNLOAD_DIR/last-tick-pack"
else
  echo "Last Tick download unavailable; downloading CC0 OpenGameArt fallback"
  curl -L https://opengameart.org/sites/default/files/CatnDog.zip -o "$DOWNLOAD_DIR/CatnDog.zip"
  unzip -o "$DOWNLOAD_DIR/CatnDog.zip" -d "$DOWNLOAD_DIR/CatnDog"
fi

echo "Downloading Kenney interface sounds"
curl -L https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip -o "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip"
unzip -o "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip" -d "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds"

echo "Asset downloads complete. Copy the best PNG frames into $PET_DIR/agent-cat and update manifest.json."
```

Run:

```bash
chmod +x scripts/fetch_assets.sh
./scripts/fetch_assets.sh
```

Expected: downloads land under ignored `downloads/` folders.

- [ ] **Step 2: Add starter pet manifest**

Create `Sources/AgentPets/Resources/Pets/agent-cat/manifest.json`:

```json
{
  "id": "agent-cat",
  "displayName": "Agent Cat",
  "frameWidth": 64,
  "frameHeight": 64,
  "scale": 3,
  "animations": {
    "idle": { "file": "idle.png", "frames": 1, "fps": 1 },
    "coding": { "file": "idle.png", "frames": 1, "fps": 1 },
    "researching": { "file": "idle.png", "frames": 1, "fps": 1 },
    "waiting_for_user": { "file": "idle.png", "frames": 1, "fps": 1 },
    "done": { "file": "idle.png", "frames": 1, "fps": 1 },
    "blocked": { "file": "idle.png", "frames": 1, "fps": 1 },
    "error": { "file": "idle.png", "frames": 1, "fps": 1 },
    "long_running": { "file": "idle.png", "frames": 1, "fps": 1 }
  }
}
```

After inspecting downloaded assets, replace `idle.png` mappings with real files. If no suitable files are ready, generate a tiny placeholder PNG using Preview or an asset conversion tool and keep the UI text fallback working.

- [ ] **Step 3: Add asset provenance**

Create `Sources/AgentPets/Resources/Pets/LICENSES.md`:

```markdown
# Pet Asset Licenses

Preferred MVP asset:

- Name: 64x64 FREE Pixel Cats animated NPC
- Creator: Last Tick
- Source: https://last-tick.itch.io/animated-pixel-cats-64x64
- Notes: Free itch.io asset pack. Verify license text from downloaded pack before redistribution.

Fallback MVP asset:

- Name: Cat & Dog - Free Sprites
- Creator: pzUH
- Source: https://opengameart.org/content/cat-dog-free-sprites
- Direct download: https://opengameart.org/sites/default/files/CatnDog.zip
- License: CC0
```

- [ ] **Step 4: Add sprite animation view**

Create `Sources/AgentPets/Views/SpriteAnimationView.swift`:

```swift
import SwiftUI
import AgentPetsCore

struct SpriteAnimationView: View {
    let state: AgentPetState

    var body: some View {
        Image("agent-cat/idle")
            .interpolation(.none)
            .resizable()
            .scaledToFit()
            .frame(width: 80, height: 80)
            .overlay(alignment: .bottomTrailing) {
                Text(shortLabel)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(3)
                    .background(.black.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
    }

    private var shortLabel: String {
        switch state {
        case .idle: return "ID"
        case .coding: return "CD"
        case .researching: return "RS"
        case .waitingForUser: return "!!"
        case .done: return "OK"
        case .blocked: return "BL"
        case .error: return "ER"
        case .longRunning: return "LR"
        }
    }
}
```

- [ ] **Step 5: Update `PetView` to prefer sprite renderer**

Replace the inner face `Text(face)` with:

```swift
SpriteAnimationView(state: session.state)
```

Keep the text fallback properties until real sprite slicing is complete; remove them only after the image view works.

- [ ] **Step 6: Build**

```bash
swift build
```

Expected: build succeeds. If image loading fails because no `idle.png` exists, add a placeholder resource and rebuild.

- [ ] **Step 7: Commit**

```bash
git add scripts/fetch_assets.sh Sources/AgentPets/Resources Sources/AgentPets/Views
git commit -m "feat: add pet asset manifest and sprite renderer"
```

## Task 9: Add Optional Transition Audio

**Files:**
- Create: `Sources/AgentPets/Services/AudioManager.swift`
- Create: `Sources/AgentPets/Resources/Sounds/sounds.json`
- Create: `Sources/AgentPets/Resources/Sounds/LICENSES.md`
- Modify: `Sources/AgentPets/App/AppDelegate.swift`
- Modify: `Sources/AgentPets/Services/LocalStatusServer.swift`

- [ ] **Step 1: Add sound manifest**

Create `Sources/AgentPets/Resources/Sounds/sounds.json`:

```json
{
  "volume": 0.25,
  "events": {
    "spawned": "spawn.wav",
    "attention": "attention.wav",
    "done": "done.wav",
    "blocked": "blocked.wav",
    "error": "error.wav"
  }
}
```

Create `Sources/AgentPets/Resources/Sounds/LICENSES.md`:

```markdown
# Sound Asset Licenses

- Name: Kenney Interface Sounds
- Creator: Kenney
- Source: https://kenney.nl/assets/interface-sounds
- OpenGameArt mirror: https://opengameart.org/content/interface-sounds
- Direct download: https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip
- License: CC0

MVP policy:

- Sounds are optional.
- Default volume is quiet.
- Sounds play only on meaningful state transitions.
- No loops.
```

- [ ] **Step 2: Implement `AudioManager`**

Create `Sources/AgentPets/Services/AudioManager.swift`:

```swift
import Foundation
import AppKit
import AgentPetsCore

@MainActor
final class AudioManager {
    var isMuted = false
    var minimumInterval: TimeInterval = 30
    private var lastPlayedAtByEvent: [PetSoundEvent: Date] = [:]
    private let dateProvider: () -> Date

    init(dateProvider: @escaping () -> Date = Date.init) {
        self.dateProvider = dateProvider
    }

    func playSpawned() {
        play(.spawned)
    }

    func playTransition(from oldState: AgentPetState?, to newState: AgentPetState) {
        guard oldState != newState, let event = newState.soundEvent else {
            return
        }
        play(event)
    }

    private func play(_ event: PetSoundEvent) {
        guard !isMuted else { return }

        let now = dateProvider()
        if let last = lastPlayedAtByEvent[event], now.timeIntervalSince(last) < minimumInterval {
            return
        }
        lastPlayedAtByEvent[event] = now

        if let sound = NSSound(named: NSSound.Name(soundName(for: event))) {
            sound.volume = 0.25
            sound.play()
        } else {
            NSSound.beep()
        }
    }

    private func soundName(for event: PetSoundEvent) -> String {
        switch event {
        case .spawned: return "Pop"
        case .attention: return "Ping"
        case .done: return "Glass"
        case .blocked: return "Tink"
        case .error: return "Basso"
        }
    }
}
```

- [ ] **Step 3: Wire audio transitions**

In `AppDelegate`, add:

```swift
let audioManager = AudioManager()
```

Pass the audio manager into `LocalStatusServer` by changing server init:

```swift
let server = LocalStatusServer(store: store, audioManager: audioManager)
```

Update `LocalStatusServer` initializer to accept:

```swift
private let audioManager: AudioManager?

init(store: SessionStore, audioManager: AudioManager? = nil, port: UInt16 = 47771) {
    self.store = store
    self.audioManager = audioManager
    self.port = NWEndpoint.Port(rawValue: port)!
}
```

In `POST /v1/pets`, after spawn:

```swift
audioManager?.playSpawned()
```

In state update, capture old state before update:

```swift
let oldState = store.session(id: id)?.state
guard let pet = store.updateState(id: id, state: body.state, message: body.message) else {
    return HTTPResponse(status: 404, body: APIErrorResponse(error: "pet not found: \\(id)")).data
}
audioManager?.playTransition(from: oldState, to: body.state)
```

- [ ] **Step 4: Add menu mute toggle**

Modify `AgentPetsApp.swift` MenuBarExtra:

```swift
Button(appDelegate.audioManager.isMuted ? "Unmute" : "Mute") {
    appDelegate.audioManager.isMuted.toggle()
}
```

- [ ] **Step 5: Build and smoke test**

```bash
swift build
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id audio --name Audio --state idle
.build/debug/agent-pets set audio done
```

Expected: app remains running; sound may play quietly or fall back to system sounds.

- [ ] **Step 6: Commit**

```bash
git add Sources/AgentPets/Services/AudioManager.swift Sources/AgentPets/Resources/Sounds Sources/AgentPets/App Sources/AgentPets/Services/LocalStatusServer.swift
git commit -m "feat: add optional transition sounds"
```

## Task 10: Final Verification And Overlay Behavior Report

**Files:**
- Create: `docs/superpowers/agent-pets-mvp-verification.md`

- [ ] **Step 1: Run full test suite**

```bash
swift test
```

Expected: all tests pass.

- [ ] **Step 2: Build and launch app**

```bash
./script/build_and_run.sh --verify
```

Expected: `pgrep -x AgentPets` succeeds.

- [ ] **Step 3: Run CLI smoke test**

```bash
.build/debug/agent-pets spawn --id frontend --name Frontend --state coding
.build/debug/agent-pets spawn --id research --name Research --state researching
.build/debug/agent-pets spawn --id review --name Review --state waiting_for_user
.build/debug/agent-pets spawn --id deploy --name Deploy --state done
.build/debug/agent-pets list
.build/debug/agent-pets lineup
.build/debug/agent-pets set frontend long_running --message "Still compiling"
.build/debug/agent-pets set review blocked --message "Needs approval"
```

Expected:

- four pets are visible;
- pets line up on the right edge;
- state changes update badges/glows;
- CLI list shows four rows.

- [ ] **Step 4: Manual overlay checklist**

Verify and record:

```text
[ ] Pets appear without a normal window.
[ ] Pets stay above ordinary app windows.
[ ] Pets remain visible after switching Spaces.
[ ] Pets remain visible when a fullscreen app is active, if macOS permits it.
[ ] Each pet can be dragged independently.
[ ] The lineup command repositions all active pets.
[ ] Removing a pet closes its panel.
[ ] Quitting from the menu bar exits the app.
```

- [ ] **Step 5: Write verification report**

Create `docs/superpowers/agent-pets-mvp-verification.md`:

```markdown
# Agent Pets MVP Verification

Date: 2026-06-05

## Commands Run

- `swift test`
- `./script/build_and_run.sh --verify`
- `.build/debug/agent-pets demo`
- `.build/debug/agent-pets lineup`

## Results

- Tests:
- Build:
- App launch:
- CLI smoke test:

## Overlay Behavior

- Always on top over normal windows:
- Visible across Spaces:
- Visible over fullscreen apps:
- Dragging:
- Lineup:

## Notes

- Working NSPanel level:
- Working collection behaviors:
- Asset pack used:
- Sound pack used:

## Follow-Up Items

- Add Claude Code wrapper.
- Improve sprite slicing.
- Persist positions.
- Add richer hover details.
```

Fill each result with PASS/FAIL and a one-sentence note.

- [ ] **Step 6: Commit final verification**

```bash
git add docs/superpowers/agent-pets-mvp-verification.md
git commit -m "docs: record Agent Pets MVP verification"
```

## Self-Review Checklist

- Spec coverage: overlay-first native macOS app, one panel per pet, local API/CLI, fake simulator, lineup, assets, and optional audio are covered.
- Placeholder scan: passes; the plan gives exact files, commands, and code snippets.
- Type consistency: `AgentPetState`, `PetSession`, `SessionStore`, `LineupRequest`, `SpawnPetRequest`, and `UpdatePetStateRequest` are used consistently across tasks.
- Execution handoff: included at the top with Superpowers and Ruflo guidance.
