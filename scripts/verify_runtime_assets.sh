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
import struct
from pathlib import Path

def png_pixel_width(path):
    # Read the width field from the PNG IHDR chunk (bytes 16-20).
    with open(path, "rb") as handle:
        header = handle.read(24)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"not a PNG: {path}"
    return struct.unpack(">I", header[16:20])[0]

root = Path.cwd()
for appearance in ("agent-cat", "agent-dog"):
    appearance_dir = root / "Sources" / "AgentPets" / "Resources" / "Pets" / appearance
    manifest_path = appearance_dir / "manifest.json"
    data = json.loads(manifest_path.read_text())
    frame_width = data["frameWidth"]
    assert frame_width == 128, manifest_path
    assert data["frameHeight"] == 128, manifest_path
    assert set(data["clips"]) == {
        "idle", "coding", "researching", "waiting_for_user",
        "done", "blocked", "error", "long_running"
    }, manifest_path
    assert data["clips"]["idle"]["frames"] > 1, manifest_path
    assert data["clips"]["coding"]["frames"] > 1, manifest_path
    assert data["clips"]["waiting_for_user"]["frames"] > 1, manifest_path

    # Every clip's strip must be exactly frames * frameWidth pixels wide, so a
    # future strip regen that drifts from its declared frame count is caught.
    for clip_name, clip in data["clips"].items():
        strip = appearance_dir / clip["file"]
        actual = png_pixel_width(strip)
        expected = clip["frames"] * frame_width
        assert actual == expected, (
            f"{strip}: width {actual} != frames {clip['frames']} x {frame_width} = {expected}"
        )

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

# --- roster completeness ---
ROSTER="Sources/AgentPetsCore/Resources/roster.json"
PETS="Sources/AgentPets/Resources/Pets"
ids=$(python3 -c "import json;print(' '.join(e['id'] for e in json.load(open('$ROSTER'))))")
count=0
for id in $ids; do
  man="$PETS/$id/manifest.json"
  [ -f "$man" ] || { echo "MISSING manifest: $man"; exit 1; }
  python3 -c "import json,sys;m=json.load(open('$man'));req={'idle','coding','researching','waiting_for_user','done','blocked','error','long_running'};sys.exit(0 if req<=set(m['clips']) else 1)" || { echo "INCOMPLETE states: $man"; exit 1; }
  files=$(python3 -c "import json;m=json.load(open('$man'));print(' '.join(sorted({c['file'] for c in m['clips'].values()})))")
  for f in $files; do [ -f "$PETS/$id/$f" ] || { echo "MISSING clip: $PETS/$id/$f"; exit 1; }; done
  count=$((count+1))
done
echo "roster assets verified ($count creatures)"
