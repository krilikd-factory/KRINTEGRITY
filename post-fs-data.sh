#!/system/bin/sh
set -e
MODDIR=${0%/*}

. "$MODDIR/lib/common.sh"

# Move state off the legacy /data/adb/specter name before anything reads it.
. "$MODDIR/lib/migrate_data.sh" 2>/dev/null && migrate_data_dir 2>/dev/null || true

detect_root_solution
export ROOT_SOL
log_d "POSTFS" "detected $ROOT_TYPE ($ROOT_SOL), resolving conflicts"
resolve_conflicts
log_d "POSTFS" "conflicts resolved"

# Freeze the requested engine for this boot before any management script reads
# the contract. A WebUI change made during the previous boot becomes active only
# here, so two KeyMint backends can never be started by the same control plane.
ksm_boot_select || log_w "POSTFS" "keystore engine selection/migration was incomplete"

# Seed the shared OMK payload data used by PIF. Its KeyMint-specific trust and
# patch replay runs only when CMK is the selected engine; TEESimulator-RS needs
# no early daemon and keeps its own txt configuration.
[ -f "$MODDIR/features/omk_early.sh" ] && sh "$MODDIR/features/omk_early.sh" 2>/dev/null || true
