#!/system/bin/sh
# shellcheck shell=ksh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

log_d "KEYBOX" "Starting keybox fetch/install"

# --if-needed is used by the action button: keep a healthy installed keybox
# instead of rotating it on every run. Manual installs run without the flag.
_if_needed=0
case "${1:-}" in --if-needed) _if_needed=1 ;; esac

detect_keystore_manager
ksm_available || die "No keystore engine (KriKey) data directory found"

ensure_dir "$SPECTER_DIR/tmp"
chmod 700 "$SPECTER_DIR/tmp" 2>/dev/null || true
DECODE_FILE="$SPECTER_DIR/tmp/keybox_decode.$$"
TEMP_FILE="$SPECTER_DIR/tmp/keybox.tmp.$$"
SMART_BEST="$SPECTER_DIR/tmp/keybox.best.$$"
SMART_PROBE="$SPECTER_DIR/tmp/keybox.probe.$$"
trap 'rm -f "$DECODE_FILE" "$TEMP_FILE" "$SMART_BEST" "$SMART_BEST.serial" "$SMART_PROBE" "$SMART_PROBE.serial" 2>/dev/null' EXIT


_custom_type=$(cat "$CONFIG_DIR/val/keybox_custom_type.val" 2>/dev/null || echo "")
_custom_value=$(cat "$CONFIG_DIR/val/keybox_custom_value.val" 2>/dev/null || echo "")
_select_source=$(cat "$CONFIG_DIR/val/keybox_select_source.val" 2>/dev/null || echo "")
_select_version=$(cat "$CONFIG_DIR/val/keybox_select_version.val" 2>/dev/null || echo "")

_clear_custom() {
  printf '%s' "" > "$CONFIG_DIR/val/keybox_custom_type.val" 2>/dev/null || true
  printf '%s' "" > "$CONFIG_DIR/val/keybox_custom_value.val" 2>/dev/null || true
}

_clear_selection() {
  printf '%s' "" > "$CONFIG_DIR/val/keybox_select_source.val" 2>/dev/null || true
  printf '%s' "" > "$CONFIG_DIR/val/keybox_select_version.val" 2>/dev/null || true
}

# An explicit selection always wins over the action button's healthy-keybox skip.
if [ -n "$_select_source" ] && [ -n "$_select_version" ]; then
  _if_needed=0
fi

if [ -n "$_custom_type" ] && [ -n "$_custom_value" ]; then
  log_i "KEYBOX" "Using custom keybox: $_custom_type ($_custom_value)"
  case "$_custom_type" in
    file|path)
      if [ -f "$_custom_value" ]; then
        ksm_install_keybox "$_custom_value" copy || die "Failed to copy custom keybox"
        _cu_ser=$(decode_keybox_serial "$KSM_KEYBOX" 2>/dev/null || echo "")
        keybox_pin_write "$_cu_ser" "Custom" "" "$KSM_KEYBOX"; unset _cu_ser
        log_i "KEYBOX" "Custom keybox installed from $_custom_value"
        _clear_custom
        exit 0
      fi
      log_e "KEYBOX" "Custom keybox file not found: $_custom_value"
      _clear_custom
      exit 1
      ;;
    url)
      check_network || { log_e "KEYBOX" "No internet connection"; _clear_custom; exit 1; }
      log_i "KEYBOX" "Downloading custom keybox from URL..."
download "$_custom_value" "$TEMP_FILE" || {
  log_e "KEYBOX" "Custom URL download failed"
  _clear_custom
  exit 1
}
if decode_keybox_blob "$TEMP_FILE" "$DECODE_FILE" 2>/dev/null && [ -s "$DECODE_FILE" ]; then
        ksm_install_keybox "$DECODE_FILE" || die "Failed to move decoded keybox"
        _cu_ser=$(decode_keybox_serial "$KSM_KEYBOX" 2>/dev/null || echo "")
        keybox_pin_write "$_cu_ser" "Custom" "" "$KSM_KEYBOX"; unset _cu_ser
        log_i "KEYBOX" "Custom keybox installed from URL"
        _clear_custom
        exit 0
      fi
      log_e "KEYBOX" "Custom keybox decode failed, not a valid base64 blob"
      _clear_custom
      exit 1
      ;;
  esac
fi

# Device-pin (#46 B): adopt an already-installed healthy keybox as the pin if none is
# set yet (first run after adding the pin feature) — no reinstall, no rotation.
keybox_pin_adopt_current "$KSM_KEYBOX"

# Device-pin (#46 B): if the device is pinned to a keybox but the installed one was
# LOST — missing, or reset to the AOSP placeholder (a manager "restore module", a wipe
# of /data/misc/keystore, an OTA) — reinstall the exact pinned bytes saved at pin time
# instead of churning to a different catalog keybox. This is the only way back for an
# imported / one-time-URL keybox that cannot be re-fetched. Only a still-valid, non-AOSP
# copy whose serial matches the pin is restored; then the gates below judge health as
# usual, so a pinned keybox that has since died is still rotated out, not forced back.
if [ "$_if_needed" = "1" ] && keybox_pin_enabled; then
  _rp_ser=$(keybox_pinned_serial)
  _rp_bak="$BACKUP_DIR/keybox.pinned.xml"
  _rp_need=0
  if [ ! -f "$KSM_KEYBOX" ]; then _rp_need=1
  elif keybox_is_aosp "$KSM_KEYBOX"; then _rp_need=1
  fi
  if [ "$_rp_need" = "1" ] && [ -n "$_rp_ser" ] && [ -s "$_rp_bak" ] && ! keybox_is_aosp "$_rp_bak"; then
    _rp_bser=$(decode_keybox_serial "$_rp_bak" 2>/dev/null || echo "")
    _rp_bcv=$(keybox_cert_validity "$_rp_bak" 2>/dev/null || echo "unknown")
    if [ "$_rp_bser" = "$_rp_ser" ] && [ "$_rp_bcv" = "valid" ]; then
      if ksm_install_keybox "$_rp_bak" copy; then
        log_i "KEYBOX" "Restored device-pinned keybox from backup"
      fi
    fi
    unset _rp_bser _rp_bcv
  fi
  unset _rp_ser _rp_bak _rp_need
fi

# Device-pin (#46 B): on an automatic refresh, keep the keybox this device is
# pinned to as long as it is still installed and NOT genuinely dead. A softban, or
# "a newer keybox exists", is NOT a rotation reason under a pin — only a real
# Google revocation or a real cert/RKP expiry is. Unreadable/offline state fails
# SAFE to keeping the pinned keybox (never churn it off on a transient outage).
if [ "$_if_needed" = "1" ] && keybox_pin_enabled; then
  _pin_ser=$(keybox_pinned_serial)
  if [ -n "$_pin_ser" ] && [ -f "$KSM_KEYBOX" ] && ! keybox_is_aosp "$KSM_KEYBOX"; then
    _cur_ser=$(decode_keybox_serial "$KSM_KEYBOX" 2>/dev/null || echo "")
    _cur_cv=$(keybox_cert_validity "$KSM_KEYBOX" 2>/dev/null || echo "unknown")
    _pk_info="${SPECTER_KEYBOX_INFO:-$MODDIR/../webroot/json/keybox_info.json}"
    _pk_json=""
    [ -f "$_pk_info" ] && _pk_json=$(tr -d '\n' < "$_pk_info" 2>/dev/null || true)
    if [ "$_cur_ser" = "$_pin_ser" ] &&
       [ "$_cur_cv" != "expired" ] && [ "$_cur_cv" != "not_yet_valid" ] &&
       { [ -z "$_pk_json" ] || { ! printf '%s' "$_pk_json" | grep -q '"revoked": true' &&
         ! printf '%s' "$_pk_json" | grep -q '"expired": true'; }; } &&
       ! keybox_rkp_expired "$_pk_json"; then
      log_i "KEYBOX" "Pinned keybox is installed and not revoked/expired; keeping it"
      exit 0
    fi
  fi
  unset _pin_ser _cur_ser _cur_cv _pk_info _pk_json
fi

if [ "$_if_needed" = "1" ]; then
  _ki_info="${SPECTER_KEYBOX_INFO:-$MODDIR/../webroot/json/keybox_info.json}"
  _ki_json=""
  [ -f "$_ki_info" ] && _ki_json=$(tr -d '\n' < "$_ki_info" 2>/dev/null || true)
  if [ -f "$KSM_KEYBOX" ] && [ -f "$_ki_info" ] && [ "$_ki_info" -nt "$KSM_KEYBOX" ] &&
     grep -q '"installed": true' "$_ki_info" &&
     ! grep -Eq '"aosp"[[:space:]]*:[[:space:]]*true' "$_ki_info" &&
     ! grep -q '"revoked": true' "$_ki_info" &&
     ! grep -q '"softbanned": true' "$_ki_info" &&
     ! grep -q '"expired": true' "$_ki_info" &&
     ! keybox_is_aosp "$KSM_KEYBOX" &&
     [ "$(keybox_cert_validity "$KSM_KEYBOX")" = "valid" ] &&
     ! keybox_rkp_expired "$_ki_json"; then
    log_i "KEYBOX" "Current keybox is healthy, skipping refresh"
    exit 0
  fi
  unset _ki_info _ki_json
fi

# Commit a validated decoded keybox FILE as the active keybox, pin it, and exit.
_install_validated() {
  _iv_file=$1; _iv_src=$2; _iv_ver=$3; _iv_serial=$4
  ksm_install_keybox "$_iv_file" || die "Failed to move decoded keybox to $KSM_KEYBOX"
  printf '%s' "" > "$CONFIG_DIR/val/keybox_private.val" 2>/dev/null || true
  keybox_pin_write "$_iv_serial" "$_iv_src" "$_iv_ver" "$KSM_KEYBOX"
  log_i "KEYBOX" "Keybox installed successfully"
  log_i "KEYBOX" "Keybox install complete"
}

# Download + fully validate a keybox, leaving the valid decoded XML in <outfile>
# and its serial in <outfile>.serial. No install, no exit: returns 0 only when
# <outfile> holds a cert-valid, unrevoked keybox, 1 otherwise. The smart picker
# calls this to probe several candidates before choosing; _try_keybox_url wraps it.
_fetch_keybox_to() {
  _ft_url=$1
  _ft_fallback=${2:-}
  _ft_out=$3
  rm -f "$TEMP_FILE" "$DECODE_FILE"
  log_i "KEYBOX" "Downloading keybox..."
  if ! download "$_ft_url" "$TEMP_FILE"; then
    if [ -n "$_ft_fallback" ] && [ "$_ft_fallback" != "$_ft_url" ]; then
      log_w "KEYBOX" "Primary download failed, trying fallback..."
      download "$_ft_fallback" "$TEMP_FILE" || { log_e "KEYBOX" "Download failed"; return 1; }
    else
      log_e "KEYBOX" "Download failed"
      return 1
    fi
  fi
  log_d "KEYBOX" "Downloaded $(wc -c < "$TEMP_FILE" 2>/dev/null || echo "?") bytes"
  if ! decode_keybox_blob "$TEMP_FILE" "$DECODE_FILE" 2>/dev/null; then
    log_e "KEYBOX" "Base64 decode failed"
    return 1
  fi
  _dk_size=$(wc -c < "$DECODE_FILE" 2>/dev/null || echo "0")
  log_d "KEYBOX" "Decoded $_dk_size bytes"
  [ "$_dk_size" -gt 0 ] || { log_e "KEYBOX" "Decoded keybox is empty"; return 1; }
  unset _dk_size

  _has_ecdsa=$(sed -n '/<Key algorithm="ecdsa">/,/<\/Key>/p' "$DECODE_FILE" 2>/dev/null)
  _has_rsa=$(sed -n '/<Key algorithm="rsa">/,/<\/Key>/p' "$DECODE_FILE" 2>/dev/null)
  _has_id=$(( $(grep -c '<serial>' "$DECODE_FILE" 2>/dev/null || true) + $(grep -c 'DeviceID' "$DECODE_FILE" 2>/dev/null || true) ))

  if [ -z "$_has_ecdsa" ] && [ -z "$_has_rsa" ]; then
    log_w "KEYBOX" "No ECDSA key, no RSA key in decoded file"
    log_d "KEYBOX" "First 100 bytes: $(head -c 100 "$DECODE_FILE" 2>/dev/null | tr '\n' ' ' | tr '\0' '.')"
    log_e "KEYBOX" "No valid attestation keys found in downloaded keybox"
    return 1
  fi
  [ "$_has_id" -eq 0 ] && { log_e "KEYBOX" "No identifier field found (serial/DeviceID)"; return 1; }
  [ -n "$_has_ecdsa" ] || log_w "KEYBOX" "Missing ECDSA key block"
  [ -n "$_has_rsa" ] || log_w "KEYBOX" "Missing RSA key block"

  _cert_validity=$(keybox_cert_validity "$DECODE_FILE")
  if [ "$_cert_validity" != "valid" ]; then
    log_w "KEYBOX" "Keybox certificate validity: $_cert_validity; skipping"
    return 1
  fi

  _serial=$(decode_keybox_serial "$DECODE_FILE" 2>/dev/null || echo "")
  if [ -n "$_serial" ]; then
    log_i "KEYBOX" "Checking Google revocation for serial $_serial"
    if check_google_revocation "$_serial"; then
      log_w "KEYBOX" "Keybox is revoked by Google"
      return 1
    fi
    log_i "KEYBOX" "Keybox is not revoked"
  else
    log_w "KEYBOX" "Could not extract serial for revocation check"
  fi

  if [ "$_ft_out" != "$DECODE_FILE" ]; then
    cp "$DECODE_FILE" "$_ft_out" 2>/dev/null || { log_e "KEYBOX" "Could not stage candidate"; return 1; }
  fi
  printf '%s' "$_serial" > "$_ft_out.serial" 2>/dev/null || true
  return 0
}

_try_keybox_url() {
  _kt_url=$1
  _kt_fallback=${2:-}
  _kt_src=${3:-}
  _kt_ver=${4:-}
  if _fetch_keybox_to "$_kt_url" "$_kt_fallback" "$DECODE_FILE"; then
    _kt_ser=$(cat "$DECODE_FILE.serial" 2>/dev/null || echo "")
    _install_validated "$DECODE_FILE" "$_kt_src" "$_kt_ver" "$_kt_ser"
    exit 0
  fi
  return 1
}
# When no newer keybox can be fetched (catalog unreachable, imported keybox not
# catalog-tracked, or every candidate revoked/expired) but the installed keybox
# is still valid, keep it and exit cleanly instead of erroring — the WebUI
# "update keybox" button must not fail on a healthy device. Still dies honestly
# when nothing usable is installed (missing / AOSP / revoked / invalid cert).
_keep_current_or_die() {
  if [ -f "$KSM_KEYBOX" ] && ! keybox_is_aosp "$KSM_KEYBOX" && [ "$(keybox_cert_validity "$KSM_KEYBOX")" = "valid" ]; then
    _kc_serial=$(decode_keybox_serial "$KSM_KEYBOX" 2>/dev/null || echo "")
    if [ -z "$_kc_serial" ] || ! check_google_revocation "$_kc_serial"; then
      log_i "KEYBOX" "No newer keybox available; current keybox is still valid, keeping it"
      unset _kc_serial
      exit 0
    fi
    unset _kc_serial
  fi
  die "$1"
}

check_network || { log_e "KEYBOX" "No internet connection"; exit 1; }

_provider=$(cat "$CONFIG_DIR/val/keybox_provider.val" 2>/dev/null || echo "auto")

log_i "KEYBOX" "Fetching available keyboxes..."
_history=$(keybox_catalog || true)

if [ -z "$_history" ]; then
  if [ -n "$_select_source" ] && [ -n "$_select_version" ]; then
    _clear_selection
    die "Selected keybox catalog unavailable"
  fi
  log_w "KEYBOX" "Catalog fetch failed, trying fallback keyboxes..."
  for _pair in $FALLBACK_KEYBOXES; do
    log_i "KEYBOX" "Fallback selected: $_pair"
    _try_keybox_url "${KEYBOX_URL}/${_pair}" "${KEYBOX_URL_FALLBACK}/${_pair}" "${_pair%%/*}" "${_pair#*/}" || true
  done
  _keep_current_or_die "No working keybox available (all revoked/expired?)"
fi

if [ -n "$_select_source" ] && [ -n "$_select_version" ]; then
  _sel_entry=$(keybox_select_entry "$_history" "$_select_source" "$_select_version")
  if [ -z "$_sel_entry" ]; then
    _clear_selection
    die "Selected keybox is no longer active"
  fi
  _sel_text=$(printf '%s' "$_sel_entry" | sed -n 's/.*"text":"\([^"]*\)".*/\1/p')
  [ -n "$_sel_text" ] || _sel_text=$_select_version
  log_i "KEYBOX" "Installing selected keybox: $_select_source $_sel_text"
  _clear_selection
  _try_keybox_url "${KEYBOX_URL}/${_select_source}/${_select_version}" "${KEYBOX_URL_FALLBACK}/${_select_source}/${_select_version}" "$_select_source" "$_select_version" || die "Failed to install selected keybox"
  exit 0
fi

if [ "$_provider" = "auto" ]; then
  _objs=$(printf '%s' "$_history" | grep -o '"entries":\[[^]]*\]' | grep -o '{[^}]*}' | grep -v '"revoked":true' || true)
else
  _objs=$(printf '%s' "$_history" | grep -o '"entries":\[[^]]*\]' | grep -o '{[^}]*"source":"'"$_provider"'"[^}]*}' | grep -v '"revoked":true' || true)
fi
_objs=$(printf '%s\n' "$_objs" | keybox_filter_expired_rkp | keybox_dedupe_rkp_freshest)
_pool=$(printf '%s\n' "$_objs" | keybox_prefer_active "$_history")
if [ "$_provider" != "auto" ]; then
  _sorted=""
  while IFS= read -r _line || [ -n "$_line" ]; do
    [ -n "$_line" ] || continue
    _ver=$(printf '%s' "$_line" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
    _sorted="${_sorted}${_ver} ${_line}
"
  done <<EOF
$_pool
EOF
  _pool=$(printf '%s\n' "$_sorted" | sort -rn | sed 's/^[^ ]* //')
fi
_count=$(printf '%s\n' "$_pool" | grep -c '"source":' || true)
[ "${_count:-0}" -gt 0 ] || _keep_current_or_die "No working keybox available (all revoked/expired?)"

_start=0
if [ "$_provider" = "auto" ] && [ "$_count" -gt 1 ]; then
  if keybox_pin_enabled; then
    # Deterministic per-device pick: a device that must choose (no pin yet, or the
    # pinned keybox died) lands on the SAME entry every run, so there is no churn.
    _salt=$(keybox_device_salt)
    case "${_salt:-}" in ''|*[!0-9]*) _salt=0 ;; esac
    _start=$(( _salt % _count ))
  else
    _rand_hex=$(hexdump -n 4 -e '4/4 "%08X"' /dev/urandom 2>/dev/null) && _start=$(( 0x${_rand_hex} % _count )) || _start=$(( $$ % _count ))
  fi
fi

# Smart auto pick (toggle_keybox_smart, default on): probe up to a few candidates
# and install the one whose Google-signed RKP metadata best fits this device -
# green verified-boot, donor brand matching the manufacturer, and TEE/StrongBox on
# separate intermediates. A perfect match (score 7) is installed at once; otherwise
# the best-scoring validated keybox is installed. Bounded by KEYBOX_SMART_SCAN
# downloads so a big catalog never means a big scan. Deterministic start order
# (same as the rotation below), so a device keeps landing on the same pick.
if [ "$_provider" = "auto" ] && [ "$(cfg_get toggle_keybox_smart 1)" = "1" ] && [ "$_count" -gt 1 ]; then
  _mfr=$(getprop ro.product.manufacturer 2>/dev/null | tr '[:upper:]' '[:lower:]')
  _scan_cap=${KEYBOX_SMART_SCAN:-6}
  case "$_scan_cap" in ''|*[!0-9]*) _scan_cap=6 ;; esac
  [ "$_scan_cap" -le "$_count" ] || _scan_cap=$_count
  _best_score=-1; _best_src=""; _best_ver=""; _best_ser=""
  _sn=0
  while [ "$_sn" -lt "$_scan_cap" ]; do
    _pos=$(( (_start + _sn) % _count + 1 ))
    _sn=$((_sn + 1))
    _entry=$(printf '%s\n' "$_pool" | sed -n "${_pos}p")
    _src=$(printf '%s' "$_entry" | sed -n 's/.*"source":"\([^"]*\)".*/\1/p')
    _ver=$(printf '%s' "$_entry" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
    [ -n "$_src" ] && [ -n "$_ver" ] || continue
    if _fetch_keybox_to "${KEYBOX_URL}/${_src}/${_ver}" "${KEYBOX_URL_FALLBACK}/${_src}/${_ver}" "$SMART_PROBE"; then
      _sc_line=$(keybox_rkp_score "$SMART_PROBE" "$_mfr")
      _sc=${_sc_line%% *}
      case "$_sc" in ''|*[!0-9]*) _sc=0 ;; esac
      _pser=$(cat "$SMART_PROBE.serial" 2>/dev/null || echo "")
      log_i "KEYBOX" "Candidate $_src $_ver scored [$_sc_line]"
      if [ "$_sc" -ge 7 ]; then
        log_i "KEYBOX" "Best-possible keybox $_src $_ver (green, brand match, distinct chains)"
        _install_validated "$SMART_PROBE" "$_src" "$_ver" "$_pser"
        exit 0
      fi
      if [ "$_sc" -gt "$_best_score" ]; then
        _best_score=$_sc; _best_src=$_src; _best_ver=$_ver; _best_ser=$_pser
        cp "$SMART_PROBE" "$SMART_BEST" 2>/dev/null && printf '%s' "$_pser" > "$SMART_BEST.serial" 2>/dev/null
      fi
    fi
  done
  if [ "$_best_score" -ge 0 ] && [ -s "$SMART_BEST" ]; then
    log_i "KEYBOX" "Installing best-ranked keybox $_best_src $_best_ver (score $_best_score)"
    _install_validated "$SMART_BEST" "$_best_src" "$_best_ver" "$_best_ser"
    exit 0
  fi
  log_w "KEYBOX" "Smart scan installed nothing; falling back to plain rotation"
fi

_n=0
while [ "$_n" -lt "$_count" ]; do
  _pos=$(( (_start + _n) % _count + 1 ))
  _entry=$(printf '%s\n' "$_pool" | sed -n "${_pos}p")
  _src=$(printf '%s' "$_entry" | sed -n 's/.*"source":"\([^"]*\)".*/\1/p')
  _ver=$(printf '%s' "$_entry" | sed -n 's/.*"version":"\([^"]*\)".*/\1/p')
  _text=$(printf '%s' "$_entry" | sed -n 's/.*"text":"\([^"]*\)".*/\1/p')
  [ -n "$_text" ] || _text=$_ver
  if [ "$_n" -eq 0 ] && [ "$_provider" != "auto" ]; then
    log_i "KEYBOX" "Selected provider: $_src $_text"
  elif [ "$_n" -eq 0 ]; then
    log_i "KEYBOX" "Randomly selected: $_src $_text (entry $_pos of $_count)"
  else
    log_i "KEYBOX" "Trying next: $_src $_text (entry $_pos of $_count)"
  fi
  _try_keybox_url "${KEYBOX_URL}/${_src}/${_ver}" "${KEYBOX_URL_FALLBACK}/${_src}/${_ver}" "$_src" "$_ver" || true
  _n=$((_n + 1))
done

_keep_current_or_die "No working keybox available (all revoked?)"
