# Agent Pets MVP Verification

Date: 2026-06-05

## Commands Run

- `swift test`
- `./script/build_and_run.sh --verify`
- `lsof -nP -iTCP:47771 -sTCP:LISTEN`
- `.build/debug/agent-pets spawn --id frontend --name Frontend --state coding`
- `.build/debug/agent-pets spawn --id research --name Research --state researching`
- `.build/debug/agent-pets spawn --id review --name Review --state waiting_for_user`
- `.build/debug/agent-pets spawn --id deploy --name Deploy --state done`
- `.build/debug/agent-pets list`
- `.build/debug/agent-pets lineup`
- `.build/debug/agent-pets set frontend long_running --message "Still compiling"`
- `.build/debug/agent-pets set review blocked --message "Needs approval"`

## Results

- Tests: PASS. `swift test` executed 10 XCTest cases with 0 failures.
- Build: PASS. `./script/build_and_run.sh --verify` rebuilt `AgentPets.app`.
- App launch: PASS. `AgentPets` stayed running and listened on `127.0.0.1:47771`.
- CLI smoke test: PASS. Spawn, list, lineup, and state updates returned expected rows.

## Overlay Behavior

- Always on top over normal windows: PASS. Visual screenshot captured visible status-bar-level pet panels over Terminal at `/tmp/agentpets-sprite-display2-fresh.png`.
- Visible across Spaces: CONFIGURED, not manually verified. Panels use `.canJoinAllSpaces`.
- Visible over fullscreen apps: CONFIGURED, not manually verified. Panels use `.fullScreenAuxiliary`.
- Dragging: IMPLEMENTED, not manually verified. Panels use a drag-friendly `NSHostingView` and store updated frame origins on move.
- Lineup: PASS. CLI `lineup` placed four active pets into a right-edge vertical strip.
- Removing a pet closes its panel: PASS during Task 6 smoke; window count dropped from two to one.
- Quitting from menu bar: IMPLEMENTED, not manually verified.

## Notes

- Working NSPanel level: `.statusBar`; `.floating` was not visible over the active Terminal arrangement.
- Working collection behaviors: `.canJoinAllSpaces`, `.fullScreenAuxiliary`, `.stationary`.
- API binding: loopback-only via `NWParameters.requiredLocalEndpoint`, verified with `lsof`.
- Pet asset pack used: OpenGameArt Cat & Dog fallback, CC0. Last Tick itch free-download flow did not yield a valid zip.
- Sound pack used: Kenney Interface Sounds, CC0. Selected sounds were converted from downloaded OGG to AIFF for reliable `NSSound` playback.
- Run script note: default `./script/build_and_run.sh` runs the bundled app in the foreground for visible UI use; `--verify` launches in the background and waits for the API listener.

## Follow-Up Items

- Add Claude Code wrapper.
- Improve sprite slicing and per-state animation frames.
- Persist positions.
- Add richer hover details.
