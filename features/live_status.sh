#!/system/bin/sh
: # no set -e: a partial failure must still write an honest state
# features/live_status.sh: re-check the integrity state now and write webroot/json/integrity.json.
#   (no option)  local checks only, no network
#   --fresh      also refresh the keybox state and Google's revocation list
#   --watch      scheduler pass: local checks, and bring a dead engine back
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/integrity.sh"

OUT="${SPECTER_INTEGRITY:-$MODDIR/../webroot/json/integrity.json}"
KB="${SPECTER_KEYBOX_INFO:-$MODDIR/../webroot/json/keybox_info.json}"
detect_keystore_manager

_kb_is()  { grep -Eq "\"$1\"[[:space:]]*:[[:space:]]*true" "$KB" 2>/dev/null; }

consecrated=false
[ -f "$SPECTER_DIR/.consecrated" ] && consecrated=true
engine=stopped; restarted=""; gave_up=""
# Scheduler restarts in a row that did not help. A new boot and the rite start the count again.
tries_file="$SPECTER_DIR/engine_restarts"
max_tries=5
boot_id=$(cat "$INTEGRITY_PROC/sys/kernel/random/boot_id" 2>/dev/null)
tries=$(sed -n "s/^${boot_id:-none} \([0-9]\{1,3\}\)\$/\1/p" "$tries_file" 2>/dev/null)
tries=${tries:-0}
if [ "$consecrated" = true ]; then
  engine=$(integrity_engine_state)
  if [ "$engine" = running ]; then
    [ "${1:-}" != --watch ] || rm -f "$tries_file"
  elif [ "$engine" = stopped ] && [ "$tries" -ge "$max_tries" ]; then
    gave_up=1
  elif [ "$engine" = stopped ] && [ "${1:-}" = --watch ]; then
    tries=$((tries + 1))
    echo "${boot_id:-none} $tries" > "$tries_file"
    log_w "INTEGRITY" "Keystore engine is down, starting it again ($tries of $max_tries)"
    sh "$MODDIR/engine_start.sh" >/dev/null 2>&1 || true
    engine=starting; restarted=1
  fi
fi

if [ "${1:-}" = --fresh ]; then
  sh "$MODDIR/keybox_info.sh" >/dev/null 2>&1 || true
elif [ -f "$KSM_KEYBOX" ] && [ "$KSM_KEYBOX" -nt "$KB" ]; then
  sh "$MODDIR/keybox_info.sh" --if-needed >/dev/null 2>&1 || true
fi

now=$(date +%s)
crl="$SPECTER_DIR/cache/google_revocation.json"
crl_ts=0
[ -s "$crl" ] && crl_ts=$(stat -c %Y "$crl" 2>/dev/null || echo 0)

pif=$(_int_pif_file)
fp_exp=""
[ -n "$pif" ] && fp_exp=$(sed -n 's/^# Estimated Expiry: \([0-9][0-9-]*\)$/\1/p' "$pif" 2>/dev/null | tail -1)
today=$(date +%Y%m%d)
fp_old=false
if [ -n "$fp_exp" ]; then
  _e=$(printf '%s' "$fp_exp" | tr -d -)
  [ "${#_e}" = 8 ] && [ "$_e" -lt "$today" ] && fp_old=true
fi

# Hard faults, newest evidence first: each one breaks DEVICE/STRONG whatever Google said before.
reason=""
if [ "$consecrated" != true ]; then reason=await
elif [ -n "$gave_up" ]; then reason=engine_unstable
elif [ "$engine" = stopped ]; then reason=engine_down
elif [ ! -f "$KSM_KEYBOX" ]; then reason=no_keybox
elif _kb_is revoked; then reason=revoked
elif _kb_is softbanned; then reason=suspended
elif _kb_is expired; then reason=expired
elif _kb_is aosp || keybox_is_aosp "$KSM_KEYBOX" 2>/dev/null; then reason=aosp
elif ! _kb_is strong_ready; then reason=keybox_bad
elif [ -z "$pif" ] || ! grep -Eq 'FINGERPRINT' "$pif" 2>/dev/null; then reason=no_pif
elif [ "$engine" = starting ]; then reason=engine_starting
fi

google=none
integrity_google_load && google=current
# A full verdict given to this very run of the engine proves that it attests, even when the
# mapping cannot be recognised.
[ "$KSM" = omk ] && [ "$reason" = engine_starting ] && [ -z "$restarted" ] && [ "$INTEGRITY_GOOGLE" -nt "$OMK_RESTART_DIR/injector-daemon.pid" ] \
  && integrity_google_full && reason=""
confirmed=false
case "$reason" in
  await) level=await ;;
  engine_starting) level=wait ;;
  '')
    if [ "$google" = current ]; then
      confirmed=true
      if   [ "$IG_STRONG" = Pass ] && [ "$IG_DEVICE" = Pass ]; then level=strong
      elif [ "$IG_DEVICE" = Pass ]; then level=device; reason=google_no_strong
      elif [ "$IG_BASIC" = Pass ]; then level=basic; reason=google_no_device
      else level=none; reason=google_none
      fi
    else
      level=ready
      if [ "$fp_old" = true ]; then reason=fp_old
      elif [ "$((now - crl_ts))" -ge 86400 ]; then reason=crl_old
      fi
    fi ;;
  *) level=basic ;;
esac

old=$(sed -n 's/^{"level":"\([^"]*\)","reason":"\([^"]*\)".*/\1:\2/p' "$OUT" 2>/dev/null)
ensure_dir "$(dirname "$OUT")" 2>/dev/null
cat > "$OUT.tmp.$$" <<EOF
{"level":"$level","reason":"$reason","confirmed":$confirmed,"engine":"$engine","consecrated":$consecrated,"crl_ts":${crl_ts:-0},"fp_expires":"$fp_exp","google":{"basic":"$IG_BASIC","device":"$IG_DEVICE","strong":"$IG_STRONG","ts":${IG_TS:-0}},"checked_at":$now}
EOF
mv -f "$OUT.tmp.$$" "$OUT" 2>/dev/null || rm -f "$OUT.tmp.$$"
chmod 644 "$OUT" 2>/dev/null || true
log_i "INTEGRITY" "level=$level reason=${reason:-none} engine=$engine confirmed=$confirmed"
write_webui_state
# Repaint the module card only on a change: each repaint rewrites module.prop.
if [ "$old" != "$level:$reason" ] && [ -f "$MODDIR/../lib/desc.sh" ]; then
  (
    MODDIR=${MODDIR%/features}
    DESC_SKIP_KEYBOX_REFRESH=1
    . "$MODDIR/lib/desc.sh" && refresh_module_description
  ) >/dev/null 2>&1 || true
fi
exit 0
