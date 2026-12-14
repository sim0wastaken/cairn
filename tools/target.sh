# Source from the repository root before creating any files for a private build.
device=${1:-fenix843mm}
if [[ ! "$device" =~ ^[a-z0-9]+$ ]] || ! grep -Fq "<iq:product id=\"$device\"" watch/manifest.xml; then
  echo "Unsupported Garmin profile. See docs/devices.md." >&2
  exit 1
fi
out=dist
if [[ "$device" != fenix843mm ]]; then out="dist/targets/$device"; fi
ski=0
if grep -Fq "<iq:product id=\"$device\"" watch/field/manifest.xml; then ski=1; fi
