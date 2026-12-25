#!/bin/bash
# Builds dist/blood/Manette.dmg, the file people download: the app and a way to the Applications
# folder. And dist/blood/appcast.xml, where the apps already installed learn of this version: both go
# in the GitHub release. Publishes nothing.
#
#   scripts/build-dmg.sh                     signed, not notarised: macOS warns whoever downloads it
#   NOTARY=profile scripts/build-dmg.sh      sent to Apple, and stapled with its answer
#   NOTES=file.md scripts/build-dmg.sh       with what is new, shown to who is offered the update
#
# The profile is the one given to `xcrun notarytool store-credentials`. The key that signs the updates
# is in the keychain, under the name "manette" (Sparkle's generate_keys --account manette).
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="${SIGNATURE:-$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)}"
[ -n "$IDENTITY" ] || { echo "No \"Developer ID Application\" certificate in the keychain." >&2; exit 1; }
DMG=dist/blood/Manette.dmg
WORK="$(mktemp -d)"
FOLDER="$WORK/Manette"
trap 'hdiutil detach -quiet "$WORK/disk" 2>/dev/null || true; rm -rf "$WORK"' EXIT

SIGNATURE="$IDENTITY" APP="$FOLDER/Manette.app" scripts/build-blood-app.sh
ln -s /Applications "$FOLDER/Applications"
# The disk's own icon, and its window as the Finder opens it: the app, and Applications beside it.
cp resources/AppIcon.icns "$FOLDER/.VolumeIcon.icns"
cp resources/disk-window.DS_Store "$FOLDER/.DS_Store"
mkdir -p "$(dirname "$DMG")"

# A disk says it has an icon by a mark on itself, which can only be set once it is mounted.
DRAFT="$WORK/draft.dmg"
hdiutil create -quiet -volname Manette -srcfolder "$FOLDER" -fs HFS+ -format UDRW "$DRAFT"
hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$WORK/disk" "$DRAFT"
xcrun SetFile -a C "$WORK/disk"
hdiutil detach -quiet "$WORK/disk"
hdiutil convert -quiet "$DRAFT" -format ULMO -ov -o "$DMG"
codesign --force --sign "$IDENTITY" --timestamp "$DMG"

if [ -n "${NOTARY:-}" ]; then
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi

# Signed last: notarising changes the file.
VERSION="$(plutil -extract CFBundleShortVersionString raw "$FOLDER/Manette.app/Contents/Info.plist")"
mkdir "$WORK/feed"
cp "$DMG" "$WORK/feed/"
[ -z "${NOTES:-}" ] || cp "$NOTES" "$WORK/feed/Manette.md"
"$(scripts/sparkle.sh)/bin/generate_appcast" --account manette --embed-release-notes --maximum-deltas 0 \
  --link https://manette.bensoussan-labs.com \
  --download-url-prefix "https://github.com/Drdruide/manette/releases/download/v$VERSION/" "$WORK/feed"
cp "$WORK/feed/appcast.xml" dist/blood/appcast.xml
echo "Disk image: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
