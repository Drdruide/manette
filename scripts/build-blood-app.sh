#!/bin/bash
# Builds dist/blood/Manette.app from the Blood version (blood/). Installs nothing.
#
#   scripts/build-blood-app.sh           for this Mac
#   SIGNATURE="Developer ID Application: Name (TEAM)" scripts/build-blood-app.sh
#                                        signed with Apple's timestamp, ready for notarisation
#
# Without SIGNATURE, the app is signed with the first "Developer ID Application" certificate of
# the keychain, or ad hoc when there is none. Blood compiles for Apple Silicon and macOS 15 on.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.blood/bin:$PATH"

VERSION="${VERSION:-$(sed -n 's/^ *version: "\(.*\)"$/\1/p' blood/package.blood | head -1)}"
APP="${APP:-dist/blood/Manette.app}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
EXECUTABLE="$PWD/$APP/Contents/MacOS/Manette"
case "$APP" in /*) EXECUTABLE="$APP/Contents/MacOS/Manette" ;; esac
(cd blood && blood build --release -o "$EXECUTABLE")
cp resources/AppIcon.icns "$APP/Contents/Resources/"
# The oldest macOS the binary runs on, as the compiler wrote it there.
MINIMUM="$(otool -l "$EXECUTABLE" | sed -n 's/^ *minos //p' | head -1)"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Manette</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>si.manette.app</string>
  <key>CFBundleName</key><string>Manette</string>
  <key>CFBundleDisplayName</key><string>Manette</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>${MINIMUM}</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Bensoussan Labs</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

if [ -n "${SIGNATURE:-}" ]; then
  codesign --force --sign "$SIGNATURE" --options runtime --timestamp "$APP"
else
  LOCAL=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
  codesign --force --sign "${LOCAL:--}" --options runtime --timestamp=none "$APP"
fi
echo "App: $APP ($(du -sh "$APP" | cut -f1 | tr -d ' ')), version $VERSION, macOS $MINIMUM and later"
