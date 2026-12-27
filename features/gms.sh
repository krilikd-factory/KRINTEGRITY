#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

# --- SAFE manual refresh (WebUI "Обновить Play/GMS") -------------------------
# Force-stop GMS + Play and clear ONLY their cache/code_cache so Play Integrity
# re-attests on next launch. It NEVER runs `pm clear`: that wipes app data and
# would sign the device out of Google and unpair Wear OS (Galaxy Watch). Runs
# regardless of the automation toggles — it is an explicit user action.
if [ "${1:-}" = "--refresh" ]; then
  log_i "GMS" "Safe refresh: force-stop GMS/Play + cache-only clear (no pm clear)"
  _gr_pkgs=$(pm list packages 2>/dev/null) || _gr_pkgs=""
  for _gr_pid in $(pgrep -f 'droidguard\|com\.google\.android\.gms\b' 2>/dev/null); do
    kill -9 "$_gr_pid" 2>/dev/null || true
  done
  unset _gr_pid
  for _gr_pkg in com.google.android.gms com.google.android.gms.unstable com.android.vending; do
    echo "$_gr_pkgs" | grep -Fq "package:$_gr_pkg" || continue
    am force-stop "$_gr_pkg" >/dev/null 2>&1 || true
    log_i "GMS" "Force-stopped $_gr_pkg"
  done
  unset _gr_pkg
  # cache-only: accounts/login/Wear pairing live in the data dir, never touched.
  for _gr_dir in \
    /data/data/com.google.android.gms/cache /data/data/com.google.android.gms/code_cache \
    /data/data/com.android.vending/cache /data/data/com.android.vending/code_cache; do
    [ -d "$_gr_dir" ] && rm -rf "$_gr_dir" 2>/dev/null || true
  done
  unset _gr_dir _gr_pkgs
  log_i "GMS" "Safe refresh complete"
  exit 0
fi

[ "$(cfg_get toggle_action_gms 1)" = "0" ] && exit 0

_force_stop=$(cfg_get toggle_action_gms_force_stop 1)
_clear_data=$(cfg_get toggle_action_gms_clear_data 0)

[ "$_force_stop$_clear_data" = "00" ] && exit 0

log_i "GMS" "Starting GMS management"

_installed_pkgs=$(pm list packages 2>/dev/null) || log_w "GMS" "Failed to list installed packages"
_count=0

if [ "$_force_stop" != "0" ]; then
  for _pid in $(pgrep -f 'droidguard\|com\.google\.android\.gms\b' 2>/dev/null); do
    kill -9 "$_pid" 2>/dev/null || true
    _count=$((_count + 1))
  done
  unset _pid

  for _pkg in $GMS_KILL_LIST; do
    echo "$_installed_pkgs" | grep -Fq "package:$_pkg" || continue
    am force-stop "$_pkg" >/dev/null 2>&1 || true
    log_i "GMS" "Force-stopped $_pkg"
    _count=$((_count + 1))
  done
fi

if [ "$_clear_data" != "0" ] && echo "$_installed_pkgs" | grep -q "package:com.android.vending"; then
  log_d "GMS" "Clearing Play Store data..."
  pm clear com.android.vending >/dev/null 2>&1 || true
  log_d "GMS" "Play Store data cleared"
fi
unset _installed_pkgs

log_i "GMS" "Force-stopped $_count packages"
exit 0
