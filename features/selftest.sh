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

# 10 — RootOfTrust <-> profile coherence (#46 A). FLAG-ONLY: compares the identity
# KRINTEGRITY feeds the engine ([trust] in config.toml) and the boot props it sets
# against each other — NOT against the real unlocked hardware, since a forged
# green/locked RootOfTrust is the whole point on an unlocked/RKP device. It never
# rewrites anything (verified_boot_state/device_locked are engine-owned). Every
# probe is guarded so set -e cannot abort the run; unreadable fields warn, never fail.
detect_keystore_manager 2>/dev/null || true
_c_tp=$(ksm_get_trust_field security_patch 2>/dev/null || echo "")
_c_th=$(ksm_get_trust_field vb_hash 2>/dev/null || echo "")
_c_sp=$(getprop ro.build.version.security_patch 2>/dev/null || echo "")
_c_vp=$(getprop ro.vendor.build.security_patch 2>/dev/null || echo "")
_c_vbs=$(getprop ro.boot.verifiedbootstate 2>/dev/null || echo "")
_c_ds=$(getprop ro.boot.vbmeta.device_state 2>/dev/null || echo "")
_c_fl=$(getprop ro.boot.flash.locked 2>/dev/null || echo "")
_c_dig=$(getprop ro.boot.vbmeta.digest 2>/dev/null || echo "")
_c_pifp=""
for _c_pf in $(pif_prop_candidates 2>/dev/null); do
  if [ -f "$_c_pf" ]; then
    case "$_c_pf" in *.prop) _c_pifp=$(sed -n 's/^SECURITY_PATCH=//p' "$_c_pf" 2>/dev/null | head -1) ;; esac
    if [ -n "$_c_pifp" ]; then break; fi
  fi
done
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
# vb_hash vs vbmeta.digest: normalise an 0x/0X prefix and letter-case on BOTH sides
# first, so a pure representation difference is not mistaken for a real mismatch
# (boot_hash.sh lower-cases the prop side, but the engine's vb_hash case is not fixed).
_c_th2=$(printf '%s' "$_c_th" | sed 's/^0[xX]//' | tr 'ABCDEF' 'abcdef')
_c_dig2=$(printf '%s' "$_c_dig" | sed 's/^0[xX]//' | tr 'ABCDEF' 'abcdef')
if [ -n "$_c_th2" ] && [ -n "$_c_dig2" ] && [ "$_c_th2" != "$_c_dig2" ]; then _c_bad="$_c_bad vbmeta.digest!=vb_hash"; fi
# system vs vendor security-patch legitimately differ on many OEMs and until the rite's
# snapshot-gated replay fires; the engine attests from [trust].security_patch, not these
# raw props — so a divergence is a soft drift, never a RootOfTrust contradiction.
if [ -n "$_c_sp" ] && [ -n "$_c_vp" ] && [ "$_c_sp" != "$_c_vp" ]; then _c_warn="$_c_warn sys!=vendor-patch"; fi
if [ -n "$_c_pifp" ] && [ -n "$_c_sp" ] && [ "$_c_pifp" != "$_c_sp" ]; then _c_warn="$_c_warn pif-patch!=sys"; fi
# [trust].security_patch may legitimately be the token auto/latest (resolved by the
# engine), which never equals a YYYY-MM-DD date — compare only when it IS a real date.
case "${_c_tp%% *}" in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9])
    if [ -n "$_c_sp" ] && [ "${_c_tp%% *}" != "$_c_sp" ]; then _c_warn="$_c_warn engine-patch!=sys"; fi ;;
esac
if [ -n "$_c_bad" ]; then add rot_pif fail "contradiction:$_c_bad"
elif [ -n "$_c_warn" ]; then add rot_pif warn "soft drift:$_c_warn"
else add rot_pif pass "attestation inputs coherent"
fi

printf '{"ok":true,"summary":{"pass":%s,"warn":%s,"fail":%s},"checks":[%s]}\n' "$PASS" "$WARN" "$FAIL" "$CHECKS" > "$OUT"
log_i "SELFTEST" "done: $PASS pass, $WARN warn, $FAIL fail"
