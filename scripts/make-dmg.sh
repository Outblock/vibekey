#!/bin/bash
# Package dist/VibeKey.app into dist/VibeKey.dmg with a drag-to-Applications layout.
# Run after ./build.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
APP=dist/VibeKey.app
DMG=dist/VibeKey.dmg
VOL=VibeKey
[ -d "$APP" ] || { echo "Run ./build.sh first"; exit 1; }

STAGE=$(mktemp -d)
RW=$(mktemp -u).dmg
trap 'rm -rf "$STAGE" "$RW"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
mkdir "$STAGE/.background"
cp Resources/dmg-background.tiff "$STAGE/.background/background.tiff"

hdiutil detach "/Volumes/$VOL" -quiet 2>/dev/null || true
hdiutil create -volname "$VOL" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW" >/dev/null
DEV=$(hdiutil attach "$RW" -readwrite -noverify -noautoopen | awk '/Apple_HFS/{print $1}')

# Window layout (best effort: needs Finder automation permission)
osascript <<OSA || echo "warning: Finder layout skipped"
tell application "Finder"
  tell disk "$VOL"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 840, 590}
    set opts to the icon view options of container window
    set arrangement of opts to not arranged
    set icon size of opts to 112
    set background picture of opts to file ".background:background.tiff"
    set position of item "VibeKey.app" of container window to {170, 200}
    set position of item "Applications" of container window to {470, 200}
    update without registering applications
    delay 1
    close
  end tell
end tell
OSA

cp Resources/AppIcon.icns "/Volumes/$VOL/.VolumeIcon.icns"
SetFile -a C "/Volumes/$VOL" 2>/dev/null || true
sync
hdiutil detach "$DEV" -quiet
rm -f "$DMG"
hdiutil convert "$RW" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
pick() { security find-identity -v -p codesigning | grep "$1" | head -1 | awk '{print $2}'; }
IDENTITY="${SIGN_IDENTITY:-$(pick 'Developer ID Application')}"
IDENTITY="${IDENTITY:-$(pick 'Apple Development')}"
[ -n "$IDENTITY" ] && codesign --timestamp --sign "$IDENTITY" "$DMG"

# Notarize + staple when App Store Connect API credentials are given:
#   NOTARY_KEY=/path/AuthKey_XXXX.p8 NOTARY_KEY_ID=XXXX NOTARY_ISSUER=<uuid> scripts/make-dmg.sh
if [ -n "${NOTARY_KEY:-}" ]; then
  xcrun notarytool submit "$DMG" --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
  xcrun stapler staple "$DMG"
fi
echo "Built $DMG"
