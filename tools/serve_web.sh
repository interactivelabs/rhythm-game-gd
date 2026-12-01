#!/usr/bin/env bash
# Serves the web export in build/ at http://localhost:<port> (default 8000).
# Export first with tools/export_web.sh.
#
#   tools/serve_web.sh [port]
#
# The server runs in this terminal until Ctrl+C. From WSL, open the URL in the
# Windows browser (WSL2 forwards localhost). After re-exporting, a hard refresh
# (Ctrl+Shift+R) picks up the new build; no need to restart the server.
set -euo pipefail

PORT="${1:-8000}"
cd "$(dirname "$0")/.."

[[ -f build/index.html ]] || { echo "build/index.html not found; run tools/export_web.sh first." >&2; exit 1; }
echo "Serving build/ at http://localhost:$PORT  (Ctrl+C to stop)"
python3 -m http.server "$PORT" --directory build
