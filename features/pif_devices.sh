#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — PIF Pixel device picker feed + apply.
#   pif_devices.sh list [--fresh]  -> webroot/json/pif_devices.json (live Pixel list)
#   pif_devices.sh set <product>   -> pin a Pixel and generate ITS valid fingerprint
#   pif_devices.sh set auto|none   -> clear the pin (random Pixel on next update)
#
# The device list is the LIVE Google Pixel Beta roster harvested by autopif4.sh
# (PIF_LIST_ONLY=1), so newer Pixels appear automatically and every entry is a
# product autopif4 can actually fetch a current, valid Canary fingerprint for —
# nothing is hard-coded or fabricated.
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"
. "$MODDIR/../lib/pif_preferred.sh"

: "${PIF_DIR:=$MODULES_BASE/$(pif_module_id)}"
OUT="${SPECTER_PIF_DEVICES:-$MODDIR/../webroot/json/pif_devices.json}"

_json_escape() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

_cmd="${1:-list}"

case "$_cmd" in
  list)
    ensure_dir "$(dirname "$OUT")"
    _fresh=0
    for _a in "$@"; do [ "$_a" = "--fresh" ] && _fresh=1; done
    unset _a
    _cache="$SPECTER_DIR/cache/pif_devices.list"
    _ttl="${PIF_DEVICES_TTL:-86400}"
    _pin=$(cfg_get pif_device '' 2>/dev/null)

    _lines=""
    if [ "$_fresh" = 0 ] && [ -s "$_cache" ]; then
      _age=$(( $(date +%s) - $(stat -c %Y "$_cache" 2>/dev/null || echo 0) ))
      [ "$_age" -ge 0 ] && [ "$_age" -lt "$_ttl" ] && _lines=$(cat "$_cache")
    fi
    if [ -z "$_lines" ]; then
      if [ -f "$PIF_DIR/autopif4.sh" ] && check_network 2>/dev/null; then
        log_i "PIF_DEVICES" "Harvesting live Pixel Beta list"
        _lines=$(PIF_LIST_ONLY=1 sh "$PIF_DIR/autopif4.sh" 2>/dev/null | grep '|' || true)
        if [ -n "$_lines" ]; then
          ensure_dir "$SPECTER_DIR/cache"
          printf '%s\n' "$_lines" > "$_cache"
        fi
      else
        log_w "PIF_DEVICES" "No network or autopif4 missing"
      fi
    fi

    if [ -z "$_lines" ]; then
      printf '{"ok":false,"pinned":"%s","devices":[]}\n' "$(_json_escape "$_pin")" > "$OUT"
      echo "empty"
      exit 0
    fi

    {
      printf '{"ok":true,"pinned":"%s","devices":[' "$(_json_escape "$_pin")"
      _first=1
      printf '%s\n' "$_lines" | while IFS='|' read -r _m _p; do
        [ -n "$_p" ] || continue
        case "$_p" in *[!A-Za-z0-9_]*) continue ;; esac
        [ "$_first" = 1 ] || printf ','
        printf '{"model":"%s","product":"%s"}' "$(_json_escape "$_m")" "$(_json_escape "$_p")"
        _first=0
      done
      printf ']}\n'
    } > "$OUT"
    log_i "PIF_DEVICES" "Wrote device list"
    echo "ok"
    ;;
  set)
    _product="${2:-}"
    case "$_product" in
      ""|auto|none)
        cfg_set pif_device "" 2>/dev/null || true
        cfg_set pif_device_model "" 2>/dev/null || true
        log_i "PIF_DEVICES" "Device pin cleared (auto)"
        echo "cleared"
        exit 0
        ;;
      *[!A-Za-z0-9_]*)
        log_e "PIF_DEVICES" "Invalid product id: $_product"
        echo "err"
        exit 1
        ;;
    esac
    cfg_set pif_device "$_product" 2>/dev/null || true
    # Persist the product's model (real Google data from the live Pixel list) so
    # pif.sh can hand MODEL to autopif4 — empty otherwise for a pre-set PRODUCT.
    _pd_model=""
    _pd_cache="$SPECTER_DIR/cache/pif_devices.list"
    [ -s "$_pd_cache" ] && _pd_model=$(awk -F'|' -v p="$_product" '$2==p{print $1; exit}' "$_pd_cache" 2>/dev/null)
    cfg_set pif_device_model "$_pd_model" 2>/dev/null || true
    unset _pd_cache _pd_model
    log_i "PIF_DEVICES" "Pinned Pixel product: $_product"
    # Apply now through the normal PIF pipeline (it honours the pin).
    sh "$MODDIR/pif.sh" 2>&1 || { echo "err"; exit 1; }
    echo "ok"
    ;;
  *)
    echo "usage: pif_devices.sh list|set <product>"
    exit 1
    ;;
esac
exit 0
