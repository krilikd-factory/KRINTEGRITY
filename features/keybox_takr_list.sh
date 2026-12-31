#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — live TAKR keybox index feed.
# Fetches the OPEN TAKR index (keybox.kowx712.cc/api/keyboxes) and writes the
# freshest VALID entries to webroot/json/keybox_takr.json for the WebUI
# "Свежие keybox" card. The index is reachable without the Cloudflare gate; the
# per-keybox DOWNLOAD is gated, so installing a chosen entry is done through the
# TAKR iframe (features/keybox_import.sh), not from here. This script only lists.
#   keybox_takr_list.sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"
# Route lib logs to stderr so the download capture below cannot swallow a log line.
export SPECTER_LOG_FD=2

TAKR_API="${KEYBOX_REPO_API:-https://keybox.kowx712.cc/api/keyboxes}"
OUT="${SPECTER_KEYBOX_TAKR:-$MODDIR/../webroot/json/keybox_takr.json}"
CACHE="$SPECTER_DIR/cache/keybox_takr.json"
ensure_dir "$(dirname "$OUT")"
ensure_dir "$(dirname "$CACHE")"

log_i "KEYBOX_TAKR" "Refreshing live TAKR keybox index"

_raw=""
if check_network 2>/dev/null; then
  _raw=$(download "$TAKR_API" 2>/dev/null || true)
fi

# Offline or blocked: serve the last good cache, else an honest empty list.
if [ -z "$_raw" ] || ! printf '%s' "$_raw" | grep -q '"keyboxes"'; then
  if [ -s "$CACHE" ]; then
    cp "$CACHE" "$OUT" 2>/dev/null || true
    log_w "KEYBOX_TAKR" "index unreachable — served cached list"
  else
    printf '{"ok":false,"total":0,"entries":[]}\n' > "$OUT"
    log_w "KEYBOX_TAKR" "index unreachable and no cache"
  fi
  exit 0
fi

_total=$(printf '%s' "$_raw" | sed -n 's/.*"total":\([0-9]*\).*/\1/p' | head -1)
[ -n "$_total" ] || _total=0

# Extract each flat entry object (entries contain no nested {} — strongbox uses
# [] — so grep -o '{[^{}]*}' yields exactly one object per line). Keep
# status=valid and display!=false; emit id|root_type|key_format|rkp|strongbox|expiry,
# newest id first.
_rows=$(printf '%s' "$_raw" | grep -o '{[^{}]*}' | while IFS= read -r _o; do
  _st=$(printf '%s' "$_o" | sed -n 's/.*"status":"\([^"]*\)".*/\1/p')
  [ "$_st" = "valid" ] || continue
  case "$_o" in *'"display":false'*) continue ;; esac
  _id=$(printf '%s' "$_o" | sed -n 's/.*"id":\([0-9]*\).*/\1/p')
  [ -n "$_id" ] || continue
  _rt=$(printf '%s' "$_o" | sed -n 's/.*"root_type":"\([^"]*\)".*/\1/p' | tr -cd 'a-zA-Z0-9_-')
  _kf=$(printf '%s' "$_o" | sed -n 's/.*"key_format":"\([^"]*\)".*/\1/p' | tr -cd 'a-zA-Z0-9_,-')
  _rk=false; case "$_o" in *'"is_rkp":true'*) _rk=true ;; esac
  _sb=false; case "$_o" in *'"strongbox"'*) _sb=true ;; esac
  _ex=$(printf '%s' "$_o" | sed -n 's/.*"nearest_expiry":"\([^"]*\)".*/\1/p' | tr -cd '0-9A-Za-z:._-')
  printf '%s|%s|%s|%s|%s|%s\n' "$_id" "$_rt" "$_kf" "$_rk" "$_sb" "$_ex"
done | sort -t'|' -k1,1 -rn | head -5)

_entries=""; _n=0
_oldifs=$IFS; IFS='
'
for _r in $_rows; do
  [ -n "$_r" ] || continue
  _id=${_r%%\|*};      _rest=${_r#*\|}
  _rt=${_rest%%\|*};   _rest=${_rest#*\|}
  _kf=${_rest%%\|*};   _rest=${_rest#*\|}
  _rk=${_rest%%\|*};   _rest=${_rest#*\|}
  _sb=${_rest%%\|*};   _ex=${_rest##*\|}
  [ "$_n" -gt 0 ] && _entries="$_entries,"
  _entries="$_entries{\"id\":$_id,\"root_type\":\"$_rt\",\"key_format\":\"$_kf\",\"is_rkp\":$_rk,\"strongbox\":$_sb,\"expires_at\":\"$_ex\"}"
  _n=$((_n + 1))
done
IFS=$_oldifs

printf '{"ok":true,"total":%s,"entries":[%s]}\n' "$_total" "$_entries" > "$OUT"
cp "$OUT" "$CACHE" 2>/dev/null || true
log_i "KEYBOX_TAKR" "listed $_n valid entries (total $_total)"
