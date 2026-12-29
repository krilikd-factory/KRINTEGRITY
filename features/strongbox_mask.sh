#!/system/bin/sh
# StrongBox feature mask (owner toggle: cfg toggle_mask_strongbox, default 0 since V3).
#
# When enabled, the attestation engine skips the OPTIONAL StrongBox KeyMint and
# reports TEE-only. On a device whose single keybox is reused for both TEE and
# StrongBox, advertising StrongBox exposes a duplicate/absent StrongBox
# intermediate (detectors flag "multi-key matrix" / "no StrongBox intermediate").
# TEE-backed attestation still yields STRONG, so masking removes those two
# findings at the cost of the (already illegitimate) StrongBox claim.
#
# Two halves, both following the switch (default OFF since V3):
#  - Keystore: [main].mask_strongbox_feature, read by OMK keymint (TEE-only).
#  - PackageManager: Android's own <unavailable-feature> entry in the module's
#    system/etc/permissions (lib/keystore.sh: sbmask_overlay_sync), applied by
#    SystemConfig at its normal time. V2 did this with a Zygisk DEX helper that
#    built SystemConfig in system_server ahead of the framework and changed the
#    screen's colour rendering on ColorOS/OxygenOS; the V3 payload ignores the
#    field, so system_server is never touched.
# Applied here on the rite and by features/omk_early.sh on every boot before the
# module mount and zygote, so a change takes effect after a reboot. VINTF XML and vendor ServiceManager are
# deliberately left untouched, so complete detector clearance is not guaranteed.
# The default is seeded only when no saved toggle exists, so an explicit owner
# choice is never clobbered.
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

detect_keystore_manager

ksm_available || {
  log_w "STRONGBOX" "No keystore engine (KriKey) data dir yet — StrongBox mask skipped"
  exit 0
}

if [ "$(cfg_get toggle_mask_strongbox 0)" = "1" ]; then
  sbmask_overlay_sync 1 || log_w "STRONGBOX" "PackageManager overlay could not be written"
  if ksm_set_trust_field mask_strongbox_feature true; then
    log_i "STRONGBOX" "StrongBox masked — engine reports TEE-only"
  else
    log_w "STRONGBOX" "Failed to set StrongBox mask"
    exit 1
  fi
else
  # Off: ensure StrongBox is advertised (reverts a previous mask). Best-effort.
  sbmask_overlay_sync 0 || true
  ksm_set_trust_field mask_strongbox_feature false || true
  log_i "STRONGBOX" "StrongBox mask off — default advertisement"
fi
