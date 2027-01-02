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

add() { # id status detail; "na" (not applicable) is listed but not counted
  _d=$(_esc "$(_mask "$3")")
  case "$2" in pass) PASS=$((PASS + 1)) ;; warn) WARN=$((WARN + 1)) ;; na) ;; *) FAIL=$((FAIL + 1)) ;; esac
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

# 9a — can the root manager's resetprop compact property areas? features/prop_heal.sh relies on it
# at boot. KernelSU calls the option --rebuild, Magisk has --compact since 31.0. Only the help is read.
if [ "$(cfg_get toggle_prop_heal 1)" = 0 ]; then
  add prop_compact na "turned off in the settings"
elif ! command -v resetprop >/dev/null 2>&1; then
  add prop_compact warn "resetprop not found"
elif resetprop --help 2>&1 | grep -qE -- '--(compact|rebuild)'; then
  add prop_compact pass "supported by resetprop"
else
  add prop_compact warn "resetprop cannot compact: traces of changed properties stay (Magisk: update to 31.0 or newer)"
fi

# 9b — StrongBox mask. Keystore half: [main].mask_strongbox_feature (OMK keymint).
# PackageManager half: the module's <unavailable-feature> XML (lib/keystore.sh). Both
# follow the switch at the next boot (features/omk_early.sh); a split means "reboot
# pending". system_server is never touched since V3, so on is a normal state.
detect_keystore_manager >/dev/null 2>&1 || true

# 9a0 — requested/active engine state. A pending choice is not a running second
# backend, and an unreadable liveness field must stay "unknown", never become pass.
_kreq=$(_js "$JDIR/keystore_manager.json" requested)
_kpend=$(_jr "$JDIR/keystore_manager.json" pending)
_krun=$(_jr "$JDIR/keystore_manager.json" running)
if [ "$_kpend" = "true" ]; then
  add engine_mode warn "requested=${_kreq:-unknown}; active=${_eid:-unknown}; full reboot required (one active backend)"
elif [ "$_krun" = "false" ]; then
  add engine_mode fail "active=${_eid:-unknown}; backend is not running"
elif [ "$_krun" = "true" ]; then
  add engine_mode pass "requested=${_kreq:-unknown}; active=${_eid:-unknown}; one active backend"
else
  add engine_mode warn "active=${_eid:-unknown}; runtime liveness is not exposed"
fi

# 9a1 — Google-signed RKP provisioning. Orange/foreign-brand donor metadata cannot
# be rewritten without breaking the issuer signature. O=TEE in that signed
# intermediate is likewise not a standalone text-editing target.
_rkp_vb=$(_js "$_kf" rkp_vb_state)
_rkp_brand=$(_js "$_kf" rkp_brand)
if [ -z "$_rkp_vb" ]; then
  add rkp_boot warn "RKP verified-boot state is not exposed; signed provisioning cannot be assessed"
elif [ "$_rkp_vb" = "green" ]; then
  add rkp_boot pass "signed RKP provisioning is green; no leaf/intermediate contradiction detected"
else
  add rkp_boot fail "signed RKP vb_state=$_rkp_vb contradicts VERIFIED; choose a green donor keybox (do not edit certificates)"
fi
_rkp_man=$(getprop ro.product.manufacturer 2>/dev/null || echo "")
_rkp_man_lc=$(printf '%s' "$_rkp_man" | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
_rkp_brand_lc=$(printf '%s' "$_rkp_brand" | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
if [ -z "$_rkp_brand" ] || [ -z "$_rkp_man_lc" ]; then
  add rkp_brand warn "RKP donor brand is not exposed; manufacturer consistency is unknown"
elif [ "$_rkp_brand_lc" = "$_rkp_man_lc" ]; then
  add rkp_brand pass "RKP donor brand matches manufacturer"
else
  add rkp_brand fail "RKP donor brand does not match manufacturer; choose a matching donor keybox"
fi

# 9a2 — TEE/StrongBox identity. An independently provisioned SB override or the
# owner-enabled mask is a real mitigation; merely hiding this report is not.
_rkp_distinct=$(_jr "$_kf" rkp_distinct_intermediates)
_sbo=$(sed -n 's/.*"strongbox_override":{\([^}]*\)}.*/\1/p' "$_kf" 2>/dev/null | head -1)
_sbo_installed=false
_sbo_valid=false
_sbo_level=""
printf '%s' "$_sbo" | grep -q '"installed":true' && _sbo_installed=true || true
printf '%s' "$_sbo" | grep -q '"cert_validity":"valid"' && _sbo_valid=true || true
_sbo_level=$(printf '%s' "$_sbo" | sed -n 's/.*"level":"\([^"]*\)".*/\1/p')
_rkp_mask=$(cfg_get toggle_mask_strongbox 0)
if [ "$_rkp_distinct" = "true" ]; then
  add rkp_levels pass "TEE and StrongBox declare separate intermediates"
elif [ "$_rkp_distinct" = "false" ] && [ "$_sbo_installed" = "true" ]; then
  if [ "$_sbo_valid" = "true" ] && [ "$_sbo_level" = "strongbox" ]; then
    add rkp_levels pass "main keybox shares an intermediate; independent valid SB override is installed"
  else
    add rkp_levels fail "SB override is installed but its level/validity is not confirmed"
  fi
elif [ "$_rkp_distinct" = "false" ] && [ "$_rkp_mask" = "1" ]; then
  add rkp_levels pass "shared intermediate is declared; owner-enabled StrongBox mask is set (apply state is checked separately)"
elif [ "$_rkp_distinct" = "false" ]; then
  add rkp_levels fail "TEE and StrongBox share one intermediate; use an independent SB-keybox or enable the StrongBox mask and reboot"
else
  add rkp_levels warn "intermediate separation is not exposed; runtime TEE/StrongBox sharing is unknown"
fi

# 9a3 — local keybox stability baseline. This detects file rotation between two
# self-tests; it does NOT claim to reproduce an app's persistent sentinel-key probe.
_kbox_path=${KSM_KEYBOX:-$(_js "$_kf" file_path)}
_kbox_pinned=$(_jr "$_kf" pinned)
_kbox_fp=""
if [ -n "$_kbox_path" ] && [ -f "$_kbox_path" ]; then
  if command -v sha256sum >/dev/null 2>&1; then
    _kbox_fp=$(sha256sum "$_kbox_path" 2>/dev/null | awk '{print $1}' || echo "")
  elif command -v cksum >/dev/null 2>&1; then
    _kbox_fp=$(cksum "$_kbox_path" 2>/dev/null | awk '{print $1 ":" $2}' || echo "")
  fi
fi
if [ -z "$_kbox_fp" ]; then
  add keybox_stability warn "active keybox fingerprint is unavailable; rotation cannot be assessed"
else
  _kstate="$SPECTER_DIR/cache/selftest_keybox.fingerprint"
  _kprevious=$(cat "$_kstate" 2>/dev/null || echo "")
  if [ -z "$_kprevious" ]; then
    add keybox_stability warn "baseline recorded; run the check again to detect rotation (pinned=$_kbox_pinned)"
  elif [ "$_kprevious" != "$_kbox_fp" ]; then
    add keybox_stability fail "active keybox changed between checks (pinned=$_kbox_pinned); investigate chain/sentinel rotation"
  elif [ "$_kbox_pinned" != "true" ]; then
    add keybox_stability warn "keybox is unchanged since the previous check, but device pin is off"
  else
    add keybox_stability pass "keybox is unchanged since the previous check and pinned"
  fi
  ensure_dir "$SPECTER_DIR/cache"
  _kstate_tmp="$_kstate.tmp.$$"
  printf '%s\n' "$_kbox_fp" > "$_kstate_tmp" 2>/dev/null && mv -f "$_kstate_tmp" "$_kstate" 2>/dev/null || rm -f "$_kstate_tmp" 2>/dev/null
  unset _kstate _kstate_tmp _kprevious
fi

# 9a4 — SOTER boundary. Shell can verify payload/process presence only. ASK
# provisioning and vendor TA health are not runtime-discoverable here; never reset
# or fabricate them from this read-only self-test.
_soter_pid=""
if command -v pidof >/dev/null 2>&1; then
  for _soter_name in soterserver SoterServer; do
    _soter_pid=$(pidof "$_soter_name" 2>/dev/null || echo "")
    [ -n "$_soter_pid" ] && break
  done
fi
if [ ! -f "$MODDIR/../zygisk/arm64-v8a.so" ]; then
  add soter_payload fail "unified OMK payload is missing; SOTER support cannot be confirmed"
elif [ -n "$_soter_pid" ]; then
  add soter_payload warn "OMK payload is present and SOTER process is running; ASK/TA health requires an app-scoped probe (no reset attempted)"
else
  add soter_payload warn "OMK payload is present; SOTER process is not running or not exposed, ASK/TA health is unknown"
fi

# 9a5 — HMA configuration presence is not proof of cross-API concealment. In
# particular, PackageInstaller session corroboration needs an app-scoped detector;
# do not export package inventories or claim a clean result from root shell.
if ! command -v pm >/dev/null 2>&1 || ! pm path "$HMAOSS_PKG" >/dev/null 2>&1; then
  add hma_visibility warn "HMA-OSS is not installed or not visible to root; cross-API visibility is unknown"
else
  _hma_dir=$(_hma_find_dir 2>/dev/null || echo "")
  # HMA-OSS can expose its user config in app-private files while the service
  # keeps another copy under /data/misc. Presence is checked without reading it.
  _hma_app_config=${HMAOSS_APP_CONFIG:-/data/data/$HMAOSS_PKG/files/config.json}
  if { [ -n "$_hma_dir" ] && [ -s "$_hma_dir/config.json" ]; } || [ -s "$_hma_app_config" ]; then
    add hma_visibility warn "HMA config exists; PackageManager/PackageInstaller consistency still requires an app-scoped report (no package list exported)"
  else
    add hma_visibility warn "HMA-OSS is installed but its config is missing; open HMA-OSS once, then review the app-scoped visibility report"
  fi
  unset _hma_dir _hma_app_config
fi

_c_sbw=$(cfg_get toggle_mask_strongbox 0)
_c_sbf=""
[ "$KSM_FORMAT" = toml ] && [ -f "$KSM_CONFIG" ] && { _c_sbf=$(_toml_get_main_key "$KSM_CONFIG" mask_strongbox_feature 2>/dev/null) || _c_sbf=""; }
_c_sbx=0; [ -f "${KRINT_HOME:-$MODULES_BASE/krintegrity}/$SBMASK_XML_REL" ] && _c_sbx=1
# pm: 1 listed, 0 not listed, empty when PackageManager gave no list at all.
_c_sbp=""
_c_sbl=$(pm list features 2>/dev/null) || _c_sbl=""
case "$_c_sbl" in
  *feature:android.hardware.strongbox_keystore*) _c_sbp=1 ;;
  *feature:*) _c_sbp=0 ;;
esac
# With the mask off a missing feature is normal only on a phone that never declared
# it. Otherwise name the <unavailable-feature> file that hides it, when there is one.
_c_sbd=0; _c_sbh=""
if [ "$_c_sbp" = 0 ]; then
  for _c_sbr in system vendor odm product system_ext my_product my_engineering my_stock my_heytap my_region my_carrier my_company my_bigball my_manifest; do
    for _c_sbm in "${SELFTEST_ROOT:-}/$_c_sbr"/etc/permissions/*.xml "${SELFTEST_ROOT:-}/$_c_sbr"/etc/sysconfig/*.xml; do
      [ -f "$_c_sbm" ] || continue
      grep -q '<feature[^>]*"android\.hardware\.strongbox_keystore"' "$_c_sbm" 2>/dev/null && _c_sbd=1
      [ -n "$_c_sbh" ] || { grep -q '<unavailable-feature[^>]*"android\.hardware\.strongbox_keystore"' "$_c_sbm" 2>/dev/null && _c_sbh=${_c_sbm#"${SELFTEST_ROOT:-}"}; } || true
    done
  done
fi
case "$_c_sbw:$_c_sbf:$_c_sbx" in
  0:false:0|0::0)
    if [ "$_c_sbp" = 1 ]; then add sb_mask pass "off: StrongBox advertised (pm=1)"
    elif [ -z "$_c_sbp" ]; then add sb_mask warn "off, but the PackageManager feature list could not be read"
    elif [ -n "$_c_sbh" ]; then add sb_mask warn "off, but StrongBox is missing from PackageManager (pm=0), hidden by $_c_sbh"
    elif [ "$_c_sbd" = 1 ]; then add sb_mask warn "off, but StrongBox is missing from PackageManager (pm=0) although the firmware declares it: do a full reboot"
    else add sb_mask na "the firmware does not declare StrongBox, nothing to mask (pm=0)"
    fi ;;
  1:true:1)
    if [ "$_c_sbp" = 1 ]; then add sb_mask warn "on, but PackageManager still lists StrongBox: reboot once more"
    elif [ -z "$_c_sbp" ]; then add sb_mask warn "on, but the PackageManager feature list could not be read"
    else add sb_mask pass "on: Keystore TEE-only, PackageManager without StrongBox"
    fi ;;
  *) add sb_mask warn "switch=$_c_sbw config=${_c_sbf:-?} xml=$_c_sbx: applied at the next reboot" ;;
esac
unset _c_sbw _c_sbf _c_sbx _c_sbp _c_sbl _c_sbd _c_sbh _c_sbr _c_sbm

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
