# shellcheck shell=sh disable=SC2034
#
# One-time migration of the control-plane data dir off the old "specter" name.
#
# Earlier builds kept all state (config, keybox, backups, logs) in
# /data/adb/specter. KRINTEGRITY now uses $SPECTER_DIR (/data/adb/krintegrity),
# so no "specter" folder is left in /data/adb. This moves an existing store
# across on the first upgraded boot/install and is a no-op ever after.
#
# Expects $SPECTER_DIR to be set (from lib/constants.sh, sourced by common.sh).
# Never fails its caller: always returns 0 so a `set -e` boot script is safe.
migrate_data_dir() {
  _mdd_old="/data/adb/specter"
  [ -n "${SPECTER_DIR:-}" ] || { unset _mdd_old; return 0; }
  [ "$_mdd_old" = "$SPECTER_DIR" ] && { unset _mdd_old; return 0; }
  [ -d "$_mdd_old" ] || { unset _mdd_old; return 0; }
  if [ ! -e "$SPECTER_DIR" ]; then
    # Normal upgrade path: atomic rename within /data/adb, else copy + remove.
    if ! mv -f "$_mdd_old" "$SPECTER_DIR" 2>/dev/null; then
      mkdir -p "$SPECTER_DIR" 2>/dev/null || true
      if cp -a "$_mdd_old/." "$SPECTER_DIR/" 2>/dev/null; then
        rm -rf "$_mdd_old" 2>/dev/null || true
      fi
    fi
  else
    # The new dir already exists (re-install, already migrated, or the still-live
    # old module recreated the old dir between flashing and reboot). The new store
    # is authoritative, but copy across any files that exist ONLY in the old dir
    # (no-clobber) so nothing the user changed in that window is silently lost,
    # then drop the old folder.
    if cp -an "$_mdd_old/." "$SPECTER_DIR/" 2>/dev/null; then
      rm -rf "$_mdd_old" 2>/dev/null || true
    fi
  fi
  unset _mdd_old
  return 0
}
