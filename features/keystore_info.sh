#!/system/bin/sh
: # no set -e: always write this producer's JSON, even on a partial failure
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"
. "$MODDIR/../lib/integrity.sh"

detect_keystore_manager

INFO_PATH="$MODDIR/../webroot/json/keystore_manager.json"
ensure_dir "$(dirname "$INFO_PATH")"

# A selected backend is not necessarily the running one: WebUI changes remain
# pending until ksm_boot_select() freezes them at the next boot. Runtime state
# comes from the engine-neutral process check, never from the presence of files.
_ksi_consecrated=false
[ -f "$SPECTER_DIR/.consecrated" ] && _ksi_consecrated=true
_ksi_state=stopped
[ "$_ksi_consecrated" = true ] && _ksi_state=$(integrity_engine_state)
_ksi_running=false
[ "$_ksi_state" = running ] && _ksi_running=true
_ksi_requested=$KSM_REQUESTED
[ "$_ksi_requested" = trickystore ] && _ksi_requested=tee
_ksi_requested_name="KriKey/CMK"
[ "$_ksi_requested" = tee ] && _ksi_requested_name="TEESimulator-RS"
_ksi_pending=false
[ "$KSM_PENDING" = 1 ] && _ksi_pending=true

cat <<EOF > "$INFO_PATH"
{
  "id": "$KSM",
  "name": "$(_escape_json "$KSM_NAME")",
  "requested": "$(_escape_json "$_ksi_requested")",
  "requestedName": "$(_escape_json "$_ksi_requested_name")",
  "pending": $_ksi_pending,
  "engineState": "$_ksi_state",
  "format": "$(_escape_json "$KSM_FORMAT")",
  "dir": "$(_escape_json "$KSM_DIR")",
  "targets": "$(_escape_json "$KSM_TARGETS")",
  "config": "$(_escape_json "$KSM_CONFIG")",
  "perAppModes": $([ "$KSM_PER_APP_MODES" = "1" ] && echo true || echo false),
  "consecrated": $_ksi_consecrated,
  "running": $_ksi_running
}
EOF
unset _ksi_consecrated _ksi_running _ksi_state _ksi_requested _ksi_requested_name _ksi_pending

log_i "KEYSTORE_INFO" "Active manager: ${KSM_NAME:-none}"
if [ "$KSM" != "none" ]; then
  log_i "KEYSTORE_INFO" "Configuration: format=$KSM_FORMAT; targets=$KSM_TARGETS; config=$KSM_CONFIG"
fi
write_webui_state
exit 0
