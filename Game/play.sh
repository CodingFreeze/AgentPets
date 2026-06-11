#!/usr/bin/env bash
# Launch AgentPets Village — the standalone Animal Crossing-inspired game.
#
# The game is plain HTML/JS with no build step. You can simply open
# Game/index.html in a browser; this script serves it over localhost
# (nicer for browsers that restrict file:// pages) and opens it.
set -euo pipefail

PORT="${AGENTPETS_VILLAGE_PORT:-47780}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
URL="http://127.0.0.1:${PORT}/index.html"

open_browser() {
  if command -v open >/dev/null 2>&1; then open "$URL"          # macOS
  elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL" # Linux
  else echo "Open ${URL} in your browser."
  fi
}

if command -v python3 >/dev/null 2>&1; then
  echo "AgentPets Village → ${URL}  (Ctrl-C to stop)"
  ( sleep 1; open_browser ) &
  exec python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$DIR"
else
  echo "python3 not found — opening directly from disk instead."
  if command -v open >/dev/null 2>&1; then exec open "$DIR/index.html"
  elif command -v xdg-open >/dev/null 2>&1; then exec xdg-open "$DIR/index.html"
  else
    echo "Open $DIR/index.html in your browser."
    exit 1
  fi
fi
