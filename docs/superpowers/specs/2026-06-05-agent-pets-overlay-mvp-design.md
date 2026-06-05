# Agent Pets Overlay MVP Design

Date: 2026-06-05

## Summary

Agent Pets is a native macOS companion app for Claude Code-style agent sessions. The MVP proves the hardest product risk first: multiple small animated pets can stay visible above normal work, survive Space changes, be dragged into a lineup, and reflect independent session states through animation and small visual/audio cues.

This design intentionally does not start with deep Claude Code parsing. The first build uses a local API, a CLI, and a fake session simulator. Claude Code wrapping comes after the overlay, state model, and asset pipeline feel solid.

## Goals

- Spawn multiple independent pet overlays.
- Keep each pet always on top and visible across macOS Spaces where AppKit supports it.
- Let each pet be dragged independently.
- Add a `lineup` command that arranges active pets into a tidy dashboard strip.
- Track one state per session:
  - `idle`
  - `coding`
  - `researching`
  - `waiting_for_user`
  - `done`
  - `blocked`
  - `error`
  - `long_running`
- Update pets through a local HTTP API and a local CLI.
- Include a fake session simulator for demo and testing.
- Use existing free pixel assets where possible.
- Add quiet optional sounds for a small number of important state transitions.

## Non-Goals For MVP

- No production Claude Code parser.
- No MCP server implementation.
- No automatic terminal focus/follow behavior.
- No pet marketplace.
- No per-project persistence beyond basic in-memory state and optional position storage scaffolding.
- No complex animation authoring tool.
- No sound loops.
- No background daemon installer.

## Recommended Stack

- SwiftPM macOS project.
- SwiftUI for pet rendering and menu/status UI.
- AppKit `NSPanel` bridge for always-on-top, transparent, draggable pet windows.
- `Network.framework` for a small local HTTP server.
- Foundation `URLSession` for CLI-to-app requests.
- `AVFoundation` or `NSSound` for short local sound effects.
- No third-party runtime dependencies for the MVP.

## Project Shape

The first implementation should create one SwiftPM workspace with two executables:

- `AgentPets`: native GUI app staged into `dist/AgentPets.app` by `script/build_and_run.sh`.
- `agent-pets`: local CLI that talks to the running app over `http://127.0.0.1:47771`.

Shared model code lives in `Sources/AgentPetsCore`. UI/windowing lives in `Sources/AgentPets`. CLI parsing lives in `Sources/AgentPetsCLI`.

## Architecture

```mermaid
flowchart LR
  CLI["agent-pets CLI"] --> HTTP["Local HTTP API :47771"]
  Sim["Fake Session Simulator"] --> Store["SessionStore"]
  HTTP --> Store
  Store --> Panels["PetPanelManager"]
  Panels --> PetA["NSPanel + SwiftUI PetView"]
  Panels --> PetB["NSPanel + SwiftUI PetView"]
  Store --> Audio["AudioManager"]
  Assets["Sprite + Sound Manifests"] --> PetA
  Assets --> PetB
  Assets --> Audio
```

## Components

### `SessionStore`

`SessionStore` owns all active pets and is the app's source of truth. It exposes create, update, remove, list, and lineup operations. It emits main-thread changes that the UI/window manager observes.

Each session has:

- stable `id`
- display `name`
- optional `projectPath`
- current `state`
- `createdAt`
- `updatedAt`
- optional `lastMessage`
- optional screen `position`
- visual identity color index

### `PetPanelManager`

`PetPanelManager` observes the store and creates one AppKit panel per pet. It is responsible for:

- transparent background
- borderless chrome
- floating level
- `canJoinAllSpaces`
- `fullScreenAuxiliary`
- independent drag handling
- panel cleanup when a pet is removed
- applying lineup positions

SwiftUI stays responsible for rendering the pet; AppKit owns the window behavior.

### `PetView`

`PetView` renders one pet. It consumes immutable session data and the loaded animation manifest. It should stay small:

- pixel sprite
- status glow
- badge
- label
- hover popover with minimal session details

The MVP should avoid text-heavy overlays. The pet's posture, badge, and glow should carry most of the state signal.

### `LocalStatusServer`

The app listens on `127.0.0.1:47771` and accepts JSON commands:

- `GET /v1/pets`
- `POST /v1/pets`
- `POST /v1/pets/{id}/state`
- `DELETE /v1/pets/{id}`
- `POST /v1/layout/lineup`
- `POST /v1/demo`

The server is intentionally local-only. It should reject non-loopback listeners and should not expose secrets.

### `agent-pets` CLI

The CLI is a thin client:

- `agent-pets spawn --name "repo-a" --state coding`
- `agent-pets set <id> waiting_for_user --message "needs approval"`
- `agent-pets remove <id>`
- `agent-pets lineup --edge right`
- `agent-pets demo`
- `agent-pets list`

If the app is not running, the CLI should print a clear error telling the user to launch `AgentPets.app`.

### Fake Session Simulator

The demo command creates four pets:

- "Frontend" in `coding`
- "Research" in `researching`
- "Review" in `waiting_for_user`
- "Deploy" in `done`

It can also cycle states on a timer inside the app after `POST /v1/demo`.

## Native Window Behavior

Each pet uses a small transparent `NSPanel`.

Expected panel settings:

- `styleMask`: borderless, nonactivating panel if practical.
- `isOpaque = false`
- `backgroundColor = .clear`
- `level = .floating` initially; evaluate `.statusBar` only if `.floating` fails the visibility test.
- `collectionBehavior` includes:
  - `.canJoinAllSpaces`
  - `.fullScreenAuxiliary`
  - `.stationary` if it improves Space behavior without breaking drag.
- `hidesOnDeactivate = false`
- content view is an `NSHostingView(rootView: PetView(...))`.

The app should expose a menu bar item with Quit, Demo, Line Up, and Mute.

## State Reactions

| State | Sprite Base | Overlay | Sound |
| --- | --- | --- | --- |
| `idle` | idle/sleep/sit | dim ring, slow breathing | none |
| `coding` | sit/paw/idle | blue screen glow, focused tempo | none |
| `researching` | walk/look/idle | magnifier badge, scan pulse | none |
| `waiting_for_user` | paw/jump/alert | bright pulse, attention badge | quiet attention ding |
| `done` | jump/happy | green check, short glow | success chime |
| `blocked` | scared/sad/idle | amber warning badge, hesitant shake | low warning tick |
| `error` | hurt/scared | red badge, sharper shake | short error blip |
| `long_running` | walk/idle | steady work glow, occasional variation | none |

Audio is transition-only. The same state update should not replay sound if the pet was already in that state.

## Asset Strategy

Preferred pet asset:

- Last Tick "64x64 FREE Pixel Cats animated NPC" from itch.io.
- Downloaded via itch's free download flow.
- Keep license/provenance notes in `Resources/Pets/LICENSES.md`.

Fallback pet asset:

- OpenGameArt "Cat & Dog - Free Sprites", CC0.
- Direct URL: `https://opengameart.org/sites/default/files/CatnDog.zip`.

Preferred audio asset:

- Kenney Interface Sounds, CC0.
- Direct URL through OpenGameArt mirror: `https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip`.

The renderer should be manifest-driven so assets can be swapped later without changing state logic.

Example manifest:

```json
{
  "id": "agent-cat",
  "displayName": "Agent Cat",
  "frameWidth": 64,
  "frameHeight": 64,
  "scale": 3,
  "animations": {
    "idle": { "file": "cat_idle.png", "frames": 8, "fps": 6 },
    "coding": { "file": "cat_paw.png", "frames": 8, "fps": 8 },
    "researching": { "file": "cat_walk.png", "frames": 8, "fps": 7 },
    "waiting_for_user": { "file": "cat_paw.png", "frames": 8, "fps": 10 },
    "done": { "file": "cat_jump.png", "frames": 6, "fps": 10 },
    "blocked": { "file": "cat_scared.png", "frames": 6, "fps": 7 },
    "error": { "file": "cat_scared.png", "frames": 6, "fps": 12 },
    "long_running": { "file": "cat_walk.png", "frames": 8, "fps": 6 }
  }
}
```

## Sound Policy

Sounds are optional and restrained.

- Default volume: quiet, around 0.25.
- Master mute toggle exposed from menu.
- Play only on meaningful transitions.
- Use a cooldown for repeated attention/error events.
- No looping sounds.
- No sound for normal ongoing work states.

## Testing Strategy

Unit tests:

- state enum parsing
- session model Codable round trip
- store create/update/remove/list behavior
- no duplicate audio event when state is unchanged
- lineup position calculation
- API request decoding

Manual verification:

- Run app bundle through `script/build_and_run.sh --verify`.
- Use CLI to spawn 4 pets.
- Drag pets.
- Switch Spaces/desktops and verify visibility.
- Run lineup and confirm positions update.
- Update each state and confirm animation/badge/sound mapping.

## Risks

- macOS Space/fullscreen behavior can vary by window level and collection behavior. The MVP should verify this manually and document the exact settings that work.
- Itch.io free downloads may require a generated URL flow. The plan includes CC0 fallback assets so implementation is not blocked.
- Sprite packs may not have exact animation names. The manifest should map our semantic states to whatever animations are present.
- Parallel agents editing the same Swift package can conflict. Use parallel agents for research/review or separate worktrees; implement shared code tasks sequentially unless isolated.

## Approval

Approved direction:

- Approach A: native overlay-first prototype.
- One panel per pet.
- Local API/CLI plus fake simulator.
- MVP optional audio with Kenney CC0 sounds.
- Last Tick cat pack preferred, OpenGameArt CC0 fallback.

