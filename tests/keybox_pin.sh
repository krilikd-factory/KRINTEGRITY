#!/bin/sh
# KRINTEGRITY device-binding contract test — headless, no device, no network.
# Run from anywhere: sh tests/keybox_pin.sh
#
# Covers the #46 device-pin levers that are shell-owned (the attestation chain
# itself lives in the prebuilt KriKey engine and is NOT exercised here):
#   A) the keybox pin helpers in lib/keybox.sh (write / read / clear, default
#      state, disabled no-op, deterministic per-device salt), and
#   B) the RootOfTrust <-> profile coherence verdicts in features/selftest.sh
#      (pass when boot-state/patch/boot-hash agree, fail on a real contradiction,
#      warn when a field is unreadable) — flag-only, it must never mutate props.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
fail=0
pass() { echo "  ✓ $1"; }
die()  { echo "  ✗ $1"; fail=1; }

# ------------------------------------------------------------------ A: helpers
echo "== keybox pin helpers (lib/keybox.sh) =="
A=$(mktemp -d)
(
  export CONFIG_DIR="$A/cfg" BACKUP_DIR="$A/bak"
  mkdir -p "$CONFIG_DIR/val" "$BACKUP_DIR"
  ensure_dir() { mkdir -p "$1" 2>/dev/null || true; }
  keybox_is_aosp() { return 1; }   # fixture keybox is NOT the AOSP placeholder
  log_d() { :; }; log_i() { :; }; log_w() { :; }; log_e() { :; }
  cfg_get() { _v=""; [ -f "$CONFIG_DIR/val/$1.val" ] && IFS= read -r _v < "$CONFIG_DIR/val/$1.val" || true; printf '%s' "${_v:-$2}"; }
  cfg_set() { mkdir -p "$CONFIG_DIR/val"; printf '%s' "$2" > "$CONFIG_DIR/val/$1.val"; }
  # Pull the contiguous pin-helper block (enabled..adopt_current) straight from the lib.
  eval "$(awk '/^keybox_pin_enabled\(\) \{/{f=1} f{print} /^keybox_pin_adopt_current\(\) \{/{g=1} g&&/^\}/{f=0;g=0}' "$ROOT/lib/keybox.sh")"

  keybox_pin_enabled && echo "  ✓ pin enabled by default" || { echo "  ✗ pin not enabled by default"; exit 1; }

  s1=$(keybox_device_salt); s2=$(keybox_device_salt)
  { [ -n "$s1" ] && [ "$s1" = "$s2" ]; } && echo "  ✓ device salt is stable ($s1)" || { echo "  ✗ device salt unstable ($s1/$s2)"; exit 1; }
  case "$s1" in ''|*[!0-9]*) echo "  ✗ device salt not numeric"; exit 1 ;; *) echo "  ✓ device salt numeric" ;; esac

  printf 'keybox-bytes' > "$A/kb.xml"
  keybox_pin_write "SER-ABC" "TAKR" "7" "$A/kb.xml"
  [ "$(keybox_pinned_serial)" = "SER-ABC" ] && echo "  ✓ pin write/read serial" || { echo "  ✗ serial mismatch [$(keybox_pinned_serial)]"; exit 1; }
  [ "$(cat "$CONFIG_DIR/val/keybox_pin_source.val")" = "TAKR" ] && echo "  ✓ pin source stored" || echo "  ✗ pin source wrong"
  [ "$(cat "$CONFIG_DIR/val/keybox_pin_version.val")" = "7" ] && echo "  ✓ pin version stored" || echo "  ✗ pin version wrong"
  [ -f "$BACKUP_DIR/keybox.pinned.xml" ] && echo "  ✓ durable keybox copy saved" || { echo "  ✗ no durable keybox copy"; exit 1; }

  keybox_pin_clear
  { [ -z "$(keybox_pinned_serial)" ] && [ ! -f "$BACKUP_DIR/keybox.pinned.xml" ]; } && echo "  ✓ pin clear wipes serial + copy" || { echo "  ✗ pin clear incomplete"; exit 1; }

  # A keybox that does not exist on disk must not pin (nothing to bind to).
  keybox_pin_write "SER-X" "TAKR" "1" "$A/missing.xml"
  [ -z "$(keybox_pinned_serial)" ] && echo "  ✓ missing keybox does not pin" || echo "  ✗ pinned a missing keybox"

  # Disabled => write is a no-op.
  cfg_set toggle_keybox_pin 0
  keybox_pin_write "SER-OFF" "TAKR" "2" "$A/kb.xml"
  [ -z "$(keybox_pinned_serial)" ] && echo "  ✓ disabled pin is a no-op" || echo "  ✗ wrote a pin while disabled"

  # Adopt: bind an already-installed healthy keybox when nothing is pinned yet.
  cfg_set toggle_keybox_pin 1
  keybox_pin_clear
  keybox_cert_validity() { echo valid; }
  decode_keybox_serial() { echo "ADOPT-SER"; }
  printf 'kb' > "$A/kb.xml"
  keybox_pin_adopt_current "$A/kb.xml"
  [ "$(keybox_pinned_serial)" = "ADOPT-SER" ] && echo "  ✓ adopt binds healthy current keybox" || echo "  ✗ adopt failed [$(keybox_pinned_serial)]"
  # Adopt is a no-op once a pin already exists (never overwrites a live pin).
  decode_keybox_serial() { echo "OTHER"; }
  keybox_pin_adopt_current "$A/kb.xml"
  [ "$(keybox_pinned_serial)" = "ADOPT-SER" ] && echo "  ✓ adopt no-op when already pinned" || echo "  ✗ adopt overwrote the pin"
  # Adopt refuses an invalid-cert keybox (never binds a dead one).
  keybox_pin_clear
  keybox_cert_validity() { echo expired; }
  decode_keybox_serial() { echo "EXP"; }
  keybox_pin_adopt_current "$A/kb.xml"
  [ -z "$(keybox_pinned_serial)" ] && echo "  ✓ adopt skips invalid-cert keybox" || echo "  ✗ adopted an invalid keybox"
) || fail=1
rm -rf "$A"

# ------------------------------------------------------------- B: rot_pif verdict
echo "== RootOfTrust <-> profile coherence (features/selftest.sh) =="
B=$(mktemp -d)
# Extract just the rot_pif block (its comment marker up to the final JSON printf).
awk '/RootOfTrust <-> profile coherence \(#46 A\)/{f=1} /^printf .\{.ok/{f=0} f{print}' features/selftest.sh > "$B/block.sh"
[ -s "$B/block.sh" ] && pass "extracted rot_pif block" || die "could not extract rot_pif block"

# rot runs the block with stubbed probes and echoes the single verdict word.
# args: sysPatch vendorPatch vbstate deviceState flashLocked vbmetaDigest trustPatch trustHash pifPatch
# Probe values reach the stubs via P_* env vars so positional args never collide.
rot() {
  cat > "$B/run.sh" <<'EOF'
PASS=0; WARN=0; FAIL=0; CHECKS=""; VERDICT=""
add() { VERDICT="$2"; }
detect_keystore_manager() { :; }
cfg_get() { case "$1" in
  toggle_prop_handler) printf '%s' "${C_PH:-$2}";;
  toggle_boot_state_props) printf '%s' "${C_BS:-$2}";;
  *) printf '%s' "$2";;
esac; }
ksm_get_trust_field() { case "$1" in security_patch) printf '%s' "$P_TP";; vb_hash) printf '%s' "$P_TH";; esac; }
getprop() {
  case "$1" in
    ro.build.version.security_patch) printf '%s' "$P_SYS";;
    ro.vendor.build.security_patch)  printf '%s' "$P_VEN";;
    ro.boot.verifiedbootstate)       printf '%s' "$P_VBS";;
    ro.boot.vbmeta.device_state)     printf '%s' "$P_DS";;
    ro.boot.flash.locked)            printf '%s' "$P_FL";;
    ro.boot.vbmeta.digest)           printf '%s' "$P_DIG";;
  esac
}
pif_prop_candidates() { printf '%s\n' "$PIF_FILE"; }
printf 'SECURITY_PATCH=%s\n' "$P_PIF" > "$PIF_FILE"
set -e
. "$BLOCK"
printf '%s' "$VERDICT"
EOF
  P_SYS="$1" P_VEN="$2" P_VBS="$3" P_DS="$4" P_FL="$5" P_DIG="$6" P_TP="$7" P_TH="$8" P_PIF="$9" \
    C_PH="${C_PH:-}" C_BS="${C_BS:-}" \
    PIF_FILE="$B/pif.prop" BLOCK="$B/block.sh" sh "$B/run.sh"
}

expect() { # label expected  sysP venP vbs ds fl dig trustP trustH pifP
  _lbl="$1"; _exp="$2"; shift 2
  _got=$(rot "$@")
  [ "$_got" = "$_exp" ] && pass "$_lbl → $_got" || die "$_lbl expected $_exp got ${_got:-<empty>}"
}

H=abcdef01abcdef01
expect "coherent"        pass "2025-11-05" "2025-11-05" green  locked   1 "$H" "2025-11-05" "$H" "2025-11-05"
expect "unlocked boot"   fail "2025-11-05" "2025-11-05" orange unlocked 0 "$H" "2025-11-05" "$H" "2025-11-05"
expect "first boot"      warn "" "" "" "" "" "" "" "" ""
# PIF-profile patch vs system patch is an internal config, not a detector-observable
# prop, and drifts benignly (profile older than a freshly-patched build) -> NOT flagged.
expect "pif drift ignored" pass "2025-11-05" "2025-11-05" green  locked   1 "$H" "2025-11-05" "$H" "2025-10-05"
# sys!=vendor is a normal OEM state -> soft drift (warn), never a hard contradiction.
expect "sys!=vendor"     warn "2025-11-05" "2025-09-05" green  locked   1 "$H" "2025-11-05" "$H" "2025-11-05"
# vb_hash != vbmeta.digest must NOT fail: the engine owns vb_hash; a live detector
# confirmed the attested boot hash matches the prop, so the check is gone entirely.
expect "vbhash differs"  pass "2025-11-05" "2025-11-05" green  locked   1 "DEADBEEF00000000" "2025-11-05" "$H" "2025-11-05"
# [trust].security_patch drift from system is internal, not observable -> NOT flagged.
expect "engine patch ignored" pass "2025-11-05" "2025-11-05" green  locked   1 "$H" "2099-01-01" "$H" "2025-11-05"
# prop handler OFF: module does not own boot-state -> raw unlocked values are NOT a fail.
C_PH=0 expect "prop-handler off" pass "2025-11-05" "2025-11-05" orange unlocked 0 "$H" "2025-11-05" "$H" "2025-11-05"
rm -rf "$B"

echo
if [ "$fail" -eq 0 ]; then echo "ALL PIN TESTS PASSED"; exit 0; else echo "PIN TESTS FAILED"; exit 1; fi
