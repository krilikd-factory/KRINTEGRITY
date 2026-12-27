#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

# features/gms_firstclear.sh — ONE-TIME full clear of Google Play services data.
#
# After the very FIRST KRINTEGRITY fix, Play services still holds the cached
# "device is not certified" verdict from before the attestation was fixed. A
# cache-only refresh (features/gms.sh) does not drop that stored device
# evaluation, so Google Wallet keeps showing the device as non-compliant. A full
# `pm clear com.google.android.gms` forces Play services to re-evaluate from
# scratch on the new attestation — after which Wallet reports
# "phone meets security standards" and card provisioning is allowed.
#
# Cost (why it is first-boot only): a full clear signs every Google account out
# of this device and drops Play services' pairings, so cards must be re-added and
# a Bluetooth/Wear watch re-paired. That is an acceptable ONE-TIME step right
# after install, but NOT on every later fix — which is why the normal pipeline
# uses the safe cache-only refresh and this script runs exactly once, guarded by
# $GMS_FIRSTCLEAR_MARKER. `--force` (the WebUI button) runs it again on demand.

GMS_PKG=com.google.android.gms
: "${GMS_FIRSTCLEAR_MARKER:=$SPECTER_DIR/.gms_firstclear_done}"

_gfc_force=0
[ "${1:-}" = "--force" ] && _gfc_force=1

if [ "$_gfc_force" = "0" ]; then
  # First-rite path: run once ever (marker-gated), only when enabled. Consecration
  # is manual now, so "first rite" = the first time the user runs action.sh with the
  # marker still absent — no SPECTER_FIRST_BOOT requirement.
  if [ "$(cfg_get toggle_firstboot_gms_clear 1)" = "0" ]; then
    log_i "GMS_FIRSTCLEAR" "Disabled by toggle_firstboot_gms_clear; skipping"
    exit 0
  fi
  if [ -f "$GMS_FIRSTCLEAR_MARKER" ]; then
    log_i "GMS_FIRSTCLEAR" "Already done once (marker present); skipping"
    exit 0
  fi
fi

# Make sure the package actually exists before we try to clear it.
if ! pm list packages 2>/dev/null | grep -Fq "package:$GMS_PKG"; then
  log_w "GMS_FIRSTCLEAR" "$GMS_PKG not installed; nothing to clear"
  # still stamp the marker so we do not retry every boot on a GMS-less ROM
  [ "$_gfc_force" = "0" ] && { mkdir -p "$SPECTER_DIR" 2>/dev/null || true; : > "$GMS_FIRSTCLEAR_MARKER" 2>/dev/null || true; }
  exit 0
fi

# Wait until the framework is fully up so am/pm act on a live package manager and
# the subsequent re-attestation happens against a booted system.
_gfc_i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
  _gfc_i=$((_gfc_i + 1))
  [ "$_gfc_i" -ge 90 ] && break
  sleep 1
done
unset _gfc_i

# A network connection lets Play services re-check with Google right after the
# clear; not fatal if absent (it re-evaluates whenever it next goes online).
for _gfc_sec in 1 2 3 4 5 6 7 8 9 10; do check_network 2>/dev/null && break; sleep 1; done
unset _gfc_sec

log_i "GMS_FIRSTCLEAR" "One-time full clear of $GMS_PKG (accounts will be signed out)"

# Stop DroidGuard + GMS processes first so the clear is clean.
for _gfc_pid in $(pgrep -f 'droidguard\|com\.google\.android\.gms\b' 2>/dev/null); do
  kill -9 "$_gfc_pid" 2>/dev/null || true
done
unset _gfc_pid
am force-stop "$GMS_PKG" >/dev/null 2>&1 || true

if pm clear "$GMS_PKG" >/dev/null 2>&1; then
  log_i "GMS_FIRSTCLEAR" "Cleared $GMS_PKG data — Play services will re-attest on next launch"
else
  log_e "GMS_FIRSTCLEAR" "pm clear $GMS_PKG failed"
  # do not stamp the marker on failure, so the next boot retries
  [ "$_gfc_force" = "1" ] && exit 1
  exit 0
fi

# Nudge Play services to come back up so it re-evaluates promptly.
am force-stop "$GMS_PKG" >/dev/null 2>&1 || true

# Stamp the marker so later fixes use the safe cache-only refresh instead.
mkdir -p "$SPECTER_DIR" 2>/dev/null || true
: > "$GMS_FIRSTCLEAR_MARKER" 2>/dev/null || true
log_i "GMS_FIRSTCLEAR" "One-time GMS clear complete; marker stamped"
exit 0
