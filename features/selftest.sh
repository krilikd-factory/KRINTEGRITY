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

printf '{"ok":true,"summary":{"pass":%s,"warn":%s,"fail":%s},"checks":[%s]}\n' "$PASS" "$WARN" "$FAIL" "$CHECKS" > "$OUT"
log_i "SELFTEST" "done: $PASS pass, $WARN warn, $FAIL fail"
