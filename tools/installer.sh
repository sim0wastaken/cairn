#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
app="dist/Cairn.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [[ -f "$app/Contents/Resources/T3SKI.PRG" ]]; then
  unlink "$app/Contents/Resources/T3SKI.PRG"
fi
clang -Wall -Wextra -Werror -O2 -I/opt/homebrew/include -L/opt/homebrew/lib installer/transfer.c -lmtp -o "$app/Contents/MacOS/transfer"
swiftc -swift-version 6 -O -parse-as-library installer/Cairn.swift -o "$app/Contents/MacOS/Cairn"
install -m 600 dist/CAIRN.PRG "$app/Contents/Resources/CAIRN.PRG"
install -m 600 dist/CAIRNSKI.PRG "$app/Contents/Resources/CAIRNSKI.PRG"
install -m 600 bridge/quick.json "$app/Contents/Resources/quick.json"
mkdir -p dist/Cairn.iconset
for size in 16 32 128 256 512; do
  sips -s format png -z "$size" "$size" watch/resources/summit.svg --out "dist/Cairn.iconset/icon_${size}x${size}.png" >/dev/null
  sips -s format png -z "$((size*2))" "$((size*2))" watch/resources/summit.svg --out "dist/Cairn.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns dist/Cairn.iconset -o "$app/Contents/Resources/Cairn.icns"
python3 - "$app/Contents/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as file:
    plistlib.dump(dict(CFBundleIdentifier="local.cairn.garmin", CFBundleName="Cairn",
        CFBundleExecutable="Cairn", CFBundlePackageType="APPL", CFBundleVersion="8",
        CFBundleIconFile="Cairn.icns", NSHighResolutionCapable=True),file)
PY
codesign --force --sign - "$app/Contents/MacOS/transfer"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
