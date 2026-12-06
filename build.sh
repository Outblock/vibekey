#!/bin/bash
# Build VibeKey.app into ./dist and sign it with a stable identity
# (a stable signature keeps the Accessibility / Input Monitoring grants across rebuilds).
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP=dist/VibeKey.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/VibeKey "$APP/Contents/MacOS/VibeKey"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources" && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
IDENTITY="${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | grep -v REVOKED | grep 'Apple Development' | head -1 | awk '{print $2}')}"
codesign --force --options runtime --sign "${IDENTITY:--}" "$APP"
echo "Built $APP"

# ./build.sh --install  → replace /Applications/VibeKey.app and relaunch it
if [[ "${1:-}" == "--install" ]]; then
  pkill -x VibeKey || true
  sleep 1
  rm -rf /Applications/VibeKey.app
  ditto "$APP" /Applications/VibeKey.app
  open /Applications/VibeKey.app
  echo "Installed /Applications/VibeKey.app"
fi
