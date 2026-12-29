#!/system/bin/sh
# Start the KriKey keystore daemons (keymint supervisor + keystore2 injector).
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

detect_keystore_manager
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
