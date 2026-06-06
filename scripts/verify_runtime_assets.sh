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
