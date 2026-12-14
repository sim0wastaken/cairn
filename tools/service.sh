#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
label=local.cairn-garmin
if [[ -f "$HOME/Library/LaunchAgents/local.simo-garmin.plist" ]]; then label=local.simo-garmin; fi
domain="gui/$(id -u)"
plist="$HOME/Library/LaunchAgents/$label.plist"
dir="$HOME/Library/Application Support/Cairn"
check_route() {
  tailscale serve status --json | python3 -c '
import json,sys
routes=json.load(sys.stdin).get("Web",{}) or {}
for key, value in routes.items():
    if key.endswith(":8443") and value.get("Handlers")!={"/":{"Proxy":"http://127.0.0.1:47387"}}:
        sys.exit("Tailscale port 8443 is already in use")
'
}
if [[ ${1:-} == stop ]]; then
  check_route
  launchctl disable "$domain/$label"
  launchctl bootout "$domain/$label" || true
  tailscale serve --https=8443 off
  exit
fi
test -f "$dir/config.json"
check_route
install -m 600 bridge/phone.html "$dir/phone.html"
if [[ -f bridge/start.ts ]]; then
  pnpm exec esbuild bridge/start.ts --bundle --platform=node --format=esm --outfile="$dir/server.mjs"
else
  install -m 600 bridge/start.mjs "$dir/server.mjs"
fi
mkdir -p "$HOME/Library/LaunchAgents"
node_bin="$(command -v node)"
if [[ -x /opt/homebrew/opt/node@24/bin/node ]]; then node_bin=/opt/homebrew/opt/node@24/bin/node; fi
"$node_bin" -e 'if (+process.versions.node.split(".")[0] < 24) throw Error("Cairn needs Node 24 or newer.")'
t3_bin="$(command -v t3)"
python3 - "$plist" "$label" "$dir" "$node_bin" "$t3_bin" <<'PY'
import os,plistlib,sys
path,label,root,node,t3=sys.argv[1:]
home=os.path.expanduser("~")
with open(path,'wb') as f:
    plistlib.dump(dict(Label=label,ProgramArguments=[node,root+'/server.mjs'],
        EnvironmentVariables=dict(PATH=os.path.dirname(t3)+':'+os.path.dirname(node)+':'+home+'/.local/bin:'+home+'/.t3/bin:/opt/homebrew/bin:/usr/bin:/bin'),
        KeepAlive=True,ThrottleInterval=20,ProcessType="Interactive"),f)
PY
launchctl enable "$domain/$label"
if launchctl print "$domain/$label" &>/dev/null; then
  launchctl kickstart -k "$domain/$label"
else
  launchctl bootstrap "$domain" "$plist"
fi
tailscale serve --bg --https=8443 http://127.0.0.1:47387
