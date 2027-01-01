# shellcheck shell=ksh
# Live integrity state: one place that decides what the main card, the module card and the
# Google data actions may claim. Everything here is measured now; what cannot be measured is
# reported as unknown, never as a pass.

: "${INTEGRITY_GOOGLE:=$SPECTER_DIR/google_verdict}"
: "${INTEGRITY_GOOGLE_TTL:=43200}"
: "${INTEGRITY_PROC:=/proc}"

_int_md5() { { md5sum "$1" 2>/dev/null || toybox md5sum "$1" 2>/dev/null; } | cut -d' ' -f1; }

_int_pif_file() {
  pif_prop_candidates 2>/dev/null | while IFS= read -r _ipf; do
    [ -f "$_ipf" ] && { printf '%s' "$_ipf"; break; }
  done
}

# Identity of what Google was asked about. A verdict read for another keybox, fingerprint or
# patch says nothing about the current one.
integrity_inputs_id() {
  _iid_pif=$(_int_pif_file)
  printf '%s-%s-%s' "$(_int_md5 "$KSM_KEYBOX")" "$([ -n "$_iid_pif" ] && _int_md5 "$_iid_pif")" \
    "$(ksm_get_security_patch 2>/dev/null || true)"
  unset _iid_pif
}

# running | starting | stopped. CMK "running" needs both daemons and the
# payload mapped in live keystore2. TEESimulator-RS has no OMK pidfiles: its
# own app_process/supervisor lifecycle is measured instead.
integrity_engine_state() {
  if [ "${KSM:-omk}" = trickystore ]; then
    if pidof TEESimulator >/dev/null 2>&1 || pgrep -f 'org.matrix.TEESimulator.App' >/dev/null 2>&1; then
      printf running
      return 0
    fi
    _ies_p=$(cat "$SPECTER_DIR/tee-launch.pid" 2>/dev/null) || _ies_p=""
    case "$_ies_p" in ''|*[!0-9]*) _ies_p="" ;; esac
    if [ -n "$_ies_p" ] && kill -0 "$_ies_p" 2>/dev/null &&
       tr '\0' ' ' < "$INTEGRITY_PROC/$_ies_p/cmdline" 2>/dev/null | grep -q 'engine_start.sh'; then
      unset _ies_p
      printf starting
      return 0
    fi
    unset _ies_p
    printf stopped
    return 0
  fi

  _ies_alive=0
  for _ies_f in keymint-daemon.pid injector-daemon.pid; do
    _ies_p=$(cat "$OMK_RESTART_DIR/$_ies_f" 2>/dev/null) || _ies_p=""
    case "$_ies_p" in ''|*[!0-9]*) continue ;; esac
    [ -r "$INTEGRITY_PROC/$_ies_p/cmdline" ] || continue
    tr '\0' ' ' < "$INTEGRITY_PROC/$_ies_p/cmdline" 2>/dev/null | grep -qF /daemon && _ies_alive=$((_ies_alive + 1))
  done
  if [ "$_ies_alive" -lt 2 ]; then
    unset _ies_alive _ies_f _ies_p; printf stopped; return 0
  fi
  _ies_state=starting
  _ies_ks=$(pidof keystore2 2>/dev/null | cut -d' ' -f1)
  if [ -n "$_ies_ks" ] && { pidof keymint || pgrep -f "/keymint"; } >/dev/null 2>&1 && [ -r "$INTEGRITY_PROC/$_ies_ks/maps" ]; then
    _ies_id=$(awk -v p="$_ies_ks" '$1 == p && $2 != "" { i = $2 } END { print i }' "$OMK_RESTART_DIR/injector.payload" 2>/dev/null)
    if [ -n "$_ies_id" ] && grep -qF "$_ies_id" "$INTEGRITY_PROC/$_ies_ks/maps" 2>/dev/null; then
      _ies_state=running
    elif grep -qF "/inject" "$INTEGRITY_PROC/$_ies_ks/maps" 2>/dev/null; then
      _ies_state=running
    fi
  fi
  printf '%s' "$_ies_state"
  unset _ies_alive _ies_f _ies_p _ies_state _ies_ks _ies_id
}

# Sets IG_BASIC IG_DEVICE IG_STRONG IG_TS when a Google verdict exists, is younger than 12 h
# and belongs to the current keybox, fingerprint and patch. Returns 1 otherwise.
integrity_google_load() {
  IG_BASIC=""; IG_DEVICE=""; IG_STRONG=""; IG_TS=0
  [ -f "$INTEGRITY_GOOGLE" ] || return 1
  read -r _igl_ts _igl_b _igl_d _igl_s _igl_id < "$INTEGRITY_GOOGLE" 2>/dev/null || return 1
  case "$_igl_ts" in ''|*[!0-9]*) return 1 ;; esac
  _igl_age=$(( $(date +%s) - _igl_ts ))
  [ "$_igl_age" -ge 0 ] && [ "$_igl_age" -lt "$INTEGRITY_GOOGLE_TTL" ] || return 1
  [ "$_igl_id" = "$(integrity_inputs_id)" ] || return 1
  IG_BASIC=$_igl_b; IG_DEVICE=$_igl_d; IG_STRONG=$_igl_s; IG_TS=$_igl_ts
  unset _igl_ts _igl_b _igl_d _igl_s _igl_id _igl_age
}

# True only when Google itself said that attestation is incomplete with the current inputs.
integrity_google_failed() {
  integrity_google_load || return 1
  [ "$IG_BASIC$IG_DEVICE$IG_STRONG" != PassPassPass ]
}
integrity_google_full() {
  integrity_google_load || return 1
  [ "$IG_BASIC$IG_DEVICE$IG_STRONG" = PassPassPass ]
}
