#!/bin/bash
# Builds Sill and packages it as a distributable disk image.
#
# Produces Sill-1.3.1.dmg containing Sill.app next to an /Applications shortcut,
# which is the drag-to-install convention people expect.

set -euo pipefail
cd "$(dirname "$0")"

APP="Sill.app"
VOL="Sill"
VERSION="1.3.1"
DMG="Sill-${VERSION}.dmg"
STAGE=".dmg-stage"
TMP_DMG=".dmg-rw.dmg"

command -v hdiutil >/dev/null || { echo "hdiutil not found — this must run on macOS."; exit 1; }

./make-app.sh

echo "==> Staging"
rm -rf "$STAGE" "$DMG" "$TMP_DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp "Open Sill first time.txt" "$STAGE/"

# Give the volume the app's icon. .VolumeIcon.icns needs the custom-icon bit
# set on the folder, which SetFile provides when the developer tools are around.
if [[ -f "Resources/Icon.icns" ]]; then
    cp "Resources/Icon.icns" "$STAGE/.VolumeIcon.icns"
fi

echo "==> Creating read-write image"
# Size it from the staged content plus generous slack; a too-small image is the
# usual cause of "hdiutil: create failed - No space left on device".
SIZE_KB=$(du -sk "$STAGE" | cut -f1)
SIZE_MB=$(( SIZE_KB / 1024 + 40 ))
hdiutil create -srcfolder "$STAGE" -volname "$VOL" -fs HFS+ \
    -format UDRW -size "${SIZE_MB}m" "$TMP_DMG" >/dev/null

echo "==> Laying out the window"
MOUNT_DIR="/Volumes/$VOL"
hdiutil attach "$TMP_DMG" -readwrite -noverify -noautoopen >/dev/null
sleep 2

# Finder styling is cosmetic and fails on headless machines or when Automation
# is denied, so none of it is allowed to break the build.
{
    if [[ -f "$MOUNT_DIR/.VolumeIcon.icns" ]] && command -v SetFile >/dev/null; then
        SetFile -a C "$MOUNT_DIR"
    fi
    osascript <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOL"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 160, 800, 640}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set position of item "$APP" of container window to {150, 190}
        set position of item "Applications" of container window to {450, 190}
        set position of item "Open Sill first time.txt" of container window to {300, 380}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
} || echo "    (window styling skipped)"

sync
hdiutil detach "$MOUNT_DIR" >/dev/null || hdiutil detach "$MOUNT_DIR" -force >/dev/null

echo "==> Compressing"
hdiutil convert "$TMP_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG" >/dev/null
rm -rf "$TMP_DMG" "$STAGE"

echo
echo "Built $DMG ($(du -h "$DMG" | cut -f1))"
echo
echo "Not notarised: buyers follow \"Open Sill first time.txt\" once."
