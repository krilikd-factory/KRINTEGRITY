#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — keybox catalog browser feed.
# Fetches the keybox catalog (same source keybox.sh uses) and writes a compact
# snapshot to webroot/json/keybox_catalog.json for the WebUI "Keybox storage"
# list. Selecting an entry is done by the WebUI writing keybox_select_source /
# keybox_select_version and running keybox.sh — this script only lists.
#   keybox_catalog.sh [--fresh]
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

for _kc_arg in "$@"; do
  [ "$_kc_arg" = "--fresh" ] && export KEYBOX_CATALOG_TTL=0
done
unset _kc_arg

OUT="${SPECTER_KEYBOX_CATALOG:-$MODDIR/../webroot/json/keybox_catalog.json}"
ensure_dir "$(dirname "$OUT")"

log_i "KEYBOX_CATALOG" "Refreshing keybox catalog list"

_cur_src=$(cat "$CONFIG_DIR/val/keybox_select_source.val" 2>/dev/null || echo "")
_cur_ver=$(cat "$CONFIG_DIR/val/keybox_select_version.val" 2>/dev/null || echo "")

_cat=""
if check_network 2>/dev/null; then
  _cat=$(keybox_catalog 2>/dev/null || true)
else
  # offline: still serve the last cached catalog if present
  _cc="$SPECTER_DIR/cache/keybox_catalog.json"
  [ -s "$_cc" ] && grep -q '"entries"' "$_cc" 2>/dev/null && _cat=$(cat "$_cc")
  unset _cc
fi

# Escape the current selection values for JSON (plain tokens, but be safe).
_j_src=$(printf '%s' "$_cur_src" | sed 's/\\/\\\\/g; s/"/\\"/g')
_j_ver=$(printf '%s' "$_cur_ver" | sed 's/\\/\\\\/g; s/"/\\"/g')

# The catalog is already valid JSON ({"entries":[...]}). Embed it verbatim under
# "catalog" instead of re-parsing entries in shell — the WebUI reads
# catalog.entries. This keeps nested fields, dates and arrays intact.
if [ -n "$_cat" ] && printf '%s' "$_cat" | grep -q '"entries"'; then
  printf '{"ok":true,"current":{"source":"%s","version":"%s"},"catalog":%s}\n' \
    "$_j_src" "$_j_ver" "$_cat" > "$OUT"
  log_i "KEYBOX_CATALOG" "Catalog written ($(grep -o '"source"' "$OUT" | wc -l | tr -d ' ') entries)"
  echo "ok"
  exit 0
fi

printf '{"ok":false,"current":{"source":"%s","version":"%s"},"entries":[]}\n' "$_j_src" "$_j_ver" > "$OUT"
log_w "KEYBOX_CATALOG" "Catalog unavailable"
echo "empty"
exit 0
