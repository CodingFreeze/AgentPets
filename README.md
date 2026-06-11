# Agent Pets

A native macOS companion that gives every coding-agent session its own animated pixel-art pet. Each pet lives on top of your desktop and reflects what its session is doing — idle, coding, researching, waiting on you, done, blocked, or errored — through sprite animation, glow, and optional sound. Ambient, glanceable status for multiple Claude Code or Codex sessions without switching windows.

## What it does

- One draggable pet per active session, always on top, across multiple monitors.
- Eight live states driven by the agent's own lifecycle hooks — the pet animates as the session works.
- A menu-bar dashboard to name pets, pick appearances, set scale, and toggle sound per pet or globally.
- A 12-creature pixel roster (fox, wolf, bear, deer, rabbit, boar, parrot, slime, mushroom, eye, ice spirit, robot), all CC0 art.
- A local HTTP API and `agent-pets` CLI for scripting, plus an MCP server so agents can set their own status.
- **[AgentPets Village](Game/README.md)** — a standalone, Animal Crossing-inspired browser game starring the same creature roster. Launches on its own, no pets (or macOS) required: `./Game/play.sh`.

Everything runs locally. No network calls leave your machine; the only socket is a loopback API on `127.0.0.1:47771`.

## Requirements

- macOS 14 (Sonoma) or newer
- Swift 5.9+ toolchain (Xcode or Command Line Tools)
- Python 3 + Pillow, only if you want to re-slice sprite sheets

## Build

```bash
swift build            # builds all targets
swift test             # runs the AgentPetsCore unit suite
```

Targets:

| Target | Product | Role |
|--------|---------|------|
| `AgentPetsCore` | library | pure state/logic, unit-tested |
| `AgentPets` | app | the on-screen overlay + menu-bar dashboard |
| `AgentPetsCLI` | `agent-pets` | spawn/set/scale/list pets, install hooks |
| `AgentPetsMCP` | `agent-pets-mcp` | stdio MCP server (`set_status`, `set_pet`) |

## Run

```bash
# start the overlay app
swift run AgentPets

# install the Claude Code hooks (idempotent — safe to re-run)
agent-pets install-hooks

# manual smoke
agent-pets spawn --session demo --pet fox
agent-pets set --session demo --state coding
```

`install-hooks` copies the CLI to a stable location and points your Claude Code hooks at that copy, so moving or rebuilding this project does not break the integration. Re-run `agent-pets install-hooks` after a `swift build` if you want the installed copy refreshed.

## How state is detected

Claude Code pre-tool / post-tool / stop hooks call `agent-pets hook`, which maps tool activity to a pet state via `AgentStateMapper`. Codex sessions use a coarser hook plus the MCP server, where the agent can set its own status directly. A `done-linger` monitor keeps a pet in its "done" state for a configurable window, and long-running work is detected and surfaced as its own state.

## Configuration

- Global config: `~/Library/Application Support/AgentPets/config.json`
- Per-project overrides: `.agentpets.json` in a project root
- Pet positions persist across launches and snap to monitors.

## AgentPets Village (standalone game)

The repo also ships [AgentPets Village](Game/README.md), a cozy Animal Crossing-inspired
life sim that reuses the pet roster as its villager cast. It is completely independent of
the overlay app — plain HTML5/JS, no build step, works on any OS:

```bash
./Game/play.sh                          # serve on localhost + open browser
node --test "Game/tests/*.test.mjs"     # the game's own test suite (Node 18+)
```

Fish, catch bugs, dig fossils, befriend the villagers, pay off your loan to a robot bank,
and decorate your house — on a real-time clock with real seasons.

## Sprites

Pixel art is data-driven. `scripts/slice_sprites.py` slices CC0 sprite packs into square-padded PNG strips with a per-creature `manifest.json`; per-creature recipes live in `scripts/sprite_recipes/`. Run `scripts/verify_runtime_assets.sh` after changing any art to confirm strip dimensions stay consistent.

## License

MIT — see [LICENSE](LICENSE).
