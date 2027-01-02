#!/system/bin/sh
# No `set -e`: boot must always run to completion and write the WebUI state, even
# when one step fails. Every step below already logs/handles its own errors; a
# stray non-zero must never abort before the keystore engine starts and the
# device/state snapshot is written (that is what left the WebUI empty).
MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"
export ROOT_SOL

# Move state off the legacy /data/adb/specter name before anything reads it
# (safety net in case post-fs-data.sh did not run this boot).
. "$MODDIR/lib/migrate_data.sh" 2>/dev/null && migrate_data_dir 2>/dev/null || true

# Remove first-boot token immediately on EVERY boot so it never
# persists if we crash/hang before the first-boot block
_specter_first_boot=0
[ -f "$SPECTER_DIR/.first_boot_pending" ] && { _specter_first_boot=1; rm -f "$SPECTER_DIR/.first_boot_pending"; }

BOOT_LOG="$SPECTER_DIR/log/boot.log"
mkdir -p "$SPECTER_DIR/log" 2>/dev/null || true
log_rotate "$BOOT_LOG"
exec >>"$BOOT_LOG" 2>&1

log_i "SERVICE" "Running KRINTEGRITY boot tasks"

# Migrate legacy .val files to val/ subdirectory
if [ -d "$CONFIG_DIR" ] && [ ! -d "$CONFIG_DIR/val" ] && ls "$CONFIG_DIR"/*.val >/dev/null 2>&1; then
  mkdir -p "$CONFIG_DIR/val"
  for _f in "$CONFIG_DIR"/*.val; do
    [ -f "$_f" ] || continue
    mv "$_f" "$CONFIG_DIR/val/"
  done
  unset _f
fi

# Migrate renamed config keys (old_name → new_name)
for _pair in rom_fingerprint_hexpatch:toggle_rom_fingerprint_names \
             spoof_build_props:toggle_rom_fingerprint_build_type \
             action_gms_force_stop:toggle_action_gms_force_stop \
             action_gms_clear_data:toggle_action_gms_clear_data \
             toggle_crom_props:toggle_custom_rom_props \
             kb_custom_type:keybox_custom_type \
             kb_custom_value:keybox_custom_value \
             kb_provider:keybox_provider \
             kb_private:keybox_private; do
  _old="${_pair%%:*}"
  _new="${_pair#*:}"
  if [ -f "$CONFIG_DIR/val/$_old.val" ] && [ ! -f "$CONFIG_DIR/val/$_new.val" ]; then
    mv "$CONFIG_DIR/val/$_old.val" "$CONFIG_DIR/val/$_new.val"
    log_i "SERVICE" "Migrated $_old → $_new"
  fi
done
unset _pair _old _new

_apply_toggle_defaults

for _bf in adb_disabler rom_fingerprint pif_props crom_props; do
  case "$_bf" in *[!a-zA-Z0-9_-]*) log_w "SERVICE" "Skipping invalid feature: $_bf"; continue ;; esac
  _bf_default=1
  case "$_bf" in adb_disabler|rom_fingerprint) _bf_default=0 ;; esac
  _feature_should_run "$_bf" $_bf_default || { log_d "SERVICE" "Skipping $_bf (disabled by config)"; continue; }
  sh "$MODDIR/features/$_bf.sh" >"$SPECTER_DIR/log/boot_${_bf}.log" 2>&1 || log_e "SERVICE" "$_bf failed (exit $?)"
done
unset _bf _bf_default

[ "$(cfg_get toggle_prop_handler 1)" != "0" ] && sh "$MODDIR/features/boot_state_props.sh" >"$SPECTER_DIR/log/boot_state_props.log" 2>&1 || true

# post-fs-data normally freezes the engine for this boot. Keep a safe fallback
# for root solutions that skip that stage; this still runs only in the boot path.
[ -f "$KSM_ACTIVE_FILE" ] || ksm_boot_select || log_w "SERVICE" "keystore engine selection was incomplete"

# KriPIF must not serve its own keystore provider — the active engine
# owns attestation. Force spoofProvider to the configured value (default 0) so a
# migrated/old config with spoofProvider=1 cannot override the engine's chain.
pif_enforce_provider >/dev/null 2>&1 || true
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" >/dev/null 2>&1 ||
  log_w "SERVICE" "OMK fingerprint profile is not synchronized"

# Before keystore_info / first_boot (refresh_module_description enforces again later).
ksm_enforce_singleton >/dev/null || true

# --- Start exactly one vendored KeyMint engine -------------------------------
# KriKey/CMK is the default and starts two early daemons. TEESimulator-RS is the
# explicit alternative and its canonical starter waits for boot_completed before
# launching supervisor -> daemon -> app_process. Both are pid/liveness guarded.
# The single root Zygisk slot still belongs to OMK's unified payload for PIF,
# Soter/EngineerMode and the StrongBox PackageManager feature mask even when the
# alternative KeyMint engine is selected. Thus engine choice does not remove the
# OMK family payload or prove that an OMK-family detector label will disappear.
# Consecration gate (owner's choice): on a fresh install the keystore daemons do
# NOT auto-start — the device stays at base attestation until the user runs the
# rite ("Освятить" / Action card), which writes $SPECTER_DIR/.consecrated and
# brings the engine up. Once consecrated, every later boot restores DEVICE/STRONG
# by itself (features/engine_start.sh is the single pid-guarded starter), so
# banking / Wallet keep working across reboots.
if [ -f "$SPECTER_DIR/.consecrated" ]; then
  rm -f "$SPECTER_DIR/engine_restarts"
  sh "$MODDIR/features/engine_start.sh" >/dev/null 2>&1 || log_w "SERVICE" "keystore engine start failed"
else
  log_i "SERVICE" "Not consecrated yet — keystore engine idle until the rite (tap «Освятить»)"
fi

# Heal resetprop tombstones ("empty leaves") in the system_prop area left by
# early-boot property churn (ROM / engine), so Duck "Custom ROM"/"System
# Properties" and Honeypot D3 prop_area_integrity see no resetprop signature.
# Backgrounded: it waits for boot_completed, then rebuilds ONLY if abnormal.
sh "$MODDIR/features/prop_heal.sh" >/dev/null 2>&1 &

# Produce device info (android/kernel/root/patch/version) on EVERY boot so the
# WebUI shows live data immediately — not only after a ritual. Without this,
# info.json never exists on a normal boot and the UI falls back to "?"/v1.0.0.
run_device_info "$MODDIR" || log_w "SERVICE" "device-info generation failed"
sh "$MODDIR/features/keystore_info.sh" >"$SPECTER_DIR/log/keystore_info.log" 2>&1 || true
sh "$MODDIR/features/modules_state.sh" >/dev/null 2>&1 || true
write_webui_state
# Keep the setup page's cache warm; the page renders it before refreshing.
if command -v setsid >/dev/null 2>&1; then
  setsid sh "$MODDIR/features/setup_info.sh" >/dev/null 2>&1 &
else
  sh "$MODDIR/features/setup_info.sh" >/dev/null 2>&1 &
fi

log_i "SERVICE" "Boot-time features done"

ensure_dir "$SPECTER_DIR/backup" 2>/dev/null || true
if [ "$_specter_first_boot" = "1" ]; then
  log_i "SERVICE" "First-boot setup pending, running..."
  SPECTER_FIRST_BOOT=1 sh "$MODDIR/features/first_boot_setup.sh" >"$SPECTER_DIR/log/first_boot_setup.log" 2>&1 || log_e "SERVICE" "First-boot setup failed"
  log_i "SERVICE" "First-boot setup complete"
fi

. "$MODDIR/lib/desc.sh"
refresh_module_description

[ "$(cfg_get toggle_scheduler 1)" != "0" ] && {
  sh "$MODDIR/lib/scheduler.sh" >"$SPECTER_DIR/log/scheduler.log" 2>&1 &
  log_i "SERVICE" "Scheduler launched (PID $!)"
}

log_i "SERVICE" "KRINTEGRITY boot tasks complete"
