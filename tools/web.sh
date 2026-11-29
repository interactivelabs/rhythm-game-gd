#!/usr/bin/env bash
# Export the game for the web and/or serve it locally.
#
#   tools/web.sh            export, then serve
#   tools/web.sh export     export only (build/index.html)
#   tools/web.sh serve [p]  serve build/ at http://localhost:<p> (default 8000)
#
# The server runs in this terminal until Ctrl+C. From WSL, open the URL in the
# Windows browser (WSL2 forwards localhost). After re-exporting, a hard refresh
# (Ctrl+Shift+R) picks up the new build; no need to restart the server.
#
# Override the Godot binary with GODOT=/path/to/godot tools/web.sh
set -euo pipefail

GODOT="${GODOT:-/mnt/c/Program Files/Godot/Godot.exe}"
PRESET="Web"
cd "$(dirname "$0")/.."

export_web() {
	mkdir -p build
	# Keep Godot from importing the export output as project assets.
	touch build/.gdignore
	echo "Exporting preset \"$PRESET\" to build/index.html ..."
	"$GODOT" --headless --path . --export-release "$PRESET" build/index.html
	echo "Export done."
}

serve_web() {
	local port="${1:-8000}"
	[[ -f build/index.html ]] || { echo "build/index.html not found; run '$0 export' first." >&2; exit 1; }
	echo "Serving build/ at http://localhost:$port  (Ctrl+C to stop)"
	python3 -m http.server "$port" --directory build
}

case "${1:-all}" in
	export) export_web ;;
	serve) serve_web "${2:-8000}" ;;
	all) export_web; serve_web "${2:-8000}" ;;
	*) echo "Usage: $0 [export|serve [port]]" >&2; exit 2 ;;
esac
