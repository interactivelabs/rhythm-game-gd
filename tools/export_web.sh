#!/usr/bin/env bash
# Exports the game for the web (the "Web" preset in export_presets.cfg).
#
#   tools/export_web.sh            # local test build -> build/index.html
#   tools/export_web.sh --publish  # distribution build -> build/publish/
#
# Local builds are served with tools/serve_web.sh (http://localhost:8000).
#
# --publish makes the build that tools/deploy_web.sh uploads to R2:
#   - build/publish/ is wiped first, so no stale file from an older export
#     can be uploaded alongside the new one.
#   - Fixed file names (index.*), so each deploy overwrites the previous one
#     in the bucket. Purge the Cloudflare cache after deploying.
#   - No .gdignore inside the output (build/.gdignore already keeps Godot out
#     of the whole build/ tree), so the folder holds only files to upload.
#   The publish build is also reachable locally through tools/serve_web.sh at
#   http://localhost:8000/publish/.
#
# Override the Godot binary with GODOT=/path/to/godot tools/export_web.sh
set -euo pipefail

GODOT="${GODOT:-/mnt/c/Program Files/Godot/Godot.exe}"
PRESET="Web"
cd "$(dirname "$0")/.."

publish=false
case "${1:-}" in
  "") ;;
  --publish) publish=true ;;
  -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "Unknown option: $1 (use --publish or --help)" >&2; exit 2 ;;
esac

mkdir -p build
# Keep Godot from importing the export output (build/ and below) as project assets.
touch build/.gdignore

if ! $publish; then
  echo "Exporting preset \"$PRESET\" to build/index.html ..."
  "$GODOT" --headless --path . --export-release "$PRESET" build/index.html
  echo "Export done."
  exit 0
fi

out="build/publish"

rm -rf "$out"
mkdir -p "$out"
echo "Exporting preset \"$PRESET\" to $out/index.html ..."
"$GODOT" --headless --path . --export-release "$PRESET" "$out/index.html"

[[ -f "$out/index.html" && -f "$out/index.wasm" && -f "$out/index.pck" ]] \
  || { echo "Export failed: expected $out/index.{html,wasm,pck}." >&2; exit 1; }

echo "Publish build ready in $out/:"
( cd "$out" && ls -lh | tail -n +2 | awk '{printf "  %6s  %s\n", $5, $9}' )
