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
# Applied during the rite (action.sh). The switch belongs to [main]; the writer
# verifies the persisted value. The unified OMK Zygisk payload loads an in-memory
# DEX helper and removes StrongBox directly from SystemConfig's singleton feature
# map in system_server, without LSPlant/Dobby or ART method hooks. Default OFF
# since V3: the helper calls SystemConfig.getInstance() when system_server
# specializes, before SystemServer.main, so the singleton is built ahead of the
# framework; on ColorOS/OxygenOS that went with a change of the screen's colour
# rendering after V2. The owner opts IN from the WebUI (Engine -> StrongBox level).
# features/omk_early.sh brings config.toml in line with the switch before zygote. VINTF XML and vendor ServiceManager are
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
  if ksm_set_trust_field mask_strongbox_feature true; then
    log_i "STRONGBOX" "StrongBox masked — engine reports TEE-only"
  else
    log_w "STRONGBOX" "Failed to set StrongBox mask"
    exit 1
  fi
else
  # Off: ensure StrongBox is advertised (reverts a previous mask). Best-effort.
  ksm_set_trust_field mask_strongbox_feature false || true
  log_i "STRONGBOX" "StrongBox mask off — default advertisement"
fi
