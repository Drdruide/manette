#!/bin/bash
# Builds Manette's site into site/public: the pages, and the app's window as WebAssembly.
# Publishes nothing.
#
#   scripts/build-site.sh            then: python3 -m http.server -d site/public 8766
#
# The window needs a WebAssembly linker, wasm-ld: LLVM's (brew install lld) or the one Rust brings.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.blood/bin:$PATH"

TOOLS="$(mktemp -d)"
trap 'rm -rf "$TOOLS"' EXIT
if ! command -v wasm-ld >/dev/null; then
  while read -r LINKER; do
    "$LINKER" -flavor wasm --version >/dev/null 2>&1 && ln -s "$LINKER" "$TOOLS/wasm-ld" && break
  done < <(find "$HOME/.rustup/toolchains" -name rust-lld -type f 2>/dev/null)
  [ -e "$TOOLS/wasm-ld" ] || { echo "wasm-ld is missing: brew install lld" >&2; exit 1; }
  export PATH="$TOOLS:$PATH"
fi

# Compiles, and stays quiet unless something is wrong.
build() { blood build "$@" >"$TOOLS/said" 2>&1 || { cat "$TOOLS/said" >&2; exit 1; }; }

rm -rf site/public
cp -R site/static site/public
build site/demo --cdylib --release --opt=z --target wasm32-unknown-unknown -o site/public/manette.wasm

# The style goes in the pages. Browsers keep the code for hours: each version has its own address, for
# a page never to get the code of the one before.
rm site/public/style.css
CODE=(page.js window.js scenes.js manette.wasm window.webp window-880.webp)
VERSION="/v/$(cd site/public && cat "${CODE[@]}" | cksum | cut -d' ' -f1)"
mkdir -p "site/public$VERSION"
(cd site/public && mv "${CODE[@]}" ".$VERSION/")

build site/pages --release -o "$TOOLS/pages"
"$TOOLS/pages" "$VERSION"
WINDOW="site/public$VERSION/manette.wasm"
echo "The window: $(($(wc -c <"$WINDOW") / 1024)) KB, $(gzip -9c "$WINDOW" | wc -c | awk '{print int($1 / 1024)}') KB once compressed"
