#!/system/bin/sh
# Start the selected KeyMint engine: CMK's early daemons or TEESimulator-RS's
# late supervisor/app_process chain. Exactly one backend is selected per boot.
# Pid-guarded so a userspace (soft) reboot never spawns duplicates. This is the
# single canonical starter, used by:
#   - service.sh  — on boot, ONLY once the device has been consecrated
#                   ($SPECTER_DIR/.consecrated), per the owner's choice: a fresh
#                   install stays at base attestation until the rite runs.
#   - action.sh   — the rite itself ("Освятить" / Action), which consecrates the
#                   device and brings the engine up immediately.
# Once consecrated, every later boot restores DEVICE/STRONG by itself, so
# banking / Wallet keep working across reboots.
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"

_es_pid_alive() {
  # $1 = pidfile, $2 = script path the cmdline must contain
  [ -f "$1" ] || return 1
  _op=$(cat "$1" 2>/dev/null) || _op=""
  [ -n "$_op" ] && kill -0 "$_op" 2>/dev/null &&
    tr '\0' ' ' < "/proc/$_op/cmdline" 2>/dev/null | grep -F "$2" >/dev/null 2>&1
}
_es_start() {
  # $1 = daemon script, $2 = pidfile the daemon writes after taking its lock.
  # The pidfile belongs to the daemon: it verifies a recorded owner (alive and
  # running this script) and replaces a stale one itself. The starter never
  # deletes it, because an overlapping start could otherwise remove the pid a
  # just-started daemon wrote; a second daemon would then see an ownerless lock
  # and both would run, and the next start would drop live restart markers.
  _es_pid_alive "$2" "$1" && { log_d "ENGINE" "KriKey daemon already running: $1"; return 0; }
  sh "$1" >/dev/null 2>&1 &
}

_es_tee_alive() {
  pidof TEESimulator >/dev/null 2>&1 || pgrep -f 'org.matrix.TEESimulator.App' >/dev/null 2>&1
}

_es_tee_launching() {
  _etl_p=$(cat "$SPECTER_DIR/tee-launch.pid" 2>/dev/null) || _etl_p=""
  case "$_etl_p" in ''|*[!0-9]*) unset _etl_p; return 1 ;; esac
  kill -0 "$_etl_p" 2>/dev/null || { unset _etl_p; return 1; }
  tr '\0' ' ' < "/proc/$_etl_p/cmdline" 2>/dev/null | grep -q 'engine_start.sh' 2>/dev/null
  _etl_rc=$?
  unset _etl_p
  if [ "$_etl_rc" -eq 0 ]; then
    unset _etl_rc
    return 0
  fi
  unset _etl_rc
  return 1
}

detect_keystore_manager

# TEESimulator-RS has a different lifecycle from CMK: supervisor starts its
# app_process daemon only after boot_completed. The wait is bounded and exists
# only during boot; it is not a polling worker. The recorded launcher prevents
# Action/scheduler overlap while the daemon is still starting.
if [ "$KSM" = "trickystore" ]; then
  _home="$MODDIR/../krintegrity_backends/tee"
  for _tf in supervisor daemon classes.dex inject libTEESimulator.so libcertgen.so; do
    if [ ! -f "$_home/$_tf" ]; then
      log_e "ENGINE" "TEESimulator-RS payload missing: $_tf"
      exit 1
    fi
  done
  unset _tf
  _es_tee_alive && { log_d "ENGINE" "TEESimulator-RS is already running"; exit 0; }
  _es_tee_launching && { log_d "ENGINE" "TEESimulator-RS launch is already pending"; exit 0; }

  mkdir -p "$TRICKY_DIR" "$SPECTER_DIR" 2>/dev/null || true
  if [ ! -f "$SECURITY_PATCH_FILE" ]; then
    printf 'system=prop\n' > "$SECURITY_PATCH_FILE" 2>/dev/null || true
  fi
  [ -f "$TARGET_TXT" ] || : > "$TARGET_TXT" 2>/dev/null || true
  chmod 0755 "$_home/supervisor" "$_home/daemon" "$_home/inject" 2>/dev/null || true
  chmod 0644 "$_home/classes.dex" "$_home/libTEESimulator.so" "$_home/libcertgen.so" 2>/dev/null || true
  chcon u:object_r:system_file:s0 "$_home/supervisor" "$_home/inject" \
    "$_home/libTEESimulator.so" "$_home/libcertgen.so" 2>/dev/null || true

  log_i "ENGINE" "TEESimulator-RS will start after boot_completed"
  (
    _et_wait=0
    while [ "$(getprop sys.boot_completed 2>/dev/null)" != 1 ] && [ "$_et_wait" -lt 180 ]; do
      sleep 2
      _et_wait=$((_et_wait + 1))
    done
    [ "$(getprop sys.boot_completed 2>/dev/null)" = 1 ] || exit 1
    [ "$(cat "$KSM_ACTIVE_FILE" 2>/dev/null)" = trickystore ] || exit 0
    _es_tee_alive && exit 0
    cd "$_home" || exit 1
    "$_home/supervisor" "$_home/daemon" "$_home" >/dev/null 2>&1 &
    _et_pid=$!
    printf '%s\n' "$_et_pid" > "$SPECTER_DIR/tee-supervisor.pid" 2>/dev/null || true
    wait "$_et_pid" 2>/dev/null || true
  ) &
  printf '%s\n' "$!" > "$SPECTER_DIR/tee-launch.pid" 2>/dev/null || true
  exit 0
fi

[ "$KSM" = "omk" ] || { log_i "ENGINE" "No keystore engine active (KSM=$KSM)"; exit 0; }

_home="$MODDIR/../krintegrity_backends/omk"

# Action can run without a new post-fs-data pass. Repair/migrate here too so a
# malformed delay array cannot put keymint into a fatal restart loop.
ksm_migrate_omk_config || {
  log_e "ENGINE" "OMK config migration/repair failed; engine not started"
  exit 1
}
# A pending restart marker belongs to the daemon that consumes it. A live daemon
# must still see its request (notably after a soft reboot); only a marker whose
# daemon is not running is stale, because the new child reads current state.
# restart.all is expanded by either daemon, so it is kept while either is alive.
_es_keymint_alive=0
_es_injector_alive=0
_es_pid_alive "$OMK_RESTART_DIR/keymint-daemon.pid" "$_home/daemon" && _es_keymint_alive=1
_es_pid_alive "$OMK_RESTART_DIR/injector-daemon.pid" "$_home/daemon-injector" && _es_injector_alive=1
[ "$_es_keymint_alive" = 1 ] || rm -f "$OMK_RESTART_DIR/restart.keymint" 2>/dev/null || true
[ "$_es_injector_alive" = 1 ] || rm -f "$OMK_RESTART_DIR/restart.injector" 2>/dev/null || true
if [ "$_es_keymint_alive" = 0 ] && [ "$_es_injector_alive" = 0 ]; then
  rm -f "$OMK_RESTART_DIR/restart.all" 2>/dev/null || true
fi
unset _es_keymint_alive _es_injector_alive

if [ ! -f "$_home/daemon" ] || [ ! -f "$_home/daemon-injector" ]; then
  log_w "ENGINE" "KriKey payload missing; keystore engine not started"
  exit 0
fi
chmod 0755 "$_home/daemon" "$_home/daemon-injector" 2>/dev/null || true
for _ob in "$_home"/libs/*/keymint "$_home"/libs/*/inject; do
  if [ -f "$_ob" ]; then
    chmod 0755 "$_ob" 2>/dev/null || true
    chcon u:object_r:system_file:s0 "$_ob" 2>/dev/null || true
  fi
done
unset _ob
mkdir -p "$OMK_RESTART_DIR" 2>/dev/null || true
log_i "ENGINE" "Starting keystore engine: KriKey"
_es_start "$_home/daemon"          "$OMK_RESTART_DIR/keymint-daemon.pid"
_es_start "$_home/daemon-injector" "$OMK_RESTART_DIR/injector-daemon.pid"
exit 0
