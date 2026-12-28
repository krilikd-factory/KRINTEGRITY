#!/system/bin/sh
# No `set -e`: the pipeline must always reach write_webui_state (below) so the
# WebUI snapshot is refreshed even when a feature step fails. Every step handles
# its own errors (|| true / || log_*); a stray non-zero inside the piped {…}
# block must not silently skip the state write while the action still reports 0.
MODDIR=${0%/*}

# shellcheck disable=SC3040
case "$(readlink /proc/$$/exe 2>/dev/null)" in *busybox) set +o standalone; unset ASH_STANDALONE ;; esac

. "$MODDIR/lib/common.sh"

ACTION_LOG="$SPECTER_DIR/log/action.log"
ensure_dir "$SPECTER_DIR/log" 2>/dev/null
log_rotate "$ACTION_LOG"

_pif_validate_fingerprint() {
  for _f in "$SPECTER_DIR/pif.prop" "$PIF_DIR/custom.pif.prop" /data/adb/pif.prop "$PIF_DIR/pif.prop" "$PIF_DIR/custom.pif.json" "$PIF_DIR/pif.json"; do
    [ -f "$_f" ] || continue
    _fp=""
    case "$_f" in
      *.json) _fp=$(grep -o '"FINGERPRINT"[[:space:]]*:[[:space:]]*"[^"]*"' "$_f" 2>/dev/null | head -1 | sed 's/.*"FINGERPRINT"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/') ;;
      *) _fp=$(sed -n 's/^FINGERPRINT=//p' "$_f" 2>/dev/null | head -1) ;;
    esac
    [ -z "$_fp" ] && continue
    case "$_fp" in *google*/*release-keys*) unset _f _fp; return 0 ;; esac
  done
  unset _f _fp; return 1
}

_first_boot=0
[ "$SPECTER_FIRST_BOOT" = "1" ] && _first_boot=1
[ -f "$SPECTER_DIR/.first_boot_pending" ] && _first_boot=1
_force_target=$(cfg_get toggle_action_force_target 0)
_force_hma=$(cfg_get toggle_action_force_hma 0)
_force_keybox=$(cfg_get toggle_action_force_keybox 0)

# The action is intentionally non-interactive. Volume-key prompts blocked the
# WebUI for 10/7 seconds; setup choices live in the WebUI settings instead.
{
  log_i "ACTION" "Running full integrity pipeline"

  # Consecration: running this rite is how the owner consecrates the device. Mark
  # it consecrated and bring the keystore engine (KriKey daemons) up NOW, so the
  # keybox step below can reload it and so service.sh auto-restores DEVICE/STRONG
  # on every later boot. On a fresh install the engine stays idle until this runs.
  : > "$SPECTER_DIR/.consecrated" 2>/dev/null || true
  rm -f "$SPECTER_DIR/.awaiting_consecration" 2>/dev/null || true
  log_u "ACTION" ""
  log_u "ACTION" "-> Keystore engine (KriKey):"
  sh "$MODDIR/features/engine_start.sh" || log_w "ACTION" "keystore engine start skipped/failed"

  if _feature_should_run "target"; then
    log_u "ACTION" ""
    log_u "ACTION" "-> App Targeting:"
    if [ "$_first_boot" = "1" ] || [ "$_force_target" = "1" ] || [ "$(cfg_get toggle_auto_target 1)" != "1" ]; then
      sh "$MODDIR/features/target.sh" --merge || true
    else
      log_i "ACTION" "Auto-targeting is enabled, skipping target generation"
    fi
  fi

  _feature_should_run "security_patch" && {
    log_u "ACTION" ""
    log_u "ACTION" "-> Security Patch:"
    SPECTER_FIRST_BOOT=$_first_boot sh "$MODDIR/features/security_patch.sh" || true
  }

  _feature_should_run "keybox" && {
    log_u "ACTION" ""
    log_u "ACTION" "-> Keybox:"
    if [ "$_force_keybox" = "1" ]; then
      log_i "ACTION" "Always install keybox enabled, bypassing healthy check"
      sh "$MODDIR/features/keybox.sh" || true
    else
      sh "$MODDIR/features/keybox.sh" --if-needed || true
    fi
  }

  # StrongBox feature mask (owner toggle; default off -> no change). TEE-only
  # when on, to drop the duplicate/absent StrongBox intermediate a single reused
  # keybox produces. Runs after the engine + keybox so config.toml is present.
  log_u "ACTION" ""
  log_u "ACTION" "-> StrongBox level:"
  sh "$MODDIR/features/strongbox_mask.sh" || log_w "ACTION" "StrongBox mask step skipped/failed"

  if _feature_should_run "pif"; then
    log_u "ACTION" ""
    log_u "ACTION" "-> KriPIF:"
    _pif_name=$(_pif_prop) || _pif_name=""
    if [ -z "$_pif_name" ]; then
      if [ "$_first_boot" = "1" ]; then
        log_i "ACTION" "KriPIF not found, first boot suppress"
      else
        log_w "ACTION" "KriPIF not installed, skipping fingerprint update"
      fi
      _pif_skip=1
    elif [ "$_first_boot" = "1" ]; then
      log_u "ACTION" ""
      log_u "ACTION" "KriPIF found, first boot - checking existing fingerprint validity"
      if _pif_validate_fingerprint; then
        log_i "ACTION" "Existing fingerprint valid, skipping fetch"
      else
        log_i "ACTION" "Fingerprint invalid or missing, fetching new"
        sh "$MODDIR/features/pif.sh" || true
      fi
      _pif_skip=1
    fi
    unset _pif_name
    if [ -z "$_pif_skip" ] && [ -f "$MODDIR/features/pif.sh" ]; then
      _pif_rc=0
      sh "$MODDIR/features/pif.sh" || _pif_rc=$?
      [ "$_pif_rc" -ne 0 ] && log_w "ACTION" "KriPIF step failed (rc=$_pif_rc) - device profile may be unchanged"
      unset _pif_rc
    fi
  fi
  _feature_should_run "gms" && {
    log_u "ACTION" ""
    log_u "ACTION" "-> GMS:"
    if [ "$_first_boot" = "1" ]; then
      log_i "ACTION" "First boot, skipping GMS restart"
    else
      sh "$MODDIR/features/gms.sh" || true
    fi
  }
  if _feature_should_run "hma" 0; then
    log_u "ACTION" ""
    log_u "ACTION" "-> HMA-OSS Config:"
    _hma_config_ok=0
    for _hma_config in "$HMAOSS_BASE"/hide_my_applist*/config.json; do
      [ -s "$_hma_config" ] && { _hma_config_ok=1; break; }
    done
    if [ "$_first_boot" = "1" ] || [ "$_force_hma" = "1" ] || [ "$_hma_config_ok" != "1" ] || [ "$(cfg_get toggle_auto_hma 0)" != "1" ]; then
      [ "$_hma_config_ok" != "1" ] && log_w "ACTION" "HMA config missing, regenerating"
      sh "$MODDIR/features/hma.sh" || true
      log_u "ACTION" "HMA-OSS configuration complete"
    else
      log_i "ACTION" "Auto-HMA is enabled, skipping HMA generation"
    fi
    unset _hma_config _hma_config_ok
  fi
  unset _force_target _force_hma _force_keybox

  run_device_info "$MODDIR" || log_w "ACTION" "device-info generation failed"
  sh "$MODDIR/features/keybox_info.sh" --if-needed >/dev/null 2>&1 || true
  sh "$MODDIR/features/keystore_info.sh" >/dev/null 2>&1 || true
  sh "$MODDIR/features/modules_state.sh" >/dev/null 2>&1 || true

  # STRONG readiness summary (verdict computed by keybox_info.sh above)
  _ki="$MODDIR/webroot/json/keybox_info.json"
  if [ -f "$_ki" ]; then
    _sr=$(sed -n 's/.*"strong_ready"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' "$_ki" | head -1)
    _rsn=$(sed -n 's/.*"strong_reason"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$_ki" | head -1)
    _exp=$(sed -n 's/.*"expires_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$_ki" | head -1)
    _soon=$(sed -n 's/.*"expires_soon"[[:space:]]*:[[:space:]]*\(true\|false\).*/\1/p' "$_ki" | head -1)
    log_u "ACTION" ""
    if [ "$_sr" = "true" ]; then
      log_i "ACTION" "STRONG readiness: READY - ${_rsn:-valid keybox}"
    else
      log_w "ACTION" "STRONG readiness: NOT READY - ${_rsn:-add a valid keybox}"
    fi
    [ "$_soon" = "true" ] && [ -n "$_exp" ] && log_w "ACTION" "Keybox expires soon: $_exp"
    unset _sr _rsn _exp _soon
  fi
  unset _ki

  # Google Play re-attestation + report (owner request): the final rite step
  # reports the live Play/GMS state and, off first boot, force-stops GMS/Play and
  # clears Play Store data so the next Play open re-runs the integrity check and
  # asks to sign in again — the visible proof the fix took. Governed by
  # toggle_action_play_reattest (default 1); account + Wear pairing are preserved.
  if _feature_should_run "play_report" 1; then
    log_u "ACTION" ""
    log_u "ACTION" "-> Google Play:"
    SPECTER_FIRST_BOOT=$_first_boot sh "$MODDIR/features/play_report.sh" || log_w "ACTION" "Play report failed"
  fi

  # One-time only, on the FIRST consecration rite: fully clear Play services so it
  # drops the stale "not certified" verdict and re-attests on the new chain (makes
  # Wallet show "phone meets security standards"). Marker-gated inside the script —
  # it fires exactly once, ever; every later rite skips it and the cache-only
  # refresh above is all that runs. Signs Google accounts out that one time.
  if _feature_should_run "firstboot_gms_clear" 1; then
    # Gate the one-time full clear (it signs Google accounts out) on a valid
    # device fingerprint actually being present. If the PIF step wrote no usable
    # profile, a full GMS wipe only signs the user out and leaves Play with an
    # empty verdict — every check red, nothing new to attest (the reported
    # "pinned device + Освятить -> всё красное" state). Skip it; the marker stays
    # unset so a later rite runs it once a real fingerprint is in place.
    if _pif_validate_fingerprint; then
      sh "$MODDIR/features/gms_firstclear.sh" || log_w "ACTION" "one-time Play re-cert skipped"
    else
      log_w "ACTION" "One-time Play re-cert deferred: no valid device fingerprint yet (not signing Google out for nothing)"
    fi
  fi

  write_webui_state
  # Build the setup snapshot in a detached background process; the WebUI
  # serves the previous copy immediately and replaces it when this finishes.
  if command -v setsid >/dev/null 2>&1; then
    setsid sh "$MODDIR/features/setup_info.sh" >/dev/null 2>&1 &
  else
    sh "$MODDIR/features/setup_info.sh" >/dev/null 2>&1 &
  fi

  [ -f "$MODDIR/module.prop.bak" ] && cp "$MODDIR/module.prop.bak" "$MODDIR/module.prop"
  . "$MODDIR/lib/desc.sh"
  refresh_module_description

  log_u "ACTION" ""
  log_i "ACTION" "Full integrity pipeline completed"
} 2>&1 | sh "$MODDIR/lib/rite_present.sh" | tee -a "$ACTION_LOG"

if [ "$_first_boot" = "0" ]; then
  printf '{"script":"action.sh","output":"Full integrity pipeline completed","time":"%s","code":0}\n' "$(date -u +%Y-%m-%dT%H:%M:%S.000Z)" >> "$SPECTER_DIR/log/history.jsonl"
fi

# Железный фикс — одна чистая перезагрузка ТОЛЬКО после первого освящения.
# Холодная загрузка заново прогоняет инъекцию keystore2 с нуля, закрепляя
# DEVICE/STRONG до первых запросов приложений. Маркер .hw_reboot_done делает
# это однократным навсегда; .consecrated выставляется в начале пайплайна при
# первом ритуале (переживает сабшелл пайпа — это запись на ФС, не переменная).
# RITE_HW_REBOOT=1 печатается в stdout, чтобы WebUI показал тост и подстраховал.
if [ -f "$SPECTER_DIR/.consecrated" ] && [ ! -f "$SPECTER_DIR/.hw_reboot_done" ]; then
  : > "$SPECTER_DIR/.hw_reboot_done" 2>/dev/null || true
  echo "RITE_HW_REBOOT=1"
  echo "Печать наложена — устройство перезагрузится через 5 секунд для железного фикса"
  _kri_reb='sleep 5; sync; svc power reboot 2>/dev/null || /system/bin/reboot 2>/dev/null || reboot 2>/dev/null'
  if command -v setsid >/dev/null 2>&1; then
    setsid sh -c "$_kri_reb" >/dev/null 2>&1 &
  else
    nohup sh -c "$_kri_reb" >/dev/null 2>&1 &
  fi
fi

echo "Action has ended, please exit"
exit 0
