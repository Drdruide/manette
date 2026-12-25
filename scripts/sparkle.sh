#!/bin/bash
# Prints where Sparkle is, the framework that updates the app and its tools, downloaded the first
# time (16 MB) and checked.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=2.11.1
SHA256=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
PLACE="$PWD/dist/sparkle-$VERSION"

if [ ! -d "$PLACE" ]; then
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  curl -fsSL -o "$WORK/sparkle.tar.xz" "https://github.com/sparkle-project/Sparkle/releases/download/$VERSION/Sparkle-$VERSION.tar.xz"
  echo "$SHA256  $WORK/sparkle.tar.xz" | shasum -a 256 --check --quiet >&2
  mkdir -p "$WORK/sparkle" "$(dirname "$PLACE")"
  tar -xJf "$WORK/sparkle.tar.xz" -C "$WORK/sparkle"
  mv "$WORK/sparkle" "$PLACE"
fi
echo "$PLACE"
