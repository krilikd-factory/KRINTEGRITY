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

# OMK keystore engine: seed its data dir and replay the synced security-patch /
# vbmeta.digest props BEFORE the Android framework starts caching them, so the
# attestation and the system properties a verifier reads stay in agreement.
[ -f "$MODDIR/features/omk_early.sh" ] && sh "$MODDIR/features/omk_early.sh" 2>/dev/null || true
