#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"


if [ -d "$CONFIG_DIR" ]; then
    rm -rf "$CONFIG_DIR" 2>/dev/null
    log_i "UNINSTALL" "Removed $CONFIG_DIR"
fi

# Restore persisted props, format: restore|prop_name|prop_value
if [ -f "$SPECTER_DIR/persist_backup.txt" ]; then
  while IFS='|' read -r _pr_cmd _pr_name _pr_val; do
    [ "$_pr_cmd" = "restore" ] || continue
    [ -n "$_pr_name" ] || continue
    resetprop -n -p "$_pr_name" "$_pr_val" 2>/dev/null || true
    log_d "UNINSTALL" "Restored prop: $_pr_name"
  done < "$SPECTER_DIR/persist_backup.txt"
  rm -f "$SPECTER_DIR/persist_backup.txt" 2>/dev/null
  log_i "UNINSTALL" "All persistent props restored"
fi

# Clean up any persist props the module may have set or deleted
for _pr in \
  persist.sys.entryhooks_enabled \
  persist.sys.pixelprops.gms \
  persist.sys.pixelprops.gapps \
  persist.sys.pixelprops.google \
  persist.sys.pixelprops.pi \
  persist.sys.spoof.gms \
  persist.sys.pihooks.disable.gms; do
  resetprop -p --delete "$_pr" 2>/dev/null || true
done
while IFS= read -r _pr; do
  [ -z "$_pr" ] && continue
  resetprop -p --delete "$_pr" 2>/dev/null || true
done << PROPS
$(getprop 2>/dev/null | grep -E "(pixelprops|pihooks)" | sed "s/^\[\(.*\)\]:.*/\1/" || true)
PROPS

# Restore conflict backups, return renamed scripts to their modules
if [ -f "$SPECTER_DIR/conflict_backups.txt" ]; then
  while IFS= read -r _bak_path; do
    [ -z "$_bak_path" ] && continue
    if [ -f "${_bak_path}.bak" ]; then
      mv "${_bak_path}.bak" "$_bak_path" 2>/dev/null || true
      log_i "UNINSTALL" "Restored conflict backup: $_bak_path"
    fi
  done < "$SPECTER_DIR/conflict_backups.txt"
  rm -f "$SPECTER_DIR/conflict_backups.txt" 2>/dev/null
  log_i "UNINSTALL" "All conflict backups restored"
fi

# The engines are vendored inside this module (no sibling modules), so the
# manager removes them with modules/krintegrity itself. What lives outside the
# module dir — the PIF stash and the engine data dirs — is taken down in the
# monolith teardown at the end of this script.

# Clean up all log files and data files
rm -rf "$SPECTER_DIR/log" 2>/dev/null || rm -f "$SPECTER_DIR/log"/*.log "$SPECTER_DIR/log"/*.gz 2>/dev/null || true
rm -f "$SPECTER_DIR/.first_boot_pending" 2>/dev/null || true
rm -f "$SPECTER_DIR/vbmeta_digest" "$SPECTER_DIR/app_labels.json" 2>/dev/null || true

rm -rf "$SPECTER_DIR/backup" 2>/dev/null || true

# Clean up scheduler PID
if [ -f "$SPECTER_DIR/scheduler.pid" ]; then
  _sched_pid=$(cat "$SPECTER_DIR/scheduler.pid" 2>/dev/null || echo "")
  [ -n "$_sched_pid" ] && kill "$_sched_pid" 2>/dev/null || true
  rm -f "$SPECTER_DIR/scheduler.pid"
fi

# Clean up scheduler task data
rm -rf "$SPECTER_DIR/scheduler_tasks" 2>/dev/null
rm -f "$SPECTER_DIR/.inotify_handler.sh" 2>/dev/null
rm -f "$SPECTER_DIR/auto_known_packages.txt" "$SPECTER_DIR/auto_scan_tmp.txt" "$SPECTER_DIR"/.auto_target_* 2>/dev/null

# Clean up legacy loop PID files
for _pid_key in loop_prop_handler.pid loop_keybox_info.pid auto_target.pid; do
  _pid_path="$SPECTER_DIR/$_pid_key"
  if [ -f "$_pid_path" ]; then
    _old_pid=$(cat "$_pid_path" 2>/dev/null || echo "")
    [ -n "$_old_pid" ] && kill "$_old_pid" 2>/dev/null || true
    rm -f "$_pid_path"
  fi
done
unset _pid_key _pid_path _old_pid

# --- Monolith teardown --------------------------------------------------------
# The vendored engines and the PIF stash live OUTSIDE this module's dir, so the
# manager's own removal of modules/krintegrity does not take them with it.
# Keep the CURRENT Play Integrity profile first: the user may have changed it
# through the WebUI since the last install, and the live copy is in the stash
# (not in $SPECTER_DIR/pif, which only holds the install-time snapshot), so the
# next install restores what they last had. The file list is PIF_CFG_FILES in
# customize.sh. Then remove the PIF config stash, both engine data dirs, and any
# sibling modules a past install may still have left behind.
_pif_stash="$MODULES_BASE/playintegrityfork"
if [ -d "$_pif_stash" ]; then
  mkdir -p "$SPECTER_DIR/pif" 2>/dev/null || true
  for _f in custom.pif.json custom.pif.prop custom.app_replace_list.txt pif.json autopif.json \
    skipaddprop skipdelprop skipmatchdevice skippersistprop; do
    [ -f "$_pif_stash/$_f" ] && cp -af "$_pif_stash/$_f" "$SPECTER_DIR/pif/$_f" 2>/dev/null || true
  done
  log_i "UNINSTALL" "Current KriPIF profile kept for the next install"
fi
unset _pif_stash _f
rm -rf "$MODULES_BASE/playintegrityfork" "${MODULES_BASE}_update/playintegrityfork" 2>/dev/null || true
[ -n "$TRICKY_DIR" ] && rm -rf "$TRICKY_DIR" 2>/dev/null || true
[ -n "$TEESIM_DIR" ] && rm -rf "$TEESIM_DIR" 2>/dev/null || true
for _old in tricky_store teesim TA_utl; do
  rm -rf "$MODULES_BASE/$_old" "${MODULES_BASE}_update/$_old" 2>/dev/null || true
done
unset _old
log_i "UNINSTALL" "Monolith engine + KriPIF stash removed"

exit 0
