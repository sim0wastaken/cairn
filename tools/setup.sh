#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for dependency in node t3 tailscale python3; do
  command -v "$dependency" >/dev/null || { echo "Install $dependency before setting up Cairn." >&2; exit 1; }
done
if [[ -f bridge/start.ts ]]; then command -v pnpm >/dev/null; fi
node tools/configure.mjs "$@"
bash tools/service.sh
echo "Bridge started. Run the catalog command for Quick chat and the full project catalog."
