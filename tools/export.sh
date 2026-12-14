#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
support="$HOME/Library/Application Support"
sdk=$(cat "$support/Garmin/ConnectIQ/current-sdk.cfg")
key="$support/Cairn/developer_key.der"
test -s "$key" || { echo "Restore the Garmin developer signing key first." >&2; exit 1; }
mkdir -p dist/store
# SDK debug metadata includes absolute source paths. Stage only generic sources under a neutral path.
stage=$(mktemp -d /private/tmp/cairn-export.XXXXXXXX)
cleanup() {
  [[ -n "$stage" && "$stage" == /private/tmp/cairn-export.???????? && -d "$stage" && ! -L "$stage" ]] || return 1
  rm -r -- "$stage"
}
trap cleanup EXIT
tar -cf - watch/{source,resources,common,store,manifest.xml,store.jungle,targets.jungle} watch/field/{source,resources,manifest.xml,store.jungle} | tar -xf - -C "$stage"
export_app() {
  local output="$PWD/dist/store/$2.iq"
  local jungle="$stage/$1"
  if [[ "$2" = Cairn ]]; then jungle+=";$stage/watch/targets.jungle"; fi
  "$sdk/bin/monkeyc" -f "$jungle" -y "$key" -w -l 3 -r -e -o "$output"
  tar -xOf "$output" > "$stage/contents"
  if LC_ALL=C grep -aEq '(/Users/|Bearer [0-9a-f]{64}|[a-z0-9-]+\.ts\.net:|/generated/)' "$stage/contents"; then
    unlink "$output"
    echo "Unexpected private build content in $2" >&2
    exit 1
  fi
  tar -xOf "$output" '*/[0-9]*-settings.json' | grep '"pairCode"' >/dev/null
  shasum -a 256 "$output"
}
export_app watch/store.jungle Cairn
export_app watch/field/store.jungle CairnSki
