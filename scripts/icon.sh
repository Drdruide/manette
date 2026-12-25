#!/bin/bash
# Regenerates the app's icon, resources/AppIcon.icns, from scripts/icon.swift. Only needed when the
# icon changes: the file is kept with the sources.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
swift scripts/icon.swift "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o resources/AppIcon.icns
echo "Icon: resources/AppIcon.icns ($(du -h resources/AppIcon.icns | cut -f1 | tr -d ' '))"
