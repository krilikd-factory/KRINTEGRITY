#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — KriPIF advanced-flags editor feed + apply.
#   pif_flags.sh list            -> webroot/json/pif_flags.json (current values)
#   pif_flags.sh set <flag> <0|1>  -> write one flag, then refresh GMS to apply
#
# spoofBuild/spoofProps/spoofVendingBuild live in the active PIF .prop and are
# imported into the unified OMK Zygisk payload. Legacy signature/SDK switches
# are not exposed because this OMK API explicitly rejects them. spoofProvider
# is DIFFERENT: KRINTEGRITY owns it
# through cfg (pif_spoof_provider) + pif_enforce_provider, because a keystore
# provider installed by PIF would override the engine's hardware (keybox) chain
# and break DEVICE/STRONG. So spoofProvider is written via cfg, never sed'd into
# the prop (pif_enforce_provider would revert a direct edit at next boot).
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

OUT="${SPECTER_PIF_FLAGS:-$MODDIR/../webroot/json/pif_flags.json}"
# Order matches the WebUI rows; spoofProvider is read from cfg, the rest from the prop.
PIF_FLAG_NAMES="spoofBuild spoofProps spoofProvider spoofVendingBuild"

_pf_is_flag() {
  for _n in $PIF_FLAG_NAMES; do
    [ "$1" = "$_n" ] && { unset _n; return 0; }
  done
  unset _n
  return 1
}

# The .prop the PIF zygisk lib actually reads: first existing *.prop candidate,
# else the vendored Fork default (created on first write).
_pf_active_prop() {
  if [ -f "$PIF_DIR/custom.pif.prop" ]; then
    printf '%s' "$PIF_DIR/custom.pif.prop"
    return 0
  fi
  for _f in $(pif_prop_candidates 2>/dev/null); do
    case "$_f" in
      *.prop) [ -f "$_f" ] && { printf '%s' "$_f"; return 0; } ;;
    esac
  done
  unset _f
  printf '%s' "$PIF_DIR/custom.pif.prop"
}

_pf_read() {   # $1=flag -> raw value (empty if unset)
  _pfr_f=$(_pf_active_prop)
  if [ -f "$_pfr_f" ]; then
    sed -n "s/^$1=//p" "$_pfr_f" 2>/dev/null | head -1
  fi
  unset _pfr_f
}

_cmd="${1:-list}"
case "$_cmd" in
  list)
    ensure_dir "$(dirname "$OUT")"
    _prov=$(cfg_get pif_spoof_provider 0 2>/dev/null) || _prov=0
    case "$_prov" in 1) _prov=1 ;; *) _prov=0 ;; esac
    {
      printf '{"ok":true,"flags":{'
      _first=1
      for _fl in $PIF_FLAG_NAMES; do
        if [ "$_fl" = spoofProvider ]; then
          _v="$_prov"
        else
          _v=$(_pf_read "$_fl")
          case "$_v" in ""|0) _v=0 ;; *) _v=1 ;; esac
        fi
        [ "$_first" = 1 ] || printf ','
        printf '"%s":%s' "$_fl" "$_v"
        _first=0
      done
      unset _fl _v _first
      printf '}}\n'
    } > "$OUT"
    log_i "PIF_FLAGS" "Wrote flag state"
    echo ok
    ;;
  set)
    _flag="${2:-}"
    _val="${3:-}"
    _pf_is_flag "$_flag" || { log_e "PIF_FLAGS" "unknown flag: $_flag"; echo err; exit 1; }
    case "$_val" in 0|1) ;; *) log_e "PIF_FLAGS" "bad value: $_val"; echo err; exit 1 ;; esac
    if [ "$_flag" = spoofProvider ] && [ "$_val" = "1" ]; then
      log_e "PIF_FLAGS" "spoofProvider is unavailable in the unified OMK payload"
      echo err
      exit 1
    fi
    _pf_f=$(_pf_active_prop)
    ensure_dir "$(dirname "$_pf_f")"
    _pf_tmp="${_pf_f}.new.$$.prop"
    if [ -f "$_pf_f" ]; then
      if ! cp "$_pf_f" "$_pf_tmp" 2>/dev/null; then
        rm -f "$_pf_tmp"
        unset _pf_f _pf_tmp
        echo err
        exit 1
      fi
    elif ! : > "$_pf_tmp"; then
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi

    # Edit a candidate, never the active profile. A rejected OMK import therefore
    # leaves both the on-disk prop and the running OMK profile unchanged.
    if grep -q "^$_flag=" "$_pf_tmp" 2>/dev/null; then
      if ! sed -i "s/^$_flag=.*/$_flag=$_val/" "$_pf_tmp" 2>/dev/null; then
        rm -f "$_pf_tmp"
        unset _pf_f _pf_tmp
        echo err
        exit 1
      fi
    else
      # Guarantee the file ends in a newline before appending, else an imported
      # .prop whose last line has no trailing LF would get the flag glued onto it
      # (MODEL=Pixel 8spoofBuild=1), corrupting both lines. Command substitution
      # strips the trailing LF, so [ -n "$(tail -c 1)" ] is true only when absent.
      if [ -s "$_pf_tmp" ] && [ -n "$(tail -c 1 "$_pf_tmp" 2>/dev/null)" ]; then
        printf '\n' >> "$_pf_tmp" 2>/dev/null || true
      fi
      printf '%s=%s\n' "$_flag" "$_val" >> "$_pf_tmp" 2>/dev/null || true
    fi

    # OMK persists the new options and performs its own safe target refresh.
    # Do not also restart GMS here: two refreshes only add user-visible latency.
    if ! omk_sync_pif_profile "$_pf_tmp" >/dev/null 2>&1; then
      rm -f "$_pf_tmp"
      log_e "PIF_FLAGS" "OMK rejected $_flag=$_val; active prop and OMK profile retained"
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi
    if ! mv -f "$_pf_tmp" "$_pf_f" 2>/dev/null; then
      rm -f "$_pf_tmp"
      log_e "PIF_FLAGS" "OMK accepted $_flag=$_val but activating the prop file failed"
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi
    if [ "$_flag" = spoofProvider ]; then
      # cfg is the single source of truth for subsequent boots. Publish it only
      # after both OMK and the candidate prop have accepted the new value.
      cfg_set pif_spoof_provider 0 2>/dev/null || true
      pif_enforce_provider >/dev/null 2>&1 || true
    fi
    unset _pf_f _pf_tmp
    log_i "PIF_FLAGS" "set $_flag=$_val"
    echo ok
    ;;
  *)
    echo "usage: pif_flags.sh list|set <flag> <0|1>"
    exit 1
    ;;
esac
exit 0
