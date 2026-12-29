#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — WebUI self-test. Runs READ-ONLY checks across the attestation
# stack and writes a structured report to webroot/json/selftest.json for the
# Diagnostics panel's "Проверить всё" button. No settings are changed; device
# serials / long identifiers are masked before they reach the report.
#   selftest.sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"
# Route lib logs to stderr so the command-substitution network probes below never
# swallow a "Download failed" log line (FD 1) and mistake it for a response body.
export SPECTER_LOG_FD=2

JDIR="$MODDIR/../webroot/json"
OUT="${SPECTER_SELFTEST:-$JDIR/selftest.json}"
ensure_dir "$(dirname "$OUT")"
# Mark the report incomplete up front: if a slow network probe pushes this run past
# the WebUI's 30 s exec timeout, the file stays ok:false and the WebUI shows
# "incomplete" rather than rendering a stale previous report as current.
printf '{"ok":false,"summary":{"pass":0,"warn":0,"fail":0},"checks":[]}\n' > "$OUT"

log_i "SELFTEST" "Running WebUI self-test"

# Refresh the live producers so the report reflects current state (read-only).
sh "$MODDIR/keystore_info.sh"                 >/dev/null 2>&1 || true
sh "$MODDIR/keybox_info.sh" --fresh           >/dev/null 2>&1 || true
sh "$MODDIR/../webroot/common/device-info.sh" >/dev/null 2>&1 || true

PASS=0; WARN=0; FAIL=0; CHECKS=""

_mask() { printf '%s' "$1" | sed 's/\([Ss]erial[^0-9A-Fa-f]*\)[0-9A-Fa-f]\{5,\}/\1<redacted>/g; s/[0-9A-Fa-f]\{12,\}/<redacted>/g; s/[0-9]\{10,\}/<redacted>/g'; }
_esc()  { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/	/ /g'; }
# pull "key":"string" / "key":literal from a json file (first match)
_js()   { sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$1" 2>/dev/null | head -1; }
_jr()   { sed -n 's/.*"'"$2"'"[[:space:]]*:[[:space:]]*\([^,}" ]*\).*/\1/p' "$1" 2>/dev/null | head -1; }

add() { # id status detail
  _d=$(_esc "$(_mask "$3")")
  case "$2" in pass) PASS=$((PASS + 1)) ;; warn) WARN=$((WARN + 1)) ;; *) FAIL=$((FAIL + 1)) ;; esac
  [ -n "$CHECKS" ] && CHECKS="$CHECKS,"
  CHECKS="$CHECKS{\"id\":\"$1\",\"status\":\"$2\",\"detail\":\"$_d\"}"
}

# 1 — module present + version
_mv=$(sed -n 's/^version=//p' "$MODDIR/../module.prop" 2>/dev/null | head -1)
if [ -n "$_mv" ]; then add module pass "$_mv"; else add module fail "module.prop missing"; fi

# 2 — data home + config
if [ -d "$CONFIG_DIR/val" ]; then add data pass "$SPECTER_DIR"; else add data fail "no $CONFIG_DIR/val"; fi

# 3 — active keystore engine (teesim XOR trickystore)
_ename=$(_js "$JDIR/keystore_manager.json" name)
_efmt=$(_js "$JDIR/keystore_manager.json" format)
_eid=$(_js "$JDIR/keystore_manager.json" id)
if [ -n "$_ename" ] && [ "$_ename" != "none" ]; then
  add engine pass "$_ename ($_efmt) [$_eid]"
else
  add engine warn "no active keystore engine"
fi

# 4 — keybox health
_kf="$JDIR/keybox_info.json"
_kinst=$(_jr "$_kf" installed)
_ksrc=$(_js "$_kf" source); _kver=$(_js "$_kf" source_version)
_kcv=$(_js "$_kf" cert_validity)
_krev=$(_jr "$_kf" revoked); _kexp=$(_jr "$_kf" expired); _kaosp=$(_jr "$_kf" aosp)
_kstr=$(_jr "$_kf" strong_ready); _kser=$(_js "$_kf" serial)
_kdet="$_ksrc $_kver cert=$_kcv serial=$_kser"
if [ "$_kinst" != "true" ]; then add keybox fail "not installed"
elif [ "$_krev" = "true" ]; then add keybox fail "REVOKED: $_kdet"
elif [ "$_kexp" = "true" ]; then add keybox fail "EXPIRED: $_kdet"
elif [ "$_kaosp" = "true" ]; then add keybox fail "AOSP/software: $_kdet"
elif [ "$_kcv" = "valid" ]; then add keybox pass "$_kdet strong=$_kstr"
else add keybox warn "cert=$_kcv (dates unreadable): $_kdet"
fi

# 5 — security patch
_patch=$(_js "$JDIR/info.json" security_patch)
if [ -n "$_patch" ] && [ "$_patch" != "unknown" ]; then add patch pass "$_patch"; else add patch warn "unknown"; fi

# 6 — PIF model
_pif=$(_js "$JDIR/info.json" pif_model)
if [ -n "$_pif" ] && [ "$_pif" != "none" ]; then add pif pass "$_pif"; else add pif warn "no KriPIF model"; fi

# 7 — live TAKR index (fresh keyboxes reachable)
_takr=""
if check_network 2>/dev/null; then _takr=$(download "https://keybox.kowx712.cc/api/keyboxes" 2>/dev/null || true); fi
if printf '%s' "$_takr" | grep -q '"keyboxes"'; then
  _nv=$(printf '%s' "$_takr" | grep -o '{[^{}]*}' | grep '"status":"valid"' | sed -n 's/.*"id":\([0-9]*\).*/\1/p' | sort -rn | head -1)
  add net_takr pass "newest valid id=$_nv"
else
  add net_takr warn "TAKR index unreachable (offline or blocked)"
fi

# 8 — rawbin mirror
_rb=""
if check_network 2>/dev/null; then _rb=$(download "https://rawbin.dpejoh.com/catalog" 2>/dev/null || true); fi
if [ -n "$_rb" ] && printf '%s' "$_rb" | grep -q '{'; then add net_rawbin pass "catalog reachable"; else add net_rawbin warn "rawbin mirror unreachable"; fi

# 9 — last integrity rite
_log="$SPECTER_DIR/log/action.log"
if [ -f "$_log" ] && grep -q 'Full integrity pipeline completed' "$_log" 2>/dev/null; then
  _when=$(grep 'Full integrity pipeline completed' "$_log" | tail -1 | cut -c1-40)
  add rite pass "$_when"
elif [ -f "$_log" ]; then
  add rite warn "no completion marker yet"
else
  add rite warn "no action log yet"
fi

# 9b — StrongBox mask. Keystore half: [main].mask_strongbox_feature (OMK keymint).
# PackageManager half: the module's <unavailable-feature> XML (lib/keystore.sh). Both
# follow the switch at the next boot (features/omk_early.sh); a split means "reboot
# pending". system_server is never touched since V3, so on is a normal state.
detect_keystore_manager >/dev/null 2>&1 || true
_c_sbw=$(cfg_get toggle_mask_strongbox 0)
_c_sbf=""
[ "$KSM_FORMAT" = toml ] && [ -f "$KSM_CONFIG" ] && { _c_sbf=$(_toml_get_main_key "$KSM_CONFIG" mask_strongbox_feature 2>/dev/null) || _c_sbf=""; }
_c_sbx=0; [ -f "${KRINT_HOME:-$MODULES_BASE/krintegrity}/$SBMASK_XML_REL" ] && _c_sbx=1
_c_sbp=""; command -v pm >/dev/null 2>&1 && { pm list features 2>/dev/null | grep -q 'android.hardware.strongbox_keystore' && _c_sbp=1 || _c_sbp=0; }
case "$_c_sbw:$_c_sbf:$_c_sbx" in
  0:false:0|0::0) add sb_mask pass "off: StrongBox advertised${_c_sbp:+ (pm=$_c_sbp)}" ;;
  1:true:1)
    if [ "$_c_sbp" = 1 ]; then add sb_mask warn "on, but PackageManager still lists StrongBox: reboot once more"
    else add sb_mask pass "on: Keystore TEE-only, PackageManager without StrongBox"
    fi ;;
  *) add sb_mask warn "switch=$_c_sbw config=${_c_sbf:-?} xml=$_c_sbx: applied at the next reboot" ;;
esac
unset _c_sbw _c_sbf _c_sbx _c_sbp

# 10 — RootOfTrust <-> profile coherence (#46 A). FLAG-ONLY: checks that the boot-state
# KRINTEGRITY presents is a self-consistent green/locked WHEN the module owns those props,
# and that the two live security-patch props agree. It does NOT measure against the real
# unlocked hardware (a forged green/locked RootOfTrust is the whole point on an
# unlocked/RKP device) and never rewrites anything (verified_boot_state/device_locked are
# engine-owned). Every probe is guarded so set -e cannot abort the run; unreadable
# boot-state warns, never fails.
_c_sp=$(getprop ro.build.version.security_patch 2>/dev/null || echo "")
_c_vp=$(getprop ro.vendor.build.security_patch 2>/dev/null || echo "")
_c_vbs=$(getprop ro.boot.verifiedbootstate 2>/dev/null || echo "")
_c_ds=$(getprop ro.boot.vbmeta.device_state 2>/dev/null || echo "")
_c_fl=$(getprop ro.boot.flash.locked 2>/dev/null || echo "")
# Boot-state props are only KRINTEGRITY's to answer for when it is set to write them.
# With the prop handler or the boot-state step turned off, verifiedbootstate /
# device_state / flash.locked are the user's own config (the engine still forges the
# RootOfTrust it attests regardless), so raw values there are NOT a contradiction.
_c_pown=1
[ "$(cfg_get toggle_prop_handler 1)" = "0" ] && _c_pown=0
[ "$(cfg_get toggle_boot_state_props 1)" = "0" ] && _c_pown=0
_c_bad=""; _c_warn=""
if [ "$_c_pown" = "1" ]; then
  if [ -n "$_c_vbs" ] && [ "$_c_vbs" != "green" ]; then _c_bad="$_c_bad verifiedbootstate=$_c_vbs"; fi
  if [ -n "$_c_ds" ]  && [ "$_c_ds" != "locked" ]; then _c_bad="$_c_bad device_state=$_c_ds"; fi
  if [ -n "$_c_fl" ]  && [ "$_c_fl" != "1" ]; then _c_bad="$_c_bad flash.locked=$_c_fl"; fi
  if [ -z "$_c_vbs$_c_ds$_c_fl" ]; then _c_warn="$_c_warn bootstate-unreadable"; fi
fi
# Only flag inputs a real attestation detector can actually read. The engine owns the
# RootOfTrust it attests (vb_hash, [trust].security_patch) and need not mirror raw device
# props — on a working STRONG device those "mismatches" are expected, and a live detector
# confirmed the attested boot hash already matches ro.boot.vbmeta.digest — so they are NOT
# compared here (comparing them produced false contradictions, and nothing in the shell
# layer could reconcile them anyway). system vs vendor security-patch are both live,
# readable props that legitimately differ on many OEMs, so a divergence is a soft drift.
if [ -n "$_c_sp" ] && [ -n "$_c_vp" ] && [ "$_c_sp" != "$_c_vp" ]; then _c_warn="$_c_warn sys!=vendor-patch"; fi
if [ -n "$_c_bad" ]; then add rot_pif fail "contradiction:$_c_bad"
elif [ -n "$_c_warn" ]; then add rot_pif warn "soft drift:$_c_warn"
else add rot_pif pass "attestation inputs coherent"
fi

printf '{"ok":true,"summary":{"pass":%s,"warn":%s,"fail":%s},"checks":[%s]}\n' "$PASS" "$WARN" "$FAIL" "$CHECKS" > "$OUT"
log_i "SELFTEST" "done: $PASS pass, $WARN warn, $FAIL fail"
