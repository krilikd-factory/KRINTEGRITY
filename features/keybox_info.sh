#!/system/bin/sh
# shellcheck shell=ksh
: # no set -e: always write this producer's JSON, even on a partial failure
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

for _ki_arg in "$@"; do
  [ "$_ki_arg" = "--fresh" ] && export KEYBOX_CATALOG_TTL=0 GOOGLE_REVOCATION_TTL=0
done
unset _ki_arg

log_i "KEYBOX_INFO" "Starting keybox info check"

detect_keystore_manager
KEYBOX_FILE="$KSM_KEYBOX"
SB_KEYBOX_FILE="$OMK_DIR/keybox_strongbox.xml"
INFO_PATH="${SPECTER_KEYBOX_INFO:-$MODDIR/../webroot/json/keybox_info.json}"

# The optional StrongBox file participates in cache freshness too. A removed
# override is compatible only when the cached object already says installed=false.
_sb_cache_compatible=true
if [ -f "$INFO_PATH" ]; then
  if [ -f "$SB_KEYBOX_FILE" ]; then
    [ "$INFO_PATH" -nt "$SB_KEYBOX_FILE" ] || _sb_cache_compatible=false
    # Certificate expiry advances with time even when the file mtime is unchanged.
    # Reuse the cache only while the complete StrongBox chain is currently valid.
    [ "$(keybox_cert_validity "$SB_KEYBOX_FILE" 2>/dev/null)" = "valid" ] || _sb_cache_compatible=false
  else
    _sb_cached=$(tr -d '\n' < "$INFO_PATH" 2>/dev/null || true)
    case "$_sb_cached" in
      *'"strongbox_override":{"installed":true'*) _sb_cache_compatible=false ;;
    esac
    unset _sb_cached
  fi
fi

# --if-needed is used by the action button: reuse fresh info for the keybox
# that is already installed instead of re-parsing the catalog and revocation.
if [ "${1:-}" = "--if-needed" ] && [ "$_sb_cache_compatible" = "true" ] &&
   [ -f "$INFO_PATH" ] && [ -f "$KEYBOX_FILE" ] && [ "$INFO_PATH" -nt "$KEYBOX_FILE" ] &&
   grep -q '"installed": true' "$INFO_PATH" &&
   ! grep -Eq '"aosp"[[:space:]]*:[[:space:]]*true' "$INFO_PATH" &&
   ! grep -q '"revoked": true' "$INFO_PATH" &&
   ! grep -q '"expired": true' "$INFO_PATH" &&
   ! keybox_is_aosp "$KEYBOX_FILE" &&
   [ "$(keybox_cert_validity "$KEYBOX_FILE")" = "valid" ] &&
   ! keybox_rkp_expired "$(tr -d '\n' < "$INFO_PATH" 2>/dev/null || true)"; then
  log_i "KEYBOX_INFO" "Keybox info is current, skipping refresh"
  write_webui_state
  exit 0
fi

ensure_dir "$(dirname "$INFO_PATH")"

_installed=false
_aosp=false
_source=""
_source_version=""
_text=""
_up_to_date=false
_revoked=false
_softbanned=false
_rkp=false
_expires_at=""
_expired=false
_cert_validity="unknown"
_serial=""
_is_private_val="false"
_checked_at=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
_latest_version=""
_revocation_status=""
_revocation_reason=""
_revocation_source=""
_revocation_checked_at=""
_file_path=""
_file_size="0"
_file_modified=""
_rkp_brand=""
_rkp_vb_state=""
_rkp_chains=""
_rkp_sb_present=false
_rkp_distinct=""
_sb_installed=false
_sb_validity="unknown"
_sb_expires_at=""
_sb_expired=false
_sb_level="unknown"
_sb_file_size=0

_apply_google_revocation() {
  _agr_info=$(google_revocation_info "$1" 2>/dev/null || true)
  [ -n "$_agr_info" ] || return 0
  _agr_status="${_agr_info%%\|*}"
  _agr_reason="${_agr_info#*\|}"
  [ "$_agr_reason" = "$_agr_info" ] && _agr_reason=""
  _revocation_status="$_agr_status"
  _revocation_reason="$_agr_reason"
  _revocation_source="Google"
  _revocation_checked_at="$_checked_at"
  case "$_agr_status" in
    REVOKED) _revoked=true ;;
    SUSPENDED) _softbanned=true ;;
  esac
  unset _agr_info _agr_status _agr_reason
}

if [ -f "$KEYBOX_FILE" ]; then
  _installed=true
  _cert_validity=$(keybox_cert_validity "$KEYBOX_FILE")
  case "$_cert_validity" in expired|not_yet_valid) _expired=true ;; esac
  _file_path="$KEYBOX_FILE"
  _file_size=$(wc -c < "$KEYBOX_FILE" 2>/dev/null | tr -d ' ' || echo 0)
  _file_modified=$(date -u -r "$KEYBOX_FILE" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")

  # RKP provisioning extension (Google-signed, inside cert[0]): the brand and
  # the verified-boot state recorded when this keybox was provisioned. A keybox
  # provisioned on an unlocked ("orange") device contradicts an attested
  # locked/VERIFIED state, and detectors flag that as a VB key mismatch. The
  # extension sits under Google's signature, so it cannot be edited — the only
  # fix is picking a keybox that was provisioned on a locked matching-brand
  # donor. Surface the fields so the user can make that choice.
  _rkp_prov=$(keybox_rkp_provisioning "$KEYBOX_FILE" 2>/dev/null || true)
  if [ -n "$_rkp_prov" ]; then
    _rkp_brand="${_rkp_prov%%\|*}"
    _rkp_vb_state="${_rkp_prov#*\|}"
    [ "$_rkp_vb_state" = "$_rkp_prov" ] && _rkp_vb_state=""
  fi

  # Per-chain RKP report: a keybox can carry a TEE chain AND a StrongBox chain.
  # When both exist, comparing their issuers tells whether one intermediate is
  # shared — the "single keybox reuse" detectors flag (Honeypot A2). _rkp_distinct
  # stays empty ("unknown") unless both chain types are present: with one chain
  # there is nothing to compare and the UI must not pretend either answer.
  _rkp_chains=$(keybox_rkp_chains "$KEYBOX_FILE" 2>/dev/null || true)
  if [ -n "$_rkp_chains" ]; then
    _rkp_see_tee=false
    _rkp_see_sb=false
    _rkp_im_first=""
    while IFS='|' read -r _ch_type _ch_brand _ch_vb _ch_im; do
      [ -n "$_ch_type" ] || continue
      case "$_ch_type" in
        strongbox) _rkp_see_sb=true ;;
        tee)       _rkp_see_tee=true ;;
      esac
      if [ -n "$_ch_im" ]; then
        if [ -z "$_rkp_im_first" ]; then
          _rkp_im_first="$_ch_im"
        elif [ "$_ch_im" = "$_rkp_im_first" ]; then
          _rkp_distinct=false
        elif [ "$_rkp_distinct" != "false" ]; then
          _rkp_distinct=true
        fi
      fi
    done <<_KRCEOF
$_rkp_chains
_KRCEOF
    [ "$_rkp_see_sb" = "true" ] && _rkp_sb_present=true
    { [ "$_rkp_see_tee" != "true" ] || [ "$_rkp_see_sb" != "true" ]; } && _rkp_distinct=""
    unset _ch_type _ch_brand _ch_vb _ch_im _rkp_see_tee _rkp_see_sb _rkp_im_first
  fi

  _is_private_val=$(cat "$CONFIG_DIR/val/keybox_private.val" 2>/dev/null || echo "false")
  [ -z "$_is_private_val" ] && _is_private_val="false"
  if keybox_is_aosp "$KEYBOX_FILE"; then
    _aosp=true
    _source="AOSP"
    _text="Default keybox"
    _up_to_date=false
    log_w "KEYBOX_INFO" "AOSP default keybox detected"
    if _serial=$(decode_keybox_serial "$KEYBOX_FILE"); then
      _apply_google_revocation "$_serial"
      if [ "$_revoked" = "true" ] || [ "$_softbanned" = "true" ]; then
        log_w "KEYBOX_INFO" "Revocation status: ${_revocation_status:-unknown}"
      fi
    fi
  elif [ "$_is_private_val" = "true" ]; then
    _source="Private"
    _text="Keybox"
    _up_to_date=true
    log_d "KEYBOX_INFO" "Private keybox flagged by user"
    if _serial=$(decode_keybox_serial "$KEYBOX_FILE"); then
      _apply_google_revocation "$_serial"
      if [ "$_revoked" = "true" ] || [ "$_softbanned" = "true" ]; then
        log_w "KEYBOX_INFO" "Revocation status: ${_revocation_status:-unknown}"
      fi
    fi
  elif _serial=$(decode_keybox_serial "$KEYBOX_FILE"); then
    log_d "KEYBOX_INFO" "Serial: $_serial"

    _serial_dec=$(printf '%u' "0x$_serial" 2>/dev/null || echo "")

    _apply_google_revocation "$_serial"
    if [ "$_revoked" = "true" ] || [ "$_softbanned" = "true" ]; then
      log_w "KEYBOX_INFO" "Revocation status: ${_revocation_status:-unknown}"
    fi

    if [ "$KSM" = "omk" ] && cmp -s "$OMK_MODULE/keybox.xml" "$KEYBOX_FILE"; then
      _source="KriKey"
      _text="Default keybox"
    elif keybox_catalog_fresh || check_network ||
         { [ -s "$SPECTER_DIR/cache/keybox_catalog.json" ] && KEYBOX_CATALOG_TTL=999999999; }; then
      # Without a network the last downloaded catalog still names this keybox: a check
      # must not wipe its source, version and expiry.
      _history_json=$(keybox_catalog 2>/dev/null || true)
      if [ -n "$_history_json" ]; then
        log_d "KEYBOX_INFO" "Catalog response length: ${#_history_json}"
        _provider=$(cat "$CONFIG_DIR/val/keybox_provider.val" 2>/dev/null || echo "auto")
        if [ "$_provider" = "auto" ]; then
          _provider=$(echo "$_history_json" | grep -o '"working":{[^}]*"source":"[^"]*"' | sed 's/.*"source":"\([^"]*\)".*/\1/' || true)
        fi

        for _s in "$_serial" "$_serial_dec"; do
          [ -z "$_s" ] && continue
          if [ -n "$_provider" ]; then
            _entry=$(echo "$_history_json" | grep -o '{[^}]*"source":"'"$_provider"'"[^}]*"serial":"'"$_s"'"[^}]*}' || true)
          fi
          if [ -z "$_entry" ]; then
            _entry=$(echo "$_history_json" | grep -o '{[^}]*"serial":"'"$_s"'"[^}]*}' || true)
          fi
          [ -n "$_entry" ] && break
        done
        unset _s

        if [ -n "$_entry" ]; then
          _source=$(echo "$_entry" | grep -o '"source":"[^"]*"' | head -1 | sed 's/"source":"//;s/"//' || true)
          _source_version=$(echo "$_entry" | grep -o '"version":"[^"]*"' | head -1 | sed 's/"version":"//;s/"//' || true)
          _text=$(echo "$_entry" | grep -o '"text":"[^"]*"' | head -1 | sed 's/"text":"//;s/"//' || true)
          [ -z "$_source" ] && _source="unknown"
          [ -z "$_source_version" ] && _source_version="?"
          [ -z "$_text" ] && _text="$_source_version"

          _softbanned=false
          echo "$_entry" | grep -q '"softbanned":true' 2>/dev/null && _softbanned=true || true
          echo "$_entry" | grep -q '"revoked":true' 2>/dev/null && _revoked=true || true

          _cat_rev_status=$(printf '%s' "$_entry" | sed -n 's/.*"revocation_status"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' || true)
          if [ -n "$_cat_rev_status" ]; then
            _revocation_status="$_cat_rev_status"
            _revocation_reason=$(printf '%s' "$_entry" | sed -n 's/.*"revocation_reason"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' || true)
            _revocation_checked_at=$(printf '%s' "$_entry" | sed -n 's/.*"revocation_checked_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' || true)
            _revocation_source="KRINTEGRITY catalog"
            [ "$_cat_rev_status" = "REVOKED" ] && _revoked=true
            [ "$_cat_rev_status" = "SUSPENDED" ] && _softbanned=true
          elif [ "$_revoked" = "true" ] && [ -z "$_revocation_source" ]; then
            _revocation_source="KRINTEGRITY catalog"
          fi
          unset _cat_rev_status

          _rkp=false
          echo "$_entry" | grep -Eq '"rkp"[[:space:]]*:[[:space:]]*true' 2>/dev/null && _rkp=true || true
          _expires_at=$(echo "$_entry" | sed -n 's/.*"expires_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' || true)
          if [ "$_rkp" = "true" ] && keybox_rkp_expired "$_entry"; then
            _expired=true
          fi

          _latest_for_source=$(echo "$_history_json" | grep -o '"'"$_source"'":"[^"]*"' | sed 's/.*":"//;s/"//' || true)
          _latest_version="$_latest_for_source"
          if [ -n "$_source_version" ] && [ "$_source_version" = "$_latest_for_source" ]; then
            _up_to_date=true
          fi
        else
          log_d "KEYBOX_INFO" "Not found in catalog"
        fi
      else
        log_w "KEYBOX_INFO" "No network, skipping catalog"
      fi
    fi
  fi

  # Imported keybox (e.g. from TAKR): the chain above found no provenance because a
  # manually imported serial is not in the catalog. Surface the label stamped at
  # import time so the WebUI shows a real source instead of a blank "—". Trust it
  # only when its stored serial still matches the installed keybox, so a keybox later
  # installed by another path does not inherit a stale label.
  if [ -z "$_source" ]; then
    _imp_source=$(cat "$CONFIG_DIR/val/keybox_import_source.val" 2>/dev/null || echo "")
    _imp_serial=$(cat "$CONFIG_DIR/val/keybox_import_serial.val" 2>/dev/null || echo "")
    if [ -n "$_imp_source" ] && [ -n "${_serial:-}" ] && [ "$_imp_serial" = "$_serial" ]; then
      _source="$_imp_source"
      _imp_version=$(cat "$CONFIG_DIR/val/keybox_import_version.val" 2>/dev/null || echo "")
      [ -n "$_imp_version" ] && _source_version="$_imp_version"
      if [ -n "$_source_version" ]; then _text="$_source $_source_version"; else _text="$_source"; fi
      log_d "KEYBOX_INFO" "Provenance from import stamp: $_source"
    else
      _source="Imported"
      _text="Imported"
      log_d "KEYBOX_INFO" "Installed keybox has no catalog/import provenance"
    fi
  fi
fi

# Optional independent StrongBox identity. It has its own validity and expiry;
# never borrow the TEE keybox's verdict for this separate security level.
if [ "$KSM" = "omk" ] && [ -f "$SB_KEYBOX_FILE" ]; then
  _sb_installed=true
  _sb_validity=$(keybox_cert_validity "$SB_KEYBOX_FILE" 2>/dev/null || echo "unknown")
  case "$_sb_validity" in expired|not_yet_valid) _sb_expired=true ;; esac
  _sb_expires_at=$(keybox_leaf_expiry "$SB_KEYBOX_FILE" 2>/dev/null || true)
  _sb_file_size=$(wc -c < "$SB_KEYBOX_FILE" 2>/dev/null | tr -d ' ' || echo 0)
  _sb_level=$(keybox_leaf_security_level "$SB_KEYBOX_FILE" 2>/dev/null || echo unknown)
fi

# --- STRONG readiness + expiry (canonical, server-computed) ---
# Fall back to the X.509 leaf NotAfter when the catalog gave no RKP expiry, so
# the AOSP placeholder and offline keyboxes still surface an expiry date.
if [ "$_installed" = "true" ] && [ -z "$_expires_at" ]; then
  _expires_at=$(keybox_leaf_expiry "$KEYBOX_FILE" 2>/dev/null || true)
fi
_expires_soon=false
if [ -n "$_expires_at" ] && [ "$_expired" != "true" ]; then
  _exp_epoch=$(date -u -D '%Y-%m-%dT%H:%M:%SZ' -d "$_expires_at" +%s 2>/dev/null \
            || date -u -d "$_expires_at" +%s 2>/dev/null || echo "")
  _now_epoch=$(date -u +%s 2>/dev/null || echo "")
  if [ -n "$_exp_epoch" ] && [ -n "$_now_epoch" ]; then
    _delta=$(( _exp_epoch - _now_epoch ))
    [ "$_delta" -gt 0 ] && [ "$_delta" -le 2592000 ] && _expires_soon=true   # <= 30 days
  fi
  unset _exp_epoch _now_epoch _delta
fi

_strong_ready=false
if [ "$_installed" != "true" ]; then
  _strong_reason="no keybox installed"
elif [ "$_aosp" = "true" ]; then
  _strong_reason="AOSP software keybox - BASIC/DEVICE only; add a valid hardware keybox for STRONG"
elif [ "$_revoked" = "true" ]; then
  _strong_reason="keybox revoked by Google"
elif [ "$_softbanned" = "true" ]; then
  _strong_reason="keybox suspended / soft-banned"
elif [ "$_expired" = "true" ]; then
  _strong_reason="keybox certificate expired"
elif [ "$_cert_validity" != "valid" ]; then
  _strong_reason="keybox certificate not valid ($_cert_validity)"
else
  _strong_ready=true
  _strong_reason="valid keybox, not revoked - STRONG ready"
fi

# Device-pin (#46 B): true when the installed keybox is the exact one bound to
# this device (its stored pin serial matches the installed leaf serial). Lets the
# WebUI show "pinned to this device" and the self-test confirm the binding.
_pin_serial=$(cat "$CONFIG_DIR/val/keybox_pin_serial.val" 2>/dev/null || echo "")
_pinned=false
if [ -n "$_pin_serial" ] && [ -n "${_serial:-}" ] && [ "$_pin_serial" = "$_serial" ]; then
  _pinned=true
fi
_esc_pin_serial=$_pin_serial; _esc_pin_serial=${_esc_pin_serial//\\/\\\\}; _esc_pin_serial=${_esc_pin_serial//\"/\\\"}

# Escape only once per field; command substitution would fork a shell per
# value and dominates the runtime on-device.
_esc_source=$_source; _esc_source=${_esc_source//\\/\\\\}; _esc_source=${_esc_source//\"/\\\"}
_esc_source_version=$_source_version; _esc_source_version=${_esc_source_version//\\/\\\\}; _esc_source_version=${_esc_source_version//\"/\\\"}
_esc_text=$_text; _esc_text=${_esc_text//\\/\\\\}; _esc_text=${_esc_text//\"/\\\"}
_esc_latest=$_latest_version; _esc_latest=${_esc_latest//\\/\\\\}; _esc_latest=${_esc_latest//\"/\\\"}
_esc_serial=$_serial; _esc_serial=${_esc_serial//\\/\\\\}; _esc_serial=${_esc_serial//\"/\\\"}
_esc_checked=$_checked_at; _esc_checked=${_esc_checked//\\/\\\\}; _esc_checked=${_esc_checked//\"/\\\"}
_esc_rev_status=$_revocation_status; _esc_rev_status=${_esc_rev_status//\\/\\\\}; _esc_rev_status=${_esc_rev_status//\"/\\\"}
_esc_rev_reason=$_revocation_reason; _esc_rev_reason=${_esc_rev_reason//\\/\\\\}; _esc_rev_reason=${_esc_rev_reason//\"/\\\"}
_esc_rev_source=$_revocation_source; _esc_rev_source=${_esc_rev_source//\\/\\\\}; _esc_rev_source=${_esc_rev_source//\"/\\\"}
_esc_rev_checked=$_revocation_checked_at; _esc_rev_checked=${_esc_rev_checked//\\/\\\\}; _esc_rev_checked=${_esc_rev_checked//\"/\\\"}
_esc_file_path=$_file_path; _esc_file_path=${_esc_file_path//\\/\\\\}; _esc_file_path=${_esc_file_path//\"/\\\"}
_esc_file_modified=$_file_modified; _esc_file_modified=${_esc_file_modified//\\/\\\\}; _esc_file_modified=${_esc_file_modified//\"/\\\"}
_esc_reason=$_strong_reason; _esc_reason=${_esc_reason//\\/\\\\}; _esc_reason=${_esc_reason//\"/\\\"}
_esc_rkp_brand=$_rkp_brand; _esc_rkp_brand=${_esc_rkp_brand//\\/\\\\}; _esc_rkp_brand=${_esc_rkp_brand//\"/\\\"}
_esc_rkp_vb=$_rkp_vb_state; _esc_rkp_vb=${_esc_rkp_vb//\\/\\\\}; _esc_rkp_vb=${_esc_rkp_vb//\"/\\\"}

# Per-chain JSON array: type is from a fixed set, brand/vb_state come from
# certificate text, so they are escaped; the intermediate id is md5-hex.
_json_rkp_chains="[]"
if [ -n "$_rkp_chains" ]; then
  _json_rkp_chains="["
  _jc_first=1
  while IFS='|' read -r _ch_type _ch_brand _ch_vb _ch_im; do
    [ -n "$_ch_type" ] || continue
    _e1=$_ch_brand; _e1=${_e1//\\/\\\\}; _e1=${_e1//\"/\\\"}
    _e2=$_ch_vb; _e2=${_e2//\\/\\\\}; _e2=${_e2//\"/\\\"}
    [ "$_jc_first" = 1 ] || _json_rkp_chains="$_json_rkp_chains,"
    _jc_first=0
    _json_rkp_chains="$_json_rkp_chains{\"type\":\"$_ch_type\",\"brand\":\"$_e1\",\"vb_state\":\"$_e2\",\"intermediate\":\"$_ch_im\"}"
  done <<_KRCJEOF
$_rkp_chains
_KRCJEOF
  _json_rkp_chains="$_json_rkp_chains]"
  unset _ch_type _ch_brand _ch_vb _ch_im _jc_first _e1 _e2
fi
_rkp_distinct_json="null"
[ "$_rkp_distinct" = "true" ] && _rkp_distinct_json=true
[ "$_rkp_distinct" = "false" ] && _rkp_distinct_json=false

_expires_json="null"
[ -n "$_expires_at" ] && {
  _esc_expires=$_expires_at; _esc_expires=${_esc_expires//\\/\\\\}; _esc_expires=${_esc_expires//\"/\\\"}
  _expires_json="\"$_esc_expires\""
}
_sb_expires_json="null"
[ -n "$_sb_expires_at" ] && {
  _esc_sb_expires=$_sb_expires_at; _esc_sb_expires=${_esc_sb_expires//\\/\\\\}; _esc_sb_expires=${_esc_sb_expires//\"/\\\"}
  _sb_expires_json="\"$_esc_sb_expires\""
}

_info_tmp="$INFO_PATH.tmp.$$"
cat <<EOF > "$_info_tmp"
{
  "installed": $_installed,
  "aosp": $_aosp,
  "source": "$_esc_source",
  "source_version": "$_esc_source_version",
  "text": "$_esc_text",
  "up_to_date": $_up_to_date,
  "latest_version": "$_esc_latest",
  "revoked": $_revoked,
  "softbanned": $_softbanned,
  "rkp": $_rkp,
  "expires_at": $_expires_json,
  "expired": $_expired,
  "cert_validity": "$_cert_validity",
  "strong_ready": $_strong_ready,
  "strong_reason": "$_esc_reason",
  "expires_soon": $_expires_soon,
  "serial": "$_esc_serial",
  "pinned": $_pinned,
  "pinned_serial": "$_esc_pin_serial",
  "is_private": $_is_private_val,
  "checked_at": "$_esc_checked",
  "revocation_status": "$_esc_rev_status",
  "revocation_reason": "$_esc_rev_reason",
  "revocation_source": "$_esc_rev_source",
  "revocation_checked_at": "$_esc_rev_checked",
  "file_path": "$_esc_file_path",
  "file_size": ${_file_size:-0},
  "file_modified": "$_esc_file_modified",
  "rkp_brand": "$_esc_rkp_brand",
  "rkp_vb_state": "$_esc_rkp_vb",
  "rkp_chains": $_json_rkp_chains,
  "rkp_sb_present": $_rkp_sb_present,
  "rkp_distinct_intermediates": $_rkp_distinct_json,
  "strongbox_override":{"installed":$_sb_installed,"cert_validity":"$_sb_validity","expires_at":$_sb_expires_json,"expired":$_sb_expired,"level":"$_sb_level","file_size":${_sb_file_size:-0}}
}
EOF
# Publish atomically: readers (desc.sh, write_webui_state) must never see a
# half-written file. Several producers can race here (cfg toggle, bumpDesc,
# scheduler keybox_watch, boot), so rename-into-place instead of truncating.
mv -f "$_info_tmp" "$INFO_PATH" 2>/dev/null || rm -f "$_info_tmp" 2>/dev/null
unset _info_tmp

if [ "$_installed" = "true" ]; then
  if [ "$_revoked" = "true" ]; then
    log_w "KEYBOX_INFO" "Keybox is revoked (${_revocation_source:-unknown}${_revocation_reason:+: $_revocation_reason})"
  elif [ "$_expired" = "true" ]; then
    log_w "KEYBOX_INFO" "Keybox is expired (${_expires_at:-no X.509 expiry date})"
  elif [ "$_aosp" = "true" ]; then
    log_w "KEYBOX_INFO" "AOSP default keybox needs replacement"
  elif [ "$_up_to_date" = "true" ]; then
    log_i "KEYBOX_INFO" "Keybox from $_source is valid and up to date"
  elif [ -n "$_source" ]; then
    log_i "KEYBOX_INFO" "Keybox from $_source: version $_source_version"
  else
    log_i "KEYBOX_INFO" "Keybox is installed"
  fi
  if [ "$_strong_ready" = "true" ]; then
    log_i "KEYBOX_INFO" "STRONG readiness: READY ($_strong_reason)"
  else
    log_w "KEYBOX_INFO" "STRONG readiness: NOT READY - $_strong_reason"
  fi
  if [ -n "$_rkp_vb_state" ]; then
    _manufacturer=$(getprop ro.product.manufacturer 2>/dev/null | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
    _rkp_brand_lc=$(printf '%s' "$_rkp_brand" | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
    if [ "$_rkp_vb_state" != "green" ]; then
      log_w "KEYBOX_INFO" "RKP provisioning recorded vb_state=$_rkp_vb_state - contradicts locked/VERIFIED, detectors will flag this keybox (VB key mismatch); try another keybox from the catalog"
    fi
    if [ -n "$_manufacturer" ] && [ -n "$_rkp_brand_lc" ] && [ "$_rkp_brand_lc" != "$_manufacturer" ]; then
      log_w "KEYBOX_INFO" "RKP provisioning brand '$_rkp_brand' != device manufacturer '$_manufacturer' - detectors will flag this keybox; try another keybox from the catalog"
    fi
    if [ "$_rkp_vb_state" = "green" ] && { [ -z "$_manufacturer" ] || [ -z "$_rkp_brand_lc" ] || [ "$_rkp_brand_lc" = "$_manufacturer" ]; }; then
      log_i "KEYBOX_INFO" "RKP provisioning consistent (brand=${_rkp_brand:-unknown}, vb_state=green)"
    fi
    unset _manufacturer _rkp_brand_lc
  fi
  if [ "$_rkp_sb_present" = "true" ]; then
    if [ "$_rkp_distinct" = "false" ]; then
      log_w "KEYBOX_INFO" "RKP: TEE and StrongBox chains share ONE intermediate (single keybox reuse) - detectors flag this; prefer a keybox with separate SB chains or mask StrongBox"
    elif [ "$_rkp_distinct" = "true" ]; then
      log_i "KEYBOX_INFO" "RKP: TEE and StrongBox chains have separate intermediates"
    fi
  fi
  [ "$_expires_soon" = "true" ] && log_w "KEYBOX_INFO" "Keybox expires soon: $_expires_at"
fi
if [ "$_sb_installed" = "true" ]; then
  if [ "$_sb_level" != "strongbox" ]; then
    log_w "KEYBOX_INFO" "Independent StrongBox file has an unrecognized certificate level"
  elif [ "$_sb_expired" = "true" ]; then
    log_w "KEYBOX_INFO" "Independent StrongBox keybox is expired (${_sb_expires_at:-unknown expiry})"
  else
    log_i "KEYBOX_INFO" "Independent StrongBox keybox present (certificate=${_sb_validity}, expiry=${_sb_expires_at:-unknown})"
  fi
fi
unset _installed _aosp _source _source_version _text _up_to_date _latest_version _revoked _softbanned _rkp _expires_at _expires_json _expired _serial _serial_dec _history_json _entry _provider _latest_for_source _is_private_val _checked_at _revocation_status _revocation_reason _revocation_source _revocation_checked_at _file_path _file_size _file_modified _cat_rev_status _esc_source _esc_source_version _esc_text _esc_latest _esc_serial _esc_checked _esc_rev_status _esc_rev_reason _esc_rev_source _esc_rev_checked _esc_file_path _esc_file_modified _esc_expires _expires_soon _strong_ready _strong_reason _esc_reason _rkp_prov _rkp_brand _rkp_vb_state _esc_rkp_brand _esc_rkp_vb _rkp_chains _rkp_sb_present _rkp_distinct _json_rkp_chains _rkp_distinct_json
log_i "KEYBOX_INFO" "Keybox info check complete"
write_webui_state
exit 0
