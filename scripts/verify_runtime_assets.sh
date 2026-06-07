#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Roster-driven runtime asset verification: every appearance listed in
# roster.json must have a manifest defining all 8 states, every referenced clip
# strip must exist, be a square-cell PNG, and be exactly frames * frameWidth wide.
/usr/bin/python3 - <<'PY'
import json
import struct
from pathlib import Path

REQUIRED_STATES = {
    "idle", "coding", "researching", "waiting_for_user",
    "done", "blocked", "error", "long_running",
}

def png_pixel_size(path):
    # Read width+height from the PNG IHDR chunk (bytes 16-24).
    with open(path, "rb") as handle:
        header = handle.read(24)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"not a PNG: {path}"
    return struct.unpack(">II", header[16:24])

root = Path.cwd()
roster = json.loads((root / "Sources" / "AgentPetsCore" / "Resources" / "roster.json").read_text())
assert roster, "roster.json is empty"

pets = root / "Sources" / "AgentPets" / "Resources" / "Pets"
for entry in roster:
    appearance = entry["id"]
    appearance_dir = pets / appearance
    manifest_path = appearance_dir / "manifest.json"
    assert manifest_path.exists(), f"missing manifest: {manifest_path}"
    data = json.loads(manifest_path.read_text())

    frame_width = data["frameWidth"]
    assert frame_width == data["frameHeight"], f"non-square frames: {manifest_path}"
    assert set(data["clips"]) == REQUIRED_STATES, f"incomplete states: {manifest_path}"

    # Each clip strip must exist, be square-celled, and be exactly
    # frames * frameWidth wide so a regen that drifts from its declared frame
    # count is caught.
    for clip_name, clip in data["clips"].items():
        strip = appearance_dir / clip["file"]
        assert strip.exists(), f"missing clip strip: {strip}"
        actual_w, actual_h = png_pixel_size(strip)
        assert actual_h == frame_width, f"{strip}: height {actual_h} != cell {frame_width}"
        expected_w = clip["frames"] * frame_width
        assert actual_w == expected_w, (
            f"{strip}: width {actual_w} != frames {clip['frames']} x {frame_width} = {expected_w}"
        )

sounds = json.loads((root / "Sources" / "AgentPets" / "Resources" / "Sounds" / "sounds.json").read_text())
assert sounds["volume"] <= 0.2, sounds
assert sounds["events"] == {
    "attention": "attention.aiff",
    "done": "done.aiff",
    "error": "error.aiff",
}, sounds

print(f"verified {len(roster)} roster creatures")
PY

if test -d dist/AgentPets.app; then
  download_count="$(find dist/AgentPets.app/Contents/Resources/AgentPets_AgentPets.bundle -path '*downloads*' -type f | wc -l | tr -d ' ')"
  test "$download_count" = "0" || {
    echo "bundle includes download cache files: $download_count" >&2
    exit 1
  }
fi

echo "runtime assets verified"
