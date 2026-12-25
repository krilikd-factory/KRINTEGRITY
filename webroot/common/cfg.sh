#!/system/bin/sh
# KRINTEGRITY WebUI config endpoint.
# Called by the WebUI to read/write module config toggles through the
# sanctioned cfg_get/cfg_set helpers (never touching .val files directly).
#   cfg.sh get <key> [default]
#   cfg.sh set <key> <value>
MODULE_ROOT="${0%/*}"
MODULE_ROOT="${MODULE_ROOT%/webroot/common}"
export MODULE_ROOT

# shellcheck source=/dev/null
. "$MODULE_ROOT/lib/common.sh" 2>/dev/null || { echo "err: common.sh"; exit 1; }

_cmd="${1:-}"
_key="${2:-}"
_val="${3:-}"

# keys are plain identifiers only
case "$_key" in
  *[!A-Za-z0-9_]* | "") echo "err: bad key"; exit 1 ;;
esac

case "$_cmd" in
  get)
    cfg_get "$_key" "$_val"
    ;;
  set)
    cfg_set "$_key" "$_val" || { echo "err: set"; exit 1; }
    # refresh the WebUI snapshot so the next read reflects the change
    write_webui_state 2>/dev/null || true
    # some toggles feed the dynamic module description
    if [ -f "$MODULE_ROOT/lib/desc.sh" ]; then
      # shellcheck source=/dev/null
      . "$MODULE_ROOT/lib/desc.sh" 2>/dev/null && refresh_module_description 2>/dev/null || true
    fi
    echo "ok"
    ;;
  *)
    echo "usage: cfg.sh get|set <key> [value]"
    exit 1
    ;;
esac
exit 0
