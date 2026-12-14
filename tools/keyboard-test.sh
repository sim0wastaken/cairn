#!/bin/bash
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
support="$HOME/Library/Application Support"
sdk=$(cat "$support/Garmin/ConnectIQ/current-sdk.cfg")
mkdir -p dist
"$sdk/bin/monkeyc" -f watch/tests.jungle -d fenix843mm -y "$support/Cairn/developer_key.der" -o dist/keys.prg -w -l 3 -t
# SDK 9.3.1 on macOS exits 1 on both PASS and FAIL. Require a positive simulator verdict.
result=0
"$sdk/bin/monkeydo" dist/keys.prg fenix843mm -t 2>&1 | tee dist/keys.log || result=$?
[[ $result -le 1 ]]
grep -Eq '^PASSED \(passed=[1-9][0-9]*, failed=0, errors=0\)' dist/keys.log
