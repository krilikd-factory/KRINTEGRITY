#!/system/bin/sh
# Manage the optional, independently provisioned StrongBox keybox.
# The ordinary TEE keybox and its pin/catalog state are never modified.
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

_action="${1:-}"
detect_keystore_manager
[ "$KSM" = "omk" ] || die "StrongBox keybox override requires the OMK engine"
ksm_available || die "No OMK data directory found"
_keymint=$(omk_keymint_bin) || die "Bundled OMK keymint helper is unavailable"
_sb_file="$OMK_DIR/keybox_strongbox.xml"

case "$_action" in
  import)
    [ "$#" -eq 2 ] || die "Usage: strongbox_keybox.sh import <keybox.xml>"
    _src="${2:-}"
    [ -n "$_src" ] && [ -f "$_src" ] || die "StrongBox keybox XML was not found"
    [ ! -L "$_src" ] || die "StrongBox keybox source must be a regular file, not a symlink"
    "$_keymint" --webui-install-strongbox-keybox-file "$_src" || {
      die "OMK rejected the StrongBox keybox; the previous override and TEE keybox were left unchanged"
    }
    chmod 0600 "$_sb_file" 2>/dev/null || true
    chown 1017:1017 "$_sb_file" 2>/dev/null || true
    restorecon "$_sb_file" 2>/dev/null || true
    log_i "STRONGBOX_KEYBOX" "Independent StrongBox keybox installed and validated"
    if [ "$(cfg_get toggle_mask_strongbox 1)" = "1" ]; then
      log_w "STRONGBOX_KEYBOX" "StrongBox mask is still enabled; disable it and reboot to use the dedicated keybox"
    fi
    ;;
  remove)
    [ "$#" -eq 1 ] || die "Usage: strongbox_keybox.sh remove"
    "$_keymint" --webui-remove-strongbox-keybox || die "Failed to remove the StrongBox keybox override"
    log_i "STRONGBOX_KEYBOX" "StrongBox override removed; StrongBox now follows the TEE keybox"
    ;;
  *)
    die "Usage: strongbox_keybox.sh import <keybox.xml> | remove"
    ;;
esac

# Refresh both the detailed SB object and the combined WebUI snapshot. This is
# deliberately not a network-forced check: native import validation is complete.
sh "$MODDIR/keybox_info.sh" >/dev/null 2>&1 || true
write_webui_state 2>/dev/null || true
unset _action _src _keymint _sb_file
echo "ok"
exit 0
