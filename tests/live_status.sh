#!/bin/sh
# The main card must follow the real state, and Google data must never be cleared unasked.
# Runs features/live_status.sh against a fake module tree with every input replaced.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

mkdir -p "$T/m/features" "$T/m/lib" "$T/m/webroot/json" "$T/spec/cache" "$T/omk" "$T/proc" "$T/bin"
cp "$ROOT"/features/live_status.sh "$ROOT"/features/gms_reset.sh "$T/m/features/"
cp "$ROOT"/lib/integrity.sh "$T/m/lib/"
cat > "$T/m/features/engine_start.sh" <<X
echo started >> "$T/engine_started"
X
echo ':' > "$T/m/features/keybox_info.sh"
cat > "$T/m/lib/common.sh" <<X
SPECTER_DIR=$T/spec; OMK_RESTART_DIR=$T/omk; INTEGRITY_PROC=$T/proc; KSM_KEYBOX=$T/keybox.xml
detect_keystore_manager() { :; }
pif_prop_candidates() { echo $T/pif.prop; }
ksm_get_security_patch() { cat $T/patch; }
keybox_is_aosp() { return 1; }
ensure_dir() { mkdir -p "\$1"; }
log_i() { :; }; log_w() { :; }; log_e() { :; }
write_webui_state() { :; }
X
cat > "$T/bin/pidof" <<X
#!/bin/sh
case "\$1" in keystore2) echo 77 ;; keymint) [ -e $T/keymint ] && echo 78 ;; *) exit 1 ;; esac
X
cat > "$T/bin/pm" <<X
#!/bin/sh
echo "\$*" >> $T/pm.log
case "\$1" in list) echo package:com.google.android.gms ;; clear) echo Success ;; esac
X
printf '#!/bin/sh\nexit 1\n' > "$T/bin/pgrep"; printf '#!/bin/sh\n' > "$T/bin/am"
chmod 755 "$T"/bin/*; PATH="$T/bin:$PATH"; export PATH

healthy() {
  rm -f "$T/spec/google_verdict" "$T/engine_started"
  touch "$T/spec/.consecrated" "$T/keymint"; echo '{}' > "$T/spec/cache/google_revocation.json"
  echo kb > "$T/keybox.xml"; echo 2026-12-05 > "$T/patch"
  printf 'FINGERPRINT=x\n# Estimated Expiry: 2099-01-01\n' > "$T/pif.prop"
  sleep 0; echo '{"strong_ready": true, "revoked": false}' > "$T/m/webroot/json/keybox_info.json"
  mkdir -p "$T/proc/11" "$T/proc/12" "$T/proc/77"
  echo 11 > "$T/omk/keymint-daemon.pid"; echo 12 > "$T/omk/injector-daemon.pid"
  echo 'sh /m/krintegrity_backends/omk/daemon' > "$T/proc/11/cmdline"
  echo 'sh /m/krintegrity_backends/omk/daemon-injector' > "$T/proc/12/cmdline"
  echo '77 fe:01-4242' > "$T/omk/injector.payload"; echo 'r-xp fe:01-4242' > "$T/proc/77/maps"
}
state() { sh "$T/m/features/live_status.sh" "$@"; sed 's/.*"level":"\([^"]*\)","reason":"\([^"]*\)","confirmed":\([a-z]*\).*/\1:\2:\3/' "$T/m/webroot/json/integrity.json"; }
want() { _w=$1; shift; _g=$(state "$@"); [ "$_g" = "$_w" ] || fail "$_w expected, got $_g"; }
inputs() { ( . "$T/m/lib/common.sh"; . "$T/m/lib/integrity.sh"; integrity_inputs_id ); }
google() { echo "$(($(date +%s) - ${4:-5})) $1 $2 $3 $(inputs)" > "$T/spec/google_verdict"; }

healthy; want ready::false
python3 -c "import json;json.load(open('$T/m/webroot/json/integrity.json'))"
google Pass Pass Pass; want strong::true
google Pass Pass Fail; want device:google_no_strong:true
google Pass Fail Fail; want basic:google_no_device:true
google Fail Fail Fail; want none:google_none:true
google Pass Pass Pass 90000; want ready::false                       # too old to be true today
google Pass Pass Pass; echo kb2 > "$T/keybox.xml"; want ready::false    # another keybox was asked about
healthy; google Pass Pass Pass
echo '{"strong_ready": true, "revoked": true}' > "$T/m/webroot/json/keybox_info.json"; want basic:revoked:false
healthy; google Pass Pass Pass; rm "$T/proc/11/cmdline"; want basic:engine_down:false
[ ! -e "$T/engine_started" ] || fail "a plain look started the engine"
want wait:engine_starting:false --watch
[ -e "$T/engine_started" ] || fail "the scheduler pass left a dead engine"
# An engine that never comes up: five starts, then an honest word instead of endless restarts.
mkdir -p "$T/proc/sys/kernel/random"; echo boot-a > "$T/proc/sys/kernel/random/boot_id"
healthy; rm -f "$T/spec/engine_restarts" "$T/proc/11/cmdline"
for n in 1 2 3 4 5; do want wait:engine_starting:false --watch; done
want basic:engine_unstable:false --watch; want basic:engine_unstable:false
[ "$(wc -l < "$T/engine_started")" -eq 5 ] || fail "started $(wc -l < "$T/engine_started") times, not 5"
echo boot-b > "$T/proc/sys/kernel/random/boot_id"; want wait:engine_starting:false --watch       # a new boot counts anew
healthy; want ready::false; [ -e "$T/spec/engine_restarts" ] || fail "a plain look reset the count"
want ready::false --watch; [ ! -e "$T/spec/engine_restarts" ] || fail "a working engine keeps the count"
healthy; echo 'r-xp other' > "$T/proc/77/maps"; want wait:engine_starting:false
healthy; rm "$T/pif.prop"; want basic:no_pif:false
healthy; printf 'FINGERPRINT=x\n# Estimated Expiry: 2020-01-01\n' > "$T/pif.prop"; want ready:fp_old:false
healthy; rm "$T/spec/cache/google_revocation.json"; want ready:crl_old:false
healthy; rm "$T/spec/.consecrated"; want await:await:false

# TEESimulator has its own process lifecycle: missing OMK pidfiles do not make it down.
cat >> "$T/m/lib/common.sh" <<X
detect_keystore_manager() { KSM=trickystore; KSM_NAME=TEESimulator-RS; KSM_KEYBOX=$T/keybox.xml; }
X
cat > "$T/bin/pidof" <<X
#!/bin/sh
case "\$1" in TEESimulator) echo 99 ;; keystore2) echo 77 ;; *) exit 1 ;; esac
X
chmod 755 "$T/bin/pidof"
healthy
rm -f "$T/omk/keymint-daemon.pid" "$T/omk/injector-daemon.pid"
want ready::false

# The reset needs the explicit word of the user and refuses while Google confirms everything.
healthy; : > "$T/pm.log"
sh "$T/m/features/gms_reset.sh" >/dev/null && fail "reset without confirmation"
google Pass Pass Pass; sh "$T/m/features/gms_reset.sh" --confirmed | grep -q not_needed || fail "reset at full integrity"
grep -q clear "$T/pm.log" && fail "data cleared without need"
google Pass Pass Fail; sh "$T/m/features/gms_reset.sh" --confirmed | grep -q done || fail "reset did not run"
grep -q 'clear com.google.android.gms' "$T/pm.log" || fail "reset cleared nothing"

# Nothing that runs by itself may reach the reset or clear the data of Play services.
cd "$ROOT"; for f in action.sh service.sh post-fs-data.sh customize.sh lib/*.sh features/*.sh; do
  case "$f" in features/gms_reset.sh|features/kill_all.sh) continue ;; esac
  grep -v '^[[:space:]]*#' "$f" 2>/dev/null | grep -Eq 'gms_reset\.sh|kill_all\.sh|pm clear "?(\$GMS|com\.google\.android\.gms)' && fail "$f can clear Google data"
done
echo "live_status: OK"
