#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PET_DIR="$ROOT_DIR/Sources/AgentPets/Resources/Pets"
SOUND_DIR="$ROOT_DIR/Sources/AgentPets/Resources/Sounds"
DOWNLOAD_DIR="$ROOT_DIR/.asset-downloads/Pets"
SOUND_DOWNLOAD_DIR="$ROOT_DIR/.asset-downloads/Sounds"

mkdir -p "$DOWNLOAD_DIR" "$SOUND_DOWNLOAD_DIR" "$PET_DIR/agent-cat"

is_zip() {
  python3 - "$1" <<'PY'
import sys, zipfile
path = sys.argv[1]
sys.exit(0 if zipfile.is_zipfile(path) else 1)
PY
}

download_zip() {
  local url="$1"
  local output="$2"
  curl -fsSL "$url" -o "$output"
  is_zip "$output"
}

LAST_TICK_UPLOAD_ID="${LAST_TICK_UPLOAD_ID:-15183780}"
LAST_TICK_DOWNLOAD_JSON="$(curl -fsS -X POST -d "upload_id=$LAST_TICK_UPLOAD_ID" https://last-tick.itch.io/animated-pixel-cats-64x64/download_url || true)"
LAST_TICK_URL="$(printf '%s' "$LAST_TICK_DOWNLOAD_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("url",""))' 2>/dev/null || true)"

if [[ -n "$LAST_TICK_URL" ]] && download_zip "$LAST_TICK_URL" "$DOWNLOAD_DIR/last-tick-pack.zip"; then
  echo "Downloaded Last Tick cat pack"
  rm -rf "$DOWNLOAD_DIR/last-tick-pack"
  unzip -q -o "$DOWNLOAD_DIR/last-tick-pack.zip" -d "$DOWNLOAD_DIR/last-tick-pack"
  echo "PET_ASSET_SOURCE=last-tick"
else
  echo "Last Tick download unavailable or not a zip; downloading CC0 OpenGameArt fallback"
  download_zip https://opengameart.org/sites/default/files/CatnDog.zip "$DOWNLOAD_DIR/CatnDog.zip"
  rm -rf "$DOWNLOAD_DIR/CatnDog"
  unzip -q -o "$DOWNLOAD_DIR/CatnDog.zip" -d "$DOWNLOAD_DIR/CatnDog"
  echo "PET_ASSET_SOURCE=opengameart-catndog"
fi

echo "Downloading Kenney interface sounds"
download_zip https://opengameart.org/sites/default/files/kenney_interfaceSounds.zip "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip"
rm -rf "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds"
unzip -q -o "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds.zip" -d "$SOUND_DOWNLOAD_DIR/kenney_interfaceSounds"

echo "Asset downloads complete. Copy selected PNG frames into $PET_DIR/agent-cat and update manifest.json."
