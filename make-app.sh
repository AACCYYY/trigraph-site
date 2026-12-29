#!/bin/bash
# Builds Sill.app. Run make-dmg.sh instead if you want a disk image.
#
# The bundle matters: an unbundled SwiftPM binary has no stable identity for
# TCC, so the Apple Events permission gets attributed to your terminal and the
# grant evaporates. Bundling plus ad-hoc signing fixes that.

set -euo pipefail
cd "$(dirname "$0")"

APP="Sill.app"
BIN="Sill"

echo "==> Checking toolchain"
if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "!! Sill is a macOS app. This machine is $(uname -s)."
    exit 1
fi
command -v swift >/dev/null || { echo "!! No Swift toolchain. Run: xcode-select --install"; exit 1; }
echo "    $(swift --version 2>&1 | head -1)"
echo "    macOS $(sw_vers -productVersion)"

echo "==> Building release binary (universal)"
# Universal, so the same bundle runs on Apple Silicon and Intel. Falls back to
# the host architecture if the SDK cannot produce a fat binary — which is
# expected with Command Line Tools only (no full Xcode): CLT ships one SDK
# slice and a --show-bin-path probe for the other architecture fails cleanly,
# so this isn't a sign anything is broken.
if swift build -c release --arch arm64 --arch x86_64 2>/tmp/sill-universal-build.log; then
    BUILD_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
else
    echo "    universal build unavailable; building for $(uname -m) only"
    swift build -c release
    BUILD_DIR="$(swift build -c release --show-bin-path)"
fi

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD_DIR/$BIN" "$APP/Contents/MacOS/$BIN"

# Icon: the prebuilt .icns ships with the source, but regenerate it from the
# iconset if it is missing or you have edited the artwork.
if [[ -f "Resources/Icon.icns" ]]; then
    cp "Resources/Icon.icns" "$APP/Contents/Resources/Icon.icns"
elif [[ -d "Resources/Icon.iconset" ]]; then
    echo "==> Building Icon.icns from iconset"
    iconutil -c icns "Resources/Icon.iconset" -o "$APP/Contents/Resources/Icon.icns"
else
    echo "!! No icon found; the app will use the generic placeholder."
fi

echo "==> Adding languages"
cp -R Resources/en.lproj Resources/tr.lproj "$APP/Contents/Resources/"
plutil -lint "$APP"/Contents/Resources/*.lproj/*.strings | sed 's/^/    /'

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Sill</string>
    <key>CFBundleDisplayName</key>
    <string>Sill</string>
    <key>CFBundleExecutable</key>
    <string>Sill</string>
    <key>CFBundleIdentifier</key>
    <string>dev.pages.getsill</string>
    <key>CFBundleIconFile</key>
    <string>Icon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.4.1</string>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array><string>en</string><string>tr</string></array>
    <key>CFBundleVersion</key>
    <string>8</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>© 2026 Ada Yasar</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>Sill shows and controls what is playing in Music or Spotify, and checks how many unread messages Mail has.</string>
    <key>NSDownloadsFolderUsageDescription</key>
    <string>Sill tells you when a download has finished.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>Sill shows what's next in your calendar and tells you before something is due. It never changes or uploads your events.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>Sill shows what's next in your calendar and tells you before something is due. It never changes or uploads your events.</string>
    <key>NSRemindersUsageDescription</key>
    <string>Sill shows reminders that are due soon. It never changes or uploads them.</string>
    <key>NSRemindersFullAccessUsageDescription</key>
    <string>Sill shows reminders that are due soon. It never changes or uploads them.</string>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing"
# --force replaces the signature SwiftPM may already have applied. No --deep:
# it is deprecated, and there are no nested bundles to sign anyway.
codesign --force --sign - --identifier dev.pages.getsill "$APP"
codesign --verify --verbose=2 "$APP" 2>&1 | sed 's/^/    /'

echo "==> Verifying the bundle is a real Mac app"
file "$APP/Contents/MacOS/$BIN" | sed 's/^/    /'
lipo -archs "$APP/Contents/MacOS/$BIN" 2>/dev/null | sed 's/^/    architectures: /' || true
plutil -lint "$APP/Contents/Info.plist" | sed 's/^/    /'
# Launch Services will not treat it as an app if it cannot resolve the bundle.
mdls -name kMDItemContentType "$APP" 2>/dev/null | sed 's/^/    /' || true

echo
echo "Built $APP"
echo "  open $APP"
echo "  SILL_DEBUG=1 ./$APP/Contents/MacOS/Sill    # verbose logging"
