#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

log_i "FIRST_BOOT" "Starting first-boot setup"

ensure_dir "$BACKUP_DIR"

detect_keystore_manager

log_i "FIRST_BOOT" "Backing up existing $KSM_NAME files"

if [ -f "$KSM_KEYBOX" ]; then
  cp "$KSM_KEYBOX" "$BACKUP_DIR/keybox.xml.bak"
  log_d "FIRST_BOOT" "Backed up $KSM_KEYBOX"
fi

case "$KSM_FORMAT" in
  ini)
    if [ -f "$KSM_CONFIG" ]; then
      cp "$KSM_CONFIG" "$BACKUP_DIR/config.ini.bak"
      log_d "FIRST_BOOT" "Backed up config.ini"
    fi
    ;;
  toml|json)
    ksm_read_targets > "$BACKUP_DIR/targets.list.bak" 2>/dev/null
    _fbs_patch=$(sh "$MODDIR/security_patch.sh" --get 2>/dev/null) || _fbs_patch=""
    [ -n "$_fbs_patch" ] && printf '%s\n' "$_fbs_patch" > "$BACKUP_DIR/security_patch.value.bak"
    unset _fbs_patch
    if [ "$KSM_FORMAT" = "json" ] && [ -f "$KSM_TARGETS" ]; then
      cp "$KSM_TARGETS" "$BACKUP_DIR/teesim_config.json.bak"
      log_d "FIRST_BOOT" "Backed up $KSM_TARGETS"
    fi
    ;;
  *)
    if [ -f "$KSM_TARGETS" ]; then
      cp "$KSM_TARGETS" "$BACKUP_DIR/target.txt.bak"
      log_d "FIRST_BOOT" "Backed up $KSM_TARGETS"
    fi
    if [ -f "$KSM_CONFIG" ]; then
      cp "$KSM_CONFIG" "$BACKUP_DIR/security_patch.txt.bak"
      log_d "FIRST_BOOT" "Backed up $KSM_CONFIG"
    fi
    ;;
esac

# Consecration is MANUAL (owner request): the full integrity rite is NOT run
# automatically on boot. The device comes up with the keystore engine and the
# boot-state props only; the rite (targets · keybox · fingerprint · patch, and the
# one-time Play re-cert) runs ONLY when the user taps "Освятить устройство" in the
# WebUI, or the Action button on the module card — both execute action.sh. So
# first-boot setup just preserves the existing config above and leaves a hint.
: > "$SPECTER_DIR/.awaiting_consecration" 2>/dev/null || true

log_i "FIRST_BOOT" "First-boot setup complete — consecration is manual (tap \"Освятить устройство\")"
exit 0
