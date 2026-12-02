#!/usr/bin/env bash
# Uploads the publish build (build/publish/, made by tools/export_web.sh
# --publish) to the R2 bucket under rhythm/, using the Cloudflare `cf` CLI.
#
#   tools/deploy_web.sh [--dry-run]
#
# Environment:
#   CF_DOMAIN  custom domain the bucket is served from. When set, the cache
#              for <domain>/rhythm/ is purged after the upload and the
#              content type / compression of index.wasm is checked.
#              Without it, purge the cache yourself afterwards.
#   BUCKET     R2 bucket (default: rhythm-game-gd)
#
# index.html is uploaded last, so it never points at files that aren't there.
# Cache-Control isn't set here (cf r2 objects put has no option for it); it's
# handled by Cache Rules on the custom domain.
#
# Typical use:
#   tools/export_web.sh --publish && CF_DOMAIN=<domain> tools/deploy_web.sh
set -euo pipefail

BUCKET="${BUCKET:-dl-toys-v1-static}"
PREFIX="rhythm"
SRC="build/publish"
cd "$(dirname "$0")/.."

dry=()
case "${1:-}" in
  "") ;;
  --dry-run) dry=(--dry-run) ;;
  -h|--help) sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "Unknown option: $1 (use --dry-run or --help)" >&2; exit 2 ;;
esac

command -v cf >/dev/null || { echo "cf CLI not found." >&2; exit 1; }
[[ -f "$SRC/index.html" && -f "$SRC/index.wasm" && -f "$SRC/index.pck" ]] \
  || { echo "$SRC/ is incomplete; run tools/export_web.sh --publish first." >&2; exit 1; }

content_type() {
  case "$1" in
    *.html) echo text/html ;;
    *.js)   echo text/javascript ;;
    *.wasm) echo application/wasm ;;
    *.pck)  echo application/octet-stream ;;
    *.png)  echo image/png ;;
    *)      return 1 ;;
  esac
}

upload() {
  local file="$1" type
  type="$(content_type "$file")" || { echo "Skipping $file (unknown type)" >&2; return 0; }
  echo "Uploading $file -> $BUCKET/$PREFIX/$file ($type)"
  cf r2 objects put "$PREFIX/$file" --bucket-name "$BUCKET" \
    --file "$SRC/$file" --content-type "$type" -q "${dry[@]}"
}

# Everything except index.html first, then index.html.
for path in "$SRC"/*; do
  file="$(basename "$path")"
  [[ "$file" == index.html ]] && continue
  upload "$file"
done
upload index.html
echo "Upload done."

if [[ -z "${CF_DOMAIN:-}" ]]; then
  echo "CF_DOMAIN not set: purge the cache for /$PREFIX/ yourself."
  exit 0
fi

echo "Purging cache for $CF_DOMAIN/$PREFIX/ ..."
cf cache purge --zone "$CF_DOMAIN" --force "${dry[@]}" \
  --body "{\"prefixes\":[\"$CF_DOMAIN/$PREFIX/\"]}"

[[ ${#dry[@]} -gt 0 ]] && exit 0
echo "Checking https://$CF_DOMAIN/$PREFIX/index.wasm ..."
curl -sI -H "Accept-Encoding: zstd, br, gzip" "https://$CF_DOMAIN/$PREFIX/index.wasm" \
  | grep -i -E '^(HTTP|content-type|content-encoding|cf-cache-status)' || true
