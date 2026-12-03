#!/usr/bin/env bash
# Uploads the publish build (build/publish/, made by tools/export_web.sh
# --publish) to the R2 bucket under rhythm/, using the Cloudflare `cf` CLI.
#
#   tools/deploy_web.sh [--dry-run]
#
# Environment:
#   CF_DOMAIN  custom domain the bucket is served from (default:
#              static.dl-toys.com). The cache for <domain>/rhythm/ is purged
#              after the upload and index.wasm's content type / compression is
#              checked. Set it empty (CF_DOMAIN=) to skip both.
#   CF_ZONE    zone the domain belongs to (default: its last two labels,
#              e.g. dl-toys.com)
#   BUCKET     R2 bucket (default: dl-toys-v1-static)
#
# index.html is uploaded last, so it never points at files that aren't there.
# Cache-Control isn't set here (cf r2 objects put has no option for it); it's
# handled by Cache Rules on the custom domain.
#
# Typical use:
#   tools/export_web.sh --publish && tools/deploy_web.sh
set -euo pipefail

BUCKET="${BUCKET:-dl-toys-v1-static}"
PREFIX="rhythm"
CF_DOMAIN="${CF_DOMAIN-static.dl-toys.com}"
SRC="build/publish"
cd "$(dirname "$0")/.."

dry=()
case "${1:-}" in
  "") ;;
  --dry-run) dry=(--dry-run) ;;
  -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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

zone="${CF_ZONE:-$(echo "$CF_DOMAIN" | awk -F. '{print $(NF-1)"."$NF}')}"
echo "Purging cache for $CF_DOMAIN/$PREFIX/ (zone $zone) ..."
cf cache purge --zone "$zone" --force "${dry[@]}" \
  --body "{\"prefixes\":[\"$CF_DOMAIN/$PREFIX/\"]}"

[[ ${#dry[@]} -gt 0 ]] && exit 0
echo "Checking https://$CF_DOMAIN/$PREFIX/index.wasm ..."
curl -sI -H "Accept-Encoding: zstd, br, gzip" "https://$CF_DOMAIN/$PREFIX/index.wasm" \
  | grep -i -E '^(HTTP|content-type|content-encoding|cf-cache-status)' || true
