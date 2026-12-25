#!/bin/bash
# Builds dist/blood/Manette.dmg, the file people download: the app and a way to the Applications
# folder. Publishes nothing.
#
#   scripts/build-dmg.sh                     signed, not notarised: macOS warns whoever downloads it
#   NOTARY=profile scripts/build-dmg.sh      sent to Apple, and stapled with its answer
#
# The profile is the one given to `xcrun notarytool store-credentials`.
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
echo "Disk image: $DMG ($(du -h "$DMG" | cut -f1 | tr -d ' '))"
