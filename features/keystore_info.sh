#!/system/bin/sh
: # no set -e: always write this producer's JSON, even on a partial failure
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

detect_keystore_manager

INFO_PATH="$MODDIR/../webroot/json/keystore_manager.json"
ensure_dir "$(dirname "$INFO_PATH")"

# Honest runtime state for the WebUI verdict: a seeded keybox + fingerprint +
# a configured engine id do NOT mean the engine is actually attesting. The
# KriKey daemons only come up once the device has been consecrated (the rite
# writes $SPECTER_DIR/.consecrated and starts them; service.sh restores them on
# every later boot). So the Overview must not claim DEVICE/STRONG until the
# device is consecrated AND both daemons are alive.
_ksi_consecrated=false
[ -f "$SPECTER_DIR/.consecrated" ] && _ksi_consecrated=true
_ksi_alive() {               # $1 = pidfile; true only if it names a live pid
  [ -f "$1" ] || return 1
  _ksi_p=$(cat "$1" 2>/dev/null)
  [ -n "$_ksi_p" ] && kill -0 "$_ksi_p" 2>/dev/null
}
_ksi_running=false
if [ "$_ksi_consecrated" = true ] &&
   _ksi_alive "$OMK_RESTART_DIR/keymint-daemon.pid" &&
   _ksi_alive "$OMK_RESTART_DIR/injector-daemon.pid"; then
  _ksi_running=true
fi

cat <<EOF > "$INFO_PATH"
{
  "id": "$KSM",
  "name": "$(_escape_json "$KSM_NAME")",
  "format": "$(_escape_json "$KSM_FORMAT")",
  "dir": "$(_escape_json "$KSM_DIR")",
  "targets": "$(_escape_json "$KSM_TARGETS")",
  "config": "$(_escape_json "$KSM_CONFIG")",
  "perAppModes": $([ "$KSM_PER_APP_MODES" = "1" ] && echo true || echo false),
  "consecrated": $_ksi_consecrated,
  "running": $_ksi_running
}
EOF
unset _ksi_consecrated _ksi_running _ksi_p

log_i "KEYSTORE_INFO" "Active manager: ${KSM_NAME:-none}"
if [ "$KSM" != "none" ]; then
  log_i "KEYSTORE_INFO" "Configuration: format=$KSM_FORMAT; targets=$KSM_TARGETS; config=$KSM_CONFIG"
fi
write_webui_state
exit 0
