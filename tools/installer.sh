#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
. tools/target.sh "${1:-fenix843mm}"
bash tools/build.sh "$device"
app="$out/Cairn.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
profile="$HOME/Library/Application Support/Garmin/ConnectIQ/Devices/$device/compiler.json"
models=$(python3 - "$profile" <<'PYCODE'
import json,re,sys
with open(sys.argv[1]) as file:
    parts = [part["number"] for part in json.load(file)["partNumbers"]]
if not parts or not all(re.fullmatch(r"006-[A-Z0-9]{5}-[0-9]{2}", part) for part in parts):
    raise SystemExit("Invalid Garmin part numbers.")
print(",".join(f'"<PartNumber>{part}</PartNumber>"' for part in parts))
PYCODE
)
clang "-DCAIRN_MODELS=$models" "-DCAIRN_SKI=$ski" -Wall -Wextra -Werror -O2 -I/opt/homebrew/include -L/opt/homebrew/lib installer/transfer.c -lmtp -o "$app/Contents/MacOS/transfer"
swiftc -swift-version 6 -O -parse-as-library installer/Cairn.swift -o "$app/Contents/MacOS/Cairn"
install -m 600 "$out/CAIRN.PRG" "$app/Contents/Resources/CAIRN.PRG"
if [[ "$ski" == 1 ]]; then
  install -m 600 "$out/CAIRNSKI.PRG" "$app/Contents/Resources/CAIRNSKI.PRG"
fi
install -m 600 bridge/quick.json "$app/Contents/Resources/quick.json"
mkdir -p dist/Cairn.iconset
for size in 16 32 128 256 512; do
  sips -s format png -z "$size" "$size" watch/resources/summit.svg --out "dist/Cairn.iconset/icon_${size}x${size}.png" >/dev/null
  sips -s format png -z "$((size*2))" "$((size*2))" watch/resources/summit.svg --out "dist/Cairn.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns dist/Cairn.iconset -o "$app/Contents/Resources/Cairn.icns"
python3 - "$app/Contents/Info.plist" "$profile" "$device" "$ski" <<'PY'
import json,plistlib,sys
with open(sys.argv[2]) as profile:
    model = json.load(profile)["displayName"]
with open(sys.argv[1],"wb") as file:
    plistlib.dump(dict(CFBundleIdentifier="local.cairn.garmin", CFBundleName="Cairn",
        CFBundleExecutable="Cairn", CFBundlePackageType="APPL", CFBundleVersion="9",
        CairnDevice=sys.argv[3], CairnModel=model, CairnSki=sys.argv[4]=="1",
        CFBundleIconFile="Cairn.icns", NSHighResolutionCapable=True),file)
PY
codesign --force --sign - "$app/Contents/MacOS/transfer"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
