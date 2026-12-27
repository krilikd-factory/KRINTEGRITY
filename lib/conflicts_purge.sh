# shellcheck shell=sh
# Install-time conflict purge for the KRINTEGRITY monolith.
#
# purge_conflicting_modules() removes competing keystore / TEE / Play-Integrity
# modules (known ids PLUS a heuristic by id/display-name that catches renamed or
# unknown variants) and cleans ONLY traces that are clearly foreign. It NEVER
# touches the paths KRINTEGRITY reuses — $TRICKY_DIR (keybox/target/patch),
# /data/adb/pif.json|pif.prop, $OMK_DIR, $OMK_RESTART_DIR, $SPECTER_DIR, the
# playintegrityfork stash, or the root managers (ksu/ap/magisk/zygisksu).
#
# Lives in its own file so it can be unit-tested headlessly (tests/monolith_smoke.sh).
# Expects in the environment: MODULES_DIR, TEESIM_DIR and a ui_print() function.

# Remove one module id (and its staged _update), unless it is protected.
_kri_purge_mod() { # $1 = module id; uses globals _kri_keep, MODULES_DIR, _kri_removed
  case "$_kri_keep" in *" $1 "*) return 0 ;; esac
  for _od in "$MODULES_DIR/$1" "${MODULES_DIR}_update/$1"; do
    if [ -d "$_od" ]; then
      rm -rf "$_od" 2>/dev/null && { ui_print "  ✕ removed conflicting module: $1"; _kri_removed=$((_kri_removed + 1)); }
    fi
  done
}

purge_conflicting_modules() {
  # Module ids that must survive whatever any heuristic says.
  _kri_keep=" krintegrity playintegrityfork "

  # Exact conflict ids — competing keystore/TEE engines, PIF forks and addons.
  _kri_conflict_ids="tricky_store trickystore oh_my_keymint custommykeymint keymint teesim TA_utl TA_enhanced tsupport tsupport-advance Yurikey yurikey sensitive_props integritybox playintegrityfix safetynet-fix safetynet_fix"

  _kri_removed=0

  # 1) exact ids
  for _cid in $_kri_conflict_ids; do _kri_purge_mod "$_cid"; done

  # 2) heuristic sweep by id/name (the stash carries no module.prop, so it is skipped).
  #    The id and the display name are matched SEPARATELY, never concatenated: gluing
  #    them let a benign pair cross-match (id "tricky_launcher" + name "Super Store"
  #    → "tricky_launcher super store" hit "*tricky*store*" and deleted an unrelated
  #    module). Now a module is purged only when its id OR its name matches on its
  #    own — renamed variants are still caught by whichever field carries the token.
  if [ -d "$MODULES_DIR" ]; then
    for _mp in "$MODULES_DIR"/*/module.prop; do
      [ -f "$_mp" ] || continue
      _mid=$(sed -n 's/^id=//p' "$_mp" 2>/dev/null | head -n1)
      [ -n "$_mid" ] || continue
      case "$_kri_keep" in *" $_mid "*) continue ;; esac
      _mname=$(sed -n 's/^name=//p' "$_mp" 2>/dev/null | head -n1)
      _idl=$(printf '%s' "$_mid"   | tr 'A-Z' 'a-z')
      _nml=$(printf '%s' "$_mname" | tr 'A-Z' 'a-z')
      _hit=0
      case "$_idl" in
        *tricky*store*|*trickystore*|*keymint*|*teesim*|*tee?simulator*|*tsupport*|*yurikey*|*integritybox*|*playintegrityfix*|*safetynet*fix*|*sensitive?props*|*tricky?addon*) _hit=1 ;;
      esac
      if [ "$_hit" = 0 ]; then
        case "$_nml" in
          *tricky*store*|*trickystore*|*keymint*|*teesim*|*tee?simulator*|*tsupport*|*yurikey*|*integritybox*|*playintegrityfix*|*safetynet*fix*|*sensitive?props*|*tricky?addon*) _hit=1 ;;
        esac
      fi
      [ "$_hit" = 1 ] && _kri_purge_mod "$_mid"
    done
  fi

  # 3) clean clearly-foreign DATA traces (never the paths KRINTEGRITY reuses).
  for _ft in "$TEESIM_DIR"; do
    [ -n "$_ft" ] && [ -d "$_ft" ] && rm -rf "$_ft" 2>/dev/null && ui_print "  ✕ cleaned foreign trace: $_ft"
  done

  [ "$_kri_removed" -gt 0 ] && ui_print "- Purged $_kri_removed conflicting module(s) — KRINTEGRITY stands alone"
  KRI_PURGED_COUNT=$_kri_removed
  unset _od _cid _mp _mid _mname _probe _ft _kri_conflict_ids _kri_keep _kri_removed
}
