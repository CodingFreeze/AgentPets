#!/usr/bin/env bash
# Launch AgentPets Village 2 (the Rust/WASM game). Builds if needed, then
# serves web/ on localhost and opens a browser. The game also works by just
# opening Game2/web/index.html — the wasm is embedded in a .js file.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

PORT="${AGENTPETS_VILLAGE2_PORT:-47790}"
URL="http://127.0.0.1:${PORT}/index.html"

if [ ! -f web/game.wasm.js ]; then
  echo "first run: building the game…"
  ./build.sh
fi

open_browser() {
  if command -v open >/dev/null 2>&1; then open "$URL"
  elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$URL"
  else echo "Open ${URL} in your browser."
  fi
}

if command -v python3 >/dev/null 2>&1; then
  echo "AgentPets Village 2 → ${URL}  (Ctrl-C to stop)"
  ( sleep 1; open_browser ) &
  exec python3 -m http.server "$PORT" --bind 127.0.0.1 --directory web
else
  echo "python3 not found — opening directly from disk."
  if command -v open >/dev/null 2>&1; then exec open web/index.html
  elif command -v xdg-open >/dev/null 2>&1; then exec xdg-open web/index.html
  else echo "Open Game2/web/index.html in your browser."; exit 1
  fi
fi
