#!/system/bin/sh
: # no set -e: always write the outcome
# features/google_check.sh: ask Google for the real verdict. The Play Integrity checker app
# (gr.nikolasspyr.integritycheck) is opened, its Check button pressed and the three marks read
# back. Nothing on the phone is changed. The outcome goes to webroot/json/google_check.json.
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/integrity.sh"

OUT="${SPECTER_GOOGLE_CHECK:-$MODDIR/../webroot/json/google_check.json}"
TUNER="${SPECTER_TUNER:-$MODDIR/../diagnostics/integrity_tuner.sh}"
APP=gr.nikolasspyr.integritycheck

_out() {
  printf '{"state":"%s","detail":"%s","ts":%s}\n' "$1" "$(_escape_json "${2:-}")" "$(date +%s)" > "$OUT"
  chmod 644 "$OUT" 2>/dev/null || true
}

if ! pm path "$APP" >/dev/null 2>&1; then _out no_app; echo "GOOGLE_CHECK=no_app"; exit 0; fi

_lock="$SPECTER_DIR/.google_check.lock"
if [ -d "$_lock" ] && [ "$(( $(date +%s) - $(stat -c %Y "$_lock" 2>/dev/null || echo 0) ))" -gt 300 ]; then rmdir "$_lock" 2>/dev/null; fi
mkdir "$_lock" 2>/dev/null || { echo "GOOGLE_CHECK=busy"; exit 0; }
trap 'rmdir "$_lock" 2>/dev/null' EXIT

# The WebUI starts this inside the manager's own cgroup, which is frozen as soon as the checker opens.
for _cg in /sys/fs/cgroup /acct /dev/freezer; do
  [ -w "$_cg/cgroup.procs" ] && echo $$ > "$_cg/cgroup.procs" 2>/dev/null
done

_out running
detect_keystore_manager
_id=$(integrity_inputs_id)
_line=$(sh "$TUNER" --verdict 2>/dev/null | sed -n 's/^VERDICT //p' | tail -1)
set -- $_line
case "${1:-}:${2:-}:${3:-}:${4:-}" in
  OK:Pass:Pass:Pass|OK:Pass:Pass:Fail|OK:Pass:Fail:Fail|OK:Fail:Fail:Fail)
    printf '%s %s %s %s %s\n' "$(date +%s)" "$2" "$3" "$4" "$_id" > "$INTEGRITY_GOOGLE"
    log_i "INTEGRITY" "Google verdict: BASIC=$2 DEVICE=$3 STRONG=$4"
    _out done "$2 $3 $4" ;;
  *)
    log_w "INTEGRITY" "Google verdict not read: ${_line:-no answer}"
    _out error "${2:-no_answer}" ;;
esac
sh "$MODDIR/live_status.sh" >/dev/null 2>&1 || true
exit 0
