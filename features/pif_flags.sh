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

# Exclusive lock for "set". The owner writes its pid into a private file first
# and then hard-links it to the lock name: link(2) fails atomically when the name
# exists, and the lock appears already holding the pid, so a live owner's lock is
# never empty (mkdir is avoided: uutils mkdir can report success to two racing
# callers). A lock left by a dead owner is reclaimed; a live owner is waited for.
_PF_LOCK="$SPECTER_DIR/.lock/pif_flags"
_pf_lock_take() {
  mkdir -p "$SPECTER_DIR/.lock" 2>/dev/null || [ -d "$SPECTER_DIR/.lock" ] || return 1
  _pfl_own="$_PF_LOCK.$$"
  printf '%s' "$$" > "$_pfl_own" 2>/dev/null || { rm -f "$_pfl_own"; unset _pfl_own; return 1; }
  _pfl_n=0
  _pfl_empty=0
  while ! ln "$_pfl_own" "$_PF_LOCK" 2>/dev/null; do
    _pfl_pid=$(cat "$_PF_LOCK" 2>/dev/null || true)
    if [ -n "$_pfl_pid" ] && ! kill -0 "$_pfl_pid" 2>/dev/null; then
      rm -f "$_PF_LOCK" 2>/dev/null || true
      continue
    fi
    # A linked lock always carries its owner's pid. An empty lock can only be a
    # leftover of an older writer (or a truncated file); it is reclaimed once it
    # has stayed empty across three polls.
    if [ -z "$_pfl_pid" ]; then
      _pfl_empty=$((_pfl_empty + 1))
      [ "$_pfl_empty" -ge 3 ] && { rm -f "$_PF_LOCK" 2>/dev/null || true; _pfl_empty=0; continue; }
    else
      _pfl_empty=0
    fi
    _pfl_n=$((_pfl_n + 1))
    [ "$_pfl_n" -ge 30 ] && { rm -f "$_pfl_own"; unset _pfl_n _pfl_pid _pfl_empty _pfl_own; return 1; }
    sleep 1
  done
  rm -f "$_pfl_own"
  unset _pfl_n _pfl_pid _pfl_empty _pfl_own
}
_pf_lock_release() {
  rm -f "$_PF_LOCK.$$" 2>/dev/null
  [ "$(cat "$_PF_LOCK" 2>/dev/null || true)" = "$$" ] && rm -f "$_PF_LOCK" 2>/dev/null
  return 0
}

# Undo a provider cfg change when a later step of the same "set" fails.
_pf_restore_provider() {
  [ -n "${1:-}" ] || return 0
  cfg_set pif_spoof_provider "$1" 2>/dev/null || true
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
    # Serialize the whole read-modify-write. The WebUI can toggle different flags
    # concurrently; without this, two candidates copied from the same old prop
    # would each publish one change and the later rename would drop the other.
    _pf_lock_take || {
      log_e "PIF_FLAGS" "timed out waiting for the PIF flag lock"
      echo err
      exit 1
    }
    trap '_pf_lock_release' EXIT

    # spoofProvider is owned by cfg and mirrored into the prop only by
    # pif_enforce_provider. Persist cfg first and verify it; a failed write must
    # not report ok or let enforcement re-publish the previous value afterwards.
    _pf_prov_prev=""
    if [ "$_flag" = spoofProvider ]; then
      _pf_prov_prev=$(cfg_get pif_spoof_provider 0 2>/dev/null) || _pf_prov_prev=0
      if ! cfg_set pif_spoof_provider "$_val" 2>/dev/null ||
         [ "$(cfg_get pif_spoof_provider "" 2>/dev/null || true)" != "$_val" ]; then
        log_e "PIF_FLAGS" "could not persist pif_spoof_provider=$_val; nothing changed"
        echo err
        exit 1
      fi
    fi

    _pf_f=$(_pf_active_prop)
    ensure_dir "$(dirname "$_pf_f")"
    _pf_tmp="${_pf_f}.new.$$.prop"
    if [ -f "$_pf_f" ]; then
      if ! cp "$_pf_f" "$_pf_tmp" 2>/dev/null; then
        rm -f "$_pf_tmp"
        _pf_restore_provider "$_pf_prov_prev"
        unset _pf_f _pf_tmp
        echo err
        exit 1
      fi
    elif ! : > "$_pf_tmp"; then
      _pf_restore_provider "$_pf_prov_prev"
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi

    # Edit a candidate, never the active profile. A rejected OMK import therefore
    # leaves both the on-disk prop and the running OMK profile unchanged.
    # spoofProvider is never sed'd here (see header); the import copy forces it to
    # 0 and pif_enforce_provider mirrors the verified cfg value afterwards.
    if [ "$_flag" = spoofProvider ]; then
      :
    elif grep -q "^$_flag=" "$_pf_tmp" 2>/dev/null; then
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
      _pf_restore_provider "$_pf_prov_prev"
      log_e "PIF_FLAGS" "OMK rejected $_flag=$_val; active prop and OMK profile retained"
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi
    if ! mv -f "$_pf_tmp" "$_pf_f" 2>/dev/null; then
      rm -f "$_pf_tmp"
      _pf_restore_provider "$_pf_prov_prev"
      # OMK already runs the candidate. Put it back on the profile that is still
      # active on disk, so the prop, cfg and OMK agree on the previous state.
      if [ -f "$_pf_f" ] && omk_sync_pif_profile "$_pf_f" >/dev/null 2>&1; then
        log_e "PIF_FLAGS" "activating the prop for $_flag=$_val failed; OMK re-imported the active prop"
      else
        log_e "PIF_FLAGS" "activating the prop for $_flag=$_val failed and OMK could not re-import the active prop; OMK keeps $_flag=$_val until the next import"
      fi
      unset _pf_f _pf_tmp
      echo err
      exit 1
    fi
    if [ "$_flag" = spoofProvider ]; then
      # cfg already holds the verified value, so enforcement mirrors exactly what
      # the OMK import accepted (the import copy always carries spoofProvider=0).
      pif_enforce_provider >/dev/null 2>&1 || true
    fi
    unset _pf_prov_prev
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
