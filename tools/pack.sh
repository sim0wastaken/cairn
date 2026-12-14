#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077
mkdir -p dist
stage=$(mktemp -d "$PWD/dist/package.XXXXXXXX")
cleanup() {
  [[ -n "$stage" && "$stage" == "$PWD"/dist/package.???????? && -d "$stage" && ! -L "$stage" ]] || return 1
  rm -r -- "$stage"
}
trap cleanup EXIT
root="$stage/Cairn"
mkdir -p "$root/bridge" "$root/tools"
pnpm exec esbuild tools/{configure,pair,status}.mjs --bundle --platform=node --format=esm \
  --outdir="$root/tools" --out-extension:.js=.mjs --splitting --minify
pnpm exec esbuild bridge/start.ts --bundle --platform=node --format=esm --outfile="$root/bridge/start.mjs" --minify
install -m 755 tools/cairn "$root/cairn"
install -m 644 tools/{service,setup}.sh "$root/tools/"
install -m 644 bridge/phone.html "$root/bridge/"
install -m 644 LICENSE docs/{setup,privacy}.md "$root/"
install -m 644 node_modules/zod/LICENSE "$root/Zod-LICENSE"
(cd "$stage" && zip -q -X -r bridge.zip Cairn)
unzip -tq "$stage/bridge.zip"
install -m 600 "$stage/bridge.zip" dist/Cairn-Mac.zip
shasum -a 256 dist/Cairn-Mac.zip
