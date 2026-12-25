#!/bin/bash
# Builds dist/blood/Manette.app from the Blood version (blood/). Installs nothing.
#
#   scripts/build-blood-app.sh           for this Mac
#   SIGNATURE="Developer ID Application: Name (TEAM)" scripts/build-blood-app.sh
#                                        signed with Apple's timestamp, ready for notarisation,
#                                        and with Sparkle in it, which brings the next versions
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

# Sparkle, without what Manette has no use for: Intel's code, the services of sandboxed apps, what
# compilers read, and the languages Manette does not speak.
UPDATES=""
if [ -n "${SIGNATURE:-}" ]; then
  SPARKLE="$(scripts/sparkle.sh)"
  FRAMEWORK="$APP/Contents/Frameworks/Sparkle.framework"
  mkdir -p "$APP/Contents/Frameworks"
  ditto --arch arm64 "$SPARKLE/Sparkle.framework" "$FRAMEWORK"
  for UNUSED in XPCServices Headers PrivateHeaders Modules; do
    rm -rf "$FRAMEWORK/$UNUSED" "$FRAMEWORK/Versions/B/$UNUSED"
  done
  find "$FRAMEWORK" -name '*.lproj' ! -name Base.lproj ! -name en.lproj -prune -exec rm -rf {} +
  cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"
  for PART in Versions/B/Autoupdate Versions/B/Updater.app ""; do
    codesign --force --sign "$SIGNATURE" --options runtime --timestamp "$FRAMEWORK/$PART"
  done
  # The public half of the key that signs the new versions: scripts/build-dmg.sh has the other one.
  UPDATES="<key>SUFeedURL</key><string>https://manette.bensoussan-labs.com/appcast.xml</string>
  <key>SUPublicEDKey</key><string>1IW4UgiiMTbH0EvBsEEVOaMgvpdrq4XCz3u6TOMf0CQ=</string>"
fi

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
  ${UPDATES}
</dict></plist>
PLIST

if [ -n "${SIGNATURE:-}" ]; then
  codesign --force --sign "$SIGNATURE" --options runtime --timestamp "$APP"
else
  LOCAL=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
  codesign --force --sign "${LOCAL:--}" --options runtime --timestamp=none "$APP"
fi
echo "App: $APP ($(du -sh "$APP" | cut -f1 | tr -d ' ')), version $VERSION, macOS $MINIMUM and later"
