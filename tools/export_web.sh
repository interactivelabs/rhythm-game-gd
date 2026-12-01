#!/usr/bin/env bash
# Exports the game for the web (the "Web" preset in export_presets.cfg) to
# build/index.html. Serve it with tools/serve_web.sh.
#
# Override the Godot binary with GODOT=/path/to/godot tools/export_web.sh
set -euo pipefail

GODOT="${GODOT:-/mnt/c/Program Files/Godot/Godot.exe}"
PRESET="Web"
cd "$(dirname "$0")/.."

mkdir -p build
# Keep Godot from importing the export output as project assets.
touch build/.gdignore
echo "Exporting preset \"$PRESET\" to build/index.html ..."
"$GODOT" --headless --path . --export-release "$PRESET" build/index.html
echo "Export done."
