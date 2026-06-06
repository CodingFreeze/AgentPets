# Agent Pets Working Handoff

Updated: 2026-06-06 06:23 UTC

## Workspace

- Repo: `/Users/abdullahrana/Documents/Pets`
- Branch shown by git: `main`
- Current feature label: `feature/full-experience` also points at Cursor's commit
- Cursor commit under review/fix: `5a93e13 feat: complete pet-first experience`
- Prior verified MVP baseline: `d4c77bd docs: record Agent Pets MVP verification`

## Goal

Keep the native SwiftPM/AppKit/SwiftUI Agent Pets app runnable and scoped to the MVP/full-experience milestone while fixing the approved review findings from Cursor's changes.

## Next Approved Planning Scope

- Next approved scope: implement `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md` first. Do not start the comprehensive complete-experience plan until this polish milestone is verified.
- Near-term implementation plan: `docs/superpowers/plans/2026-06-06-agent-pets-animation-sound-polish.md`
- Broader roadmap plan: `docs/superpowers/plans/2026-06-06-agent-pets-complete-experience.md`
- Execute the near-term animation/audio polish plan first.
- Do not start the complete pet experience plan until the polish milestone is verified.
- Approved sound scope: keep `attention` and `done`, then add one quiet `error` transition sound.
- Current Ruflo ledger swarm: `swarm-1780727005179-eg1rqq`

## Current Fix Set

The approved fixes currently touch:

- `Package.swift`
- `.gitignore`
- `script/build_and_run.sh`
- `scripts/fetch_assets.sh`
- `Sources/AgentPets/Views/AnimatedSpriteView.swift`
- `Sources/AgentPets/Services/AudioManager.swift`
- `Sources/AgentPets/Services/PetPanelManager.swift`
- `Sources/AgentPetsCLI/main.swift`
- `Sources/AgentPetsCore/Stores/SessionStore.swift`
- `Sources/AgentPets/Resources/Sounds/sounds.json`
- Superpowers verification/tracker docs

## Important Decisions

- Keep the app native SwiftPM/AppKit/SwiftUI. No web/Electron work.
- Keep one transparent `NSPanel` per pet.
- Do not add Claude Code parsing yet.
- Treat Ruflo as a ledger only; Codex remains the executor.
- Keep sounds quiet and transition-only. Runtime sound manifest now intentionally includes only `attention` and `done`.
- Use explicit resource packaging instead of copying all of `Resources/Pets` and `Resources/Sounds`, so ignored download caches do not ship.
- Use LaunchServices `open -n` for `--verify`, because raw detached binary launch can exit when the shell ends in this environment.
- Persist pet positions after the drag/snap debounce instead of writing JSON on every move event.

## Commands To Re-Run

```bash
swift test
git diff --check
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id smoke-fix --name SmokeFix --state coding --appearance agent-dog
.build/debug/agent-pets set smoke-fix done --message "fixed"
.build/debug/agent-pets run --id smoke-run --name SmokeRun -- /bin/sh -c 'exit 3'
printf 'run-exit=%s\n' "$?"
.build/debug/agent-pets lineup --edge right --spacing 12
.build/debug/agent-pets list
.build/debug/agent-pets remove smoke-fix
.build/debug/agent-pets remove smoke-run
find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l
```

Last verified results in this session:

- `swift test`: passed, 87 XCTest tests, 0 failures.
- `git diff --check`: passed.
- `./script/build_and_run.sh --verify`: passed; `AgentPets` listened on `127.0.0.1:47771`.
- CLI smoke: passed; `agent-pets run` returned child status `3` and recorded the pet as `error`.
- Bundle audit: passed; no `downloads` files staged and resource bundle size was `220K`.
- Visual smoke: pet rendered in `/tmp/agentpets-fix-contact.png`.

## Known Caveats

- Multi-monitor placement still uses app/screen heuristics. The current fix validates restored coordinates and snaps against the panel's screen, but it does not infer the user's terminal display.
- The committed cat/dog sprite strips (`idle`, `walk`, `run`, `jump`, `slide`, `hurt`) are wired through the animation manifests and will cycle frames in the live app. True visual animation and sound confirmation (frame cycling visible on screen, `error.aiff` audible on the `error` state) requires a human running the app interactively — the headless CLI smoke cannot observe these.
- Source download folders may still exist locally as ignored files; they should not be packaged into `dist/AgentPets.app`.
- `agent-pets run` returns the child process exit status. A failed final API update is reported as a warning so the child status is preserved.
- `./script/build_and_run.sh --verify` leaves the app running for CLI smoke. Stop it with `pkill -x AgentPets` after testing if needed.
- `--verify` `wait_for_api` now polls for 15 seconds (150 × 0.1 s) to absorb cold-start latency before the port binds; the prior 5 s window caused false-negative exit 1 even when the app was healthy. If it still times out, the app may still be up — check `lsof -nP -iTCP:47771 -sTCP:LISTEN`.

## M1 Animation/Sound Smoke (run interactively to confirm visuals)

```bash
./script/build_and_run.sh --verify
.build/debug/agent-pets spawn --id anim-cat --name AnimCat --state idle --appearance agent-cat
.build/debug/agent-pets spawn --id anim-dog --name AnimDog --state coding --appearance agent-dog
.build/debug/agent-pets set anim-cat coding --message "coding"
.build/debug/agent-pets set anim-cat waiting_for_user --message "needs input"
.build/debug/agent-pets set anim-cat done --message "complete"
.build/debug/agent-pets set anim-dog error --message "failed"   # plays one quiet error.aiff
.build/debug/agent-pets remove anim-cat
.build/debug/agent-pets remove anim-dog
pkill -x AgentPets
```

Watch for: sprite frames visibly cycle per state, cat vs dog differ, and the `error` transition plays one quiet sound. These are human-visual checks the headless CLI cannot assert.

## Resume Checklist

1. Read this file and `docs/superpowers/agent-pets-progress-tracker.md`.
2. Run `git status --short --branch`.
3. Run the verification queue above before claiming the fixes are complete.
4. If verification fails, fix the failing item before proceeding to any new product work.
