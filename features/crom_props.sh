#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

[ "$(cfg_get toggle_rom_fingerprint 1)" = "0" ] && exit 0
[ "$(cfg_get toggle_custom_rom_props 0)" = "0" ] && exit 0

log_i "CROM_PROPS" "Cleaning custom ROM props"

_crom="lineage|infinity|evolution|crdroid|arrow|mistos|axion|pixelos|rising|lunaris|halcyon|havoc|alphadroid|avium|bliss|calyx|derpfest|graphene|lmodroid|lumine|matrixx|superior|clover|yaap"
_cleaned=0

# Neutralise custom-ROM props IN PLACE (empty value) instead of `resetprop --delete`:
# a deleted prop leaves an empty leaf (tombstone) in the system_prop area that
# integrity detectors flag as a hard resetprop signature. An in-place patch keeps
# the trie node (no hole) and still clears the ROM-identifying value.
# Match the prop NAME only (extract name first, THEN grep): grepping the whole
# `resetprop` line also matches the VALUE field, so an unrelated prop whose value
# merely contains a ROM word (a cursor theme "...rising...", a ringtone "Bliss.ogg")
# would be wrongly blanked. Name-first keeps the sweep to genuine ROM-named props.
# Anchor each ROM word to a name-component boundary (start, or a `.` `_` `-`): a
# short word like "arrow" then matches `ro.arrow.*` / `ro.arrowos.*` but NOT an
# unrelated name that merely contains it (e.g. a `...narrowband...` prop). An
# unanchored substring grep would still blank unrelated props.
_props=$(resetprop 2>/dev/null | cut -d'[' -f2 | cut -d']' -f1 | grep -iE "(^|[._-])($_crom)" || true)
for _prop in $_props; do
  [ -z "$_prop" ] && continue
  [ -z "$(resetprop "$_prop" 2>/dev/null)" ] && continue
  resetprop -n "$_prop" "" 2>/dev/null || true
  _cleaned=$((_cleaned + 1))
done
unset _prop _props

_rm=$(resetprop ro.modversion 2>/dev/null || echo "")
[ -n "$_rm" ] && resetprop -n "ro.modversion" "" 2>/dev/null && _cleaned=$((_cleaned + 1))
unset _rm

if [ "$_cleaned" -gt 0 ]; then
  log_i "CROM_PROPS" "Cleaned $_cleaned custom ROM props"
else
  log_i "CROM_PROPS" "No custom ROM props found"
fi
unset _cleaned _crom
