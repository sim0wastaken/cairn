#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
support="$HOME/Library/Application Support"
sdk=$(cat "$support/Garmin/ConnectIQ/current-sdk.cfg")
key="$support/Cairn/developer_key.der"
case "${1:-watch}" in
  watch) target=watch ;;
  ski) target=watch/field ;;
  *) echo "Choose watch or ski." >&2; exit 1 ;;
esac
. tools/target.sh "${2:-fenix843mm}"
if [[ "$target" == watch/field && "$ski" == 0 ]]; then
  echo "Cairn Ski is unavailable on $device." >&2
  exit 1
fi
test -s "$key" || { echo "Build a private watch copy first." >&2; exit 1; }
open "$sdk/bin/ConnectIQ.app"
stage=$(mktemp -d /private/tmp/cairn-sim.XXXXXXXX)
cleanup() {
  [[ -n "$stage" && "$stage" == /private/tmp/cairn-sim.???????? && -d "$stage" && ! -L "$stage" ]] || return 1
  rm -r -- "$stage"
}
trap cleanup EXIT
tar -cf - watch/{source,resources,common,manifest.xml,monkey.jungle,targets.jungle} watch/field/{source,resources,manifest.xml,monkey.jungle} | tar -xf - -C "$stage"
node --input-type=module - "$stage" <<'JS'
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { homedir } from "node:os";
import { configSchema, previewKey } from "./bridge/providers.ts";
const c = configSchema.parse(JSON.parse(readFileSync(homedir() + "/Library/Application Support/Cairn/config.json")));
for (const [dir, route] of [["main", "watch"], ["field", "ski"]]) {
  const path = process.argv[2] + "/watch/generated/" + dir;
  mkdirSync(path, { recursive: true });
  const prefix = dir === "main" ? "(:background) " : "";
  writeFileSync(path + "/Connection.mc",
    prefix + "const ENDPOINT = " + JSON.stringify(c.origin + "/" + route) + ";\n" +
    prefix + 'const AUTH = "Bearer ' + previewKey(c.watchKey, route) + '";\n');
}
JS
jungle="$stage/$target/monkey.jungle"
if [[ "$target" == watch ]]; then jungle+=";$stage/watch/targets.jungle"; fi
"$sdk/bin/monkeyc" -f "$jungle" -d "$device" -y "$key" -o "$stage/live.prg" -w -l 3 -r
echo "Private live preview. Close the simulated app to finish."
if "$sdk/bin/monkeydo" "$stage/live.prg" "$device" 2>&1 | tee "$stage/run.log"; then exit 0; fi
# A cold simulator can still be opening its device socket after a short build.
grep -Fxq "Unable to connect to simulator." "$stage/run.log" || exit 1
"$sdk/bin/monkeydo" "$stage/live.prg" "$device"
