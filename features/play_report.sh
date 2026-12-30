#!/system/bin/sh
# features/play_report.sh — end-of-rite Google Play re-attestation + report.
#
# Owner request: at the very end of the rite (1) report the live Google Play /
# GMS state, and (2) make Play Integrity evaluate the device again.
#
# Re-attest = force-stop GMS/Play + clear their *cache* (DroidGuard). Data is kept:
# accounts, Wallet and the watch pairing live in the GMS data, the settings of the
# Play Store in its own. The Play Store data is cleared only when Google itself
# answered that the attestation is incomplete with the current keybox and
# fingerprint (lib/integrity.sh). Governed by toggle_action_play_reattest
# (default 1); the report is always written. Nothing is cleared on first boot.
: # no `set -e`: always finish and write the report
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/integrity.sh"
detect_keystore_manager

OUT="${SPECTER_PLAY_REPORT:-$MODDIR/../webroot/json/play_report.json}"
GMS=com.google.android.gms
VENDING=com.android.vending

_first_boot=0
[ "${SPECTER_FIRST_BOOT:-0}" = "1" ] && _first_boot=1
[ -f "$SPECTER_DIR/.first_boot_pending" ] && _first_boot=1

_pkg_ver() { dumpsys package "$1" 2>/dev/null | sed -n 's/.*versionName=//p' | head -1 | tr -d '"\\'; }
_pkg_on()  { pm list packages 2>/dev/null | grep -Fq "package:$1"; }

_vending_on=false; _gms_on=false; _vending_ver=""; _gms_ver=""
_pkg_on "$VENDING" && { _vending_on=true; _vending_ver=$(_pkg_ver "$VENDING"); }
_pkg_on "$GMS"     && { _gms_on=true;     _gms_ver=$(_pkg_ver "$GMS"); }

# Which PIF config is live (the owner asked whether a pif.json at /data/adb is
# needed — the module already reads it; report which file is actually in use).
_pif_cfg=none
for _p in /data/adb/pif.json /data/adb/pif.prop "$SPECTER_DIR/pif.prop" "$PIF_DIR/custom.pif.json" "$PIF_DIR/pif.json"; do
  [ -f "$_p" ] && { _pif_cfg="$_p"; break; }
done
unset _p

_reattest=$(cfg_get toggle_action_play_reattest 1)
_did=skipped
if [ "$_reattest" != "0" ] && [ "$_first_boot" = "0" ]; then
  log_i "PLAY" "Re-attest: force-stop GMS/Play, clear their cache"
  for _pid in $(pgrep -f 'droidguard\|com\.google\.android\.gms\b' 2>/dev/null); do kill -9 "$_pid" 2>/dev/null || true; done
  unset _pid
  am force-stop "$GMS" >/dev/null 2>&1 || true
  am force-stop "$VENDING" >/dev/null 2>&1 || true
  if integrity_google_failed && _pkg_on "$VENDING"; then
    log_i "PLAY" "Play Store: Google reported incomplete attestation, clearing the store data"
    pm clear "$VENDING" >/dev/null 2>&1 || true
  fi
  # GMS cache only (DroidGuard), never GMS data.
  for _d in "/data/data/$GMS/cache" "/data/data/$GMS/code_cache" "/data/data/$GMS/app_dg_cache" "/data/data/$GMS/files/dg_cache" \
            "/data/data/$VENDING/cache" "/data/data/$VENDING/code_cache"; do
    [ -d "$_d" ] && rm -rf "$_d" 2>/dev/null || true
  done
  unset _d
  _did=done
  log_i "PLAY" "Re-attest complete, accounts and data kept"
elif [ "$_first_boot" = "1" ]; then
  _did=first_boot_skip
  log_i "PLAY" "First boot — reporting Play/GMS state only (no re-attest clear)"
else
  log_i "PLAY" "Re-attest disabled (toggle_action_play_reattest=0) — reporting state only"
fi

log_u "PLAY" "Play Store: $_vending_on ${_vending_ver:-?} | GMS: $_gms_on ${_gms_ver:-?} | KriPIF cfg: $_pif_cfg | re-attest: $_did"

ensure_dir "$(dirname "$OUT")" 2>/dev/null
cat > "$OUT" <<EOF
{"vending_installed":$_vending_on,"vending_version":"$_vending_ver","gms_installed":$_gms_on,"gms_version":"$_gms_ver","pif_config":"$_pif_cfg","reattest":"$_did","time":"$(date -u +%Y-%m-%dT%H:%M:%SZ)"}
EOF
chmod 644 "$OUT" 2>/dev/null || true
exit 0
