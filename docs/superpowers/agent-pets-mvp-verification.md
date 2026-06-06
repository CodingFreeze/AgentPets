# Agent Pets MVP Verification

Date: 2026-06-05

## Commands Run

- `swift test`
- `swift build`
- `./script/build_and_run.sh --verify`
- `.build/debug/agent-pets demo`
- `.build/debug/agent-pets list`
- `.build/debug/agent-pets lineup`
- `.build/debug/agent-pets run --id final-run-ok --name Runner --project "$PWD" -- echo wrapper-ok`
- `.build/debug/agent-pets run --id final-run-bad --name Failing -- /bin/sh -c 'echo wrapper-err >&2; exit 7'`
- `.build/debug/agent-pets list`

## Results

- Tests: PASS. `swift test` executed 26 XCTest cases with 0 failures.
- Build: PASS. `swift build` completed successfully.
- App launch: PASS. `./script/build_and_run.sh --verify` rebuilt and launched `AgentPets.app`; launching the app bundle through `open -n` keeps the API available for CLI commands.
- CLI smoke test: PASS. `demo`, `list`, and `lineup` returned expected output. `list` showed `frontend`, `research`, `review`, and `deploy`.
- Wrapper smoke test: PASS. `agent-pets run` streamed child output unchanged, recorded `final-run-ok` as `done`, recorded `final-run-bad` as `error`, and propagated the child exit status `7`.

## Overlay Behavior

- Always on top over normal windows: PASS from prior visual verification. Pet panels use status-bar-level panels and remained visible over Terminal.
- Visible across Spaces: CONFIGURED, not manually verified. Panels use `.canJoinAllSpaces`.
- Visible over fullscreen apps: CONFIGURED, not manually verified. Panels use `.fullScreenAuxiliary`.
- Dragging: IMPLEMENTED, not manually re-verified in this pass. Panels use a drag-friendly `NSHostingView`; `windowDidMove` persists updated frame origins.
- Lineup: PASS. CLI `lineup` returned `lined up pets` and persists computed positions.
- Removing a pet closes its panel: PASS during Task 6 smoke; window count dropped from two to one.
- Quitting from menu bar: IMPLEMENTED, not manually verified.

## Notes

- Working NSPanel level: `.statusBar`; `.floating` was not visible over the active Terminal arrangement.
- Working collection behaviors: `.canJoinAllSpaces`, `.fullScreenAuxiliary`, `.stationary`.
- API binding: loopback-only via `NWParameters.requiredLocalEndpoint`, verified with `lsof`.
- Position persistence: `SessionStore` writes positions through `JSONPetPositionStore` under `~/Library/Application Support/AgentPets/positions.json`; future spawns reload matching pet ids.
- Hover details: Tooltip text now includes pet name, human-readable state, repo/project label, last message, and relative updated time.
- State visuals: `PetStateVisualStyle` centralizes short labels, badge symbols, glow roles, and attention emphasis so states are visually distinct while keeping the existing sprite fallback.
- Wrapper behavior: `agent-pets run` registers the pet as `coding` before launch, updates to `done` on exit `0`, and updates to `error` on nonzero exit.
- Pet asset pack used: OpenGameArt Cat & Dog fallback, CC0. Last Tick itch free-download flow did not yield a valid zip.
- Sound pack used: Kenney Interface Sounds, CC0. Selected sounds were converted from downloaded OGG to AIFF for reliable `NSSound` playback.
- Run script note: default `./script/build_and_run.sh` runs the bundled binary in the foreground for visible UI use; `--verify` launches the app bundle in the background and waits for the API listener.

## Follow-Up Items

- Manually re-check Space/fullscreen behavior on the target display setup before packaging.
- Improve sprite slicing and per-state animation frames when richer art is available.
- Consider adding a dedicated non-interactive wrapper integration test around a local fake API.
