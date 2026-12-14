#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
. tools/target.sh "${1:-fenix843mm}"
support="$HOME/Library/Application Support"
dir="$support/Cairn"
test -f "$dir/config.json" || { echo "Run tools/configure.mjs before building." >&2; exit 1; }
sdk=$(cat "$support/Garmin/ConnectIQ/current-sdk.cfg")
if [[ ! -f "$dir/developer_key.der" ]]; then
  openssl genrsa 4096 | openssl pkcs8 -topk8 -inform PEM -outform DER -out "$dir/developer_key.der" -nocrypt
fi
mkdir -p watch/generated/main watch/generated/field "$out"
trap 'unlink watch/generated/main/Connection.mc 2>/dev/null || true; unlink watch/generated/field/SkiConnection.mc 2>/dev/null || true' EXIT
node --input-type=module <<'JS'
import fs from 'node:fs';
import { homedir } from 'node:os';
import { configSchema, skiKey } from './bridge/providers.ts';
const c = configSchema.parse(JSON.parse(fs.readFileSync(homedir() + '/Library/Application Support/Cairn/config.json')));
fs.writeFileSync('watch/generated/main/Connection.mc',
  '(:background) const ENDPOINT = ' + JSON.stringify(c.origin + '/watch') + ';\n' +
  '(:background) const AUTH = "Bearer ' + c.watchKey + '";\n');
fs.writeFileSync('watch/generated/field/SkiConnection.mc',
  'const ENDPOINT = ' + JSON.stringify(c.origin + '/ski') + ';\n' +
  'const AUTH = "Bearer ' + skiKey(c.watchKey) + '";\n');
JS
if [[ "$ski" == 1 ]]; then
  "$sdk/bin/monkeyc" -f watch/field/monkey.jungle -d "$device" -y "$dir/developer_key.der" -o "$out/CAIRNSKI.PRG" -w -l 3 -r
fi
"$sdk/bin/monkeyc" -f "watch/monkey.jungle;watch/targets.jungle" -d "$device" -y "$dir/developer_key.der" -o "$out/CAIRN.PRG" -w -l 3 -r
