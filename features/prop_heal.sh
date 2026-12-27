#!/system/bin/sh
# prop_heal.sh — rebuild (defragment) the system_prop property area at boot so
# resetprop tombstones ("empty leaves") left by early-boot property churn (the
# ROM and/or the keystore engine) leave NO detector signature.
#
# Verified on-device (CPH2745): a single
#   resetprop -c u:object_r:system_prop:s0
# cleared Honeypot D3 prop_area_integrity (paEmptyLeaves 2->0, paTombstoneAreas
# 1->0, "0 resetprop") and Duck "Custom ROM" (-> CLEAR) + "System Properties"
# (-> INFO/Clean). `-c` WITHOUT --force rebuilds ONLY an area the tool deems
# abnormal, so on a clean area this is a harmless no-op; live props keep their
# values, no reboot is needed, and it is invisible to apps and to real Play
# Integrity (which does not inspect prop-area holes).
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

[ "$(cfg_get toggle_prop_heal 1)" = "0" ] && exit 0

# Wait for userspace to settle (boot_completed) so the engine has finished its
# attestation property work before we rebuild; bounded so a boot is never hung.
_i=0
while [ "$(resetprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$_i" -lt 90 ]; do
  sleep 2
  _i=$((_i + 1))
done
sleep 10
unset _i

# Rebuild the context detectors flag, only if abnormal (no --force).
if resetprop -c u:object_r:system_prop:s0 2>/dev/null; then
  log_i "PROP_HEAL" "system_prop checked (rebuilt if abnormal; tombstones healed)"
else
  log_i "PROP_HEAL" "system_prop heal skipped (resetprop -c unavailable or failed)"
fi
