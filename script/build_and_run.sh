#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="AgentPets"
BUNDLE_ID="dev.agentpets.AgentPets"
MIN_SYSTEM_VERSION="14.0"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

BUILD_DIR="$(swift build --show-bin-path)"
BUILD_RESOURCE_BUNDLE="$BUILD_DIR/${APP_NAME}_${APP_NAME}.bundle"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true
rm -rf "$BUILD_RESOURCE_BUNDLE"

swift build
BUILD_BINARY="$BUILD_DIR/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

if [[ -d "$BUILD_RESOURCE_BUNDLE" ]]; then
  cp -R "$BUILD_RESOURCE_BUNDLE" "$APP_RESOURCES/"
  rm -rf \
    "$APP_RESOURCES/${APP_NAME}_${APP_NAME}.bundle/Pets/downloads" \
    "$APP_RESOURCES/${APP_NAME}_${APP_NAME}.bundle/Sounds/downloads"
fi

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

run_app() {
  "$APP_BINARY"
}

open_app() {
  open -n "$APP_BUNDLE"
}

launch_bare_background() {
  nohup "$APP_BINARY" >/tmp/agentpets-build-and-run.log 2>&1 &
}

wait_for_api() {
  # Poll up to 15s (150 x 0.1s). A freshly `open -n`'d .app on cold start
  # (Gatekeeper, dyld, SwiftUI window setup) can take well over 5s to bind the
  # local API port even though the app is healthy.
  for _ in {1..150}; do
    if lsof -nP -iTCP:47771 -sTCP:LISTEN >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.1
  done
  return 1
}

case "$MODE" in
  run)
    run_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    if ! wait_for_api; then
      echo "AgentPets.app did not bind API after open -n; retrying with bare binary..." >&2
      pkill -x "$APP_NAME" >/dev/null 2>&1 || true
      launch_bare_background
      wait_for_api
    fi
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify]" >&2
    exit 2
    ;;
esac
