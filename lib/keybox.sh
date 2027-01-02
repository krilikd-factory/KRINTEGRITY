# shellcheck shell=sh
# Alphabet variables are defined in decode.sh (sourced via common.sh)

# Report validity of every PEM certificate in a keybox. Android does not
# consistently provide openssl, so read the X.509 DER validity fields with
# standard shell tools. Unknown or malformed certificates fail closed.
# Self-signed (root) certificates are trust anchors: verifiers do not gate
# on their dates, so an expired root does not condemn the chain.
keybox_cert_validity() {
  (
    _kv_tmp="${SPECTER_DIR:-/data/adb/krintegrity}/tmp"
    mkdir -p "$_kv_tmp" 2>/dev/null || { echo unknown; exit; }
    chmod 700 "$_kv_tmp" 2>/dev/null || true
    _kv_dir=$(mktemp -d "$_kv_tmp/specter-cert.XXXXXX") || { echo unknown; exit; }
    trap 'rm -rf "$_kv_dir"; rm -f "$_kv_dir.der" "$_kv_dir.res"' EXIT
    # Keybox XML may be minified, with PEM markers sharing a line with tags
    # or with each other; isolate every marker on its own line first.
    sed 's/-----BEGIN CERTIFICATE-----/\n-----BEGIN CERTIFICATE-----\n/g; s/-----END CERTIFICATE-----/\n-----END CERTIFICATE-----\n/g' "$1" \
    | awk -v dir="$_kv_dir" '
      /-----BEGIN CERTIFICATE-----/ { if (inside) { bad=1; exit } inside=1; n++; next }
      /-----END CERTIFICATE-----/ { if (!inside) { bad=1; exit } close(dir "/" n); inside=0; next }
      inside { gsub(/[[:space:]]/, ""); print > (dir "/" n) }
      END { if (bad || inside || !n) exit 1 }
    ' || { echo unknown; exit; }
    _kv_now=${2:-$(date -u +%Y%m%d%H%M%S 2>/dev/null)}
    case "$_kv_now" in *[!0-9]*|"") echo unknown; exit ;; esac
    _kv_result=valid
    : > "$_kv_dir.res"
    for _kv_file in "$_kv_dir"/*; do
      base64 -d < "$_kv_file" > "$_kv_dir.der" 2>/dev/null || { _kv_result=unknown; break; }
      _kv_status=$(od -An -v -tx1 "$_kv_dir.der" | tr -d ' \n' | awk -v now="$_kv_now" '
        function byte(p) { return index("0123456789abcdef", substr(hex,p,1))-1 }
        function number(p) { return byte(p)*16+byte(p+1) }
        function tlv(p, limit,  len,n,i) {
          if (p+3>limit || byte(p)<0 || byte(p+1)<0) return 0
          tag=substr(hex,p,2); len=number(p+2); p+=4
          if (len>=128) {
            n=len-128; if (n<1 || n>4 || p+n*2-1>limit) return 0
            len=0; for (i=0;i<n;i++) len=len*256+number(p+i*2); p+=n*2
          }
          start=p; end=p+len*2-1; nextpos=end+1
          return end<=limit
        }
        function xtime(p,e,  s,i,c,y) {
          s=""; for (i=p;i<=e;i+=2) { c=number(i); if(c<0 || c>127) return ""; s=s sprintf("%c",c) }
          if (tag=="17" && s ~ /^[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]Z$/) {
            y=substr(s,1,2)+0; return (y>=50 ? "19" : "20") substr(s,1,12)
          }
          if (tag=="18" && s ~ /^[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]Z$/) return substr(s,1,14)
          return ""
        }
        { hex=tolower($0); limit=length(hex)
          if (!tlv(1,limit) || tag!="30" || nextpos!=limit+1) exit 1
          if (!tlv(start,end) || tag!="30") exit 1
          tbsend=end; p=start
          if (!tlv(p,tbsend)) exit 1
          if (tag=="a0") { p=nextpos; if (!tlv(p,tbsend)) exit 1 }
          if (tag!="02") exit 1
          p=nextpos; if (!tlv(p,tbsend) || tag!="30") exit 1
          p=nextpos; ip=p; if (!tlv(p,tbsend) || tag!="30") exit 1
          issuer=substr(hex,ip,nextpos-ip)
          p=nextpos; if (!tlv(p,tbsend) || tag!="30") exit 1
          vnext=nextpos; vend=end; p=start
          if (!tlv(p,vend)) exit 1; before=xtime(start,end); p=nextpos
          if (!tlv(p,vend)) exit 1; after=xtime(start,end)
          if (before=="" || after=="" || before>after) exit 1
          p=vnext; sp=p; if (!tlv(p,tbsend) || tag!="30") exit 1
          subject=substr(hex,sp,nextpos-sp)
          if (now<before) _st="not_yet_valid"; else if (now>after) _st="expired"; else _st="valid"
          print _st "|" issuer "|" subject
        }
      ') || _kv_status=unknown
      case "$_kv_status" in
        valid\|*|expired\|*|not_yet_valid\|*) printf '%s\n' "$_kv_status" >> "$_kv_dir.res" ;;
        *) _kv_result=unknown; break ;;
      esac
    done
    if [ "$_kv_result" = "valid" ]; then
      # First out-of-date certificate wins, except a self-signed root that
      # actually anchors another certificate in the file: trust anchors are
      # not date-gated by verifiers, so its dates are ignored.
      _kv_result=$(awk -F'|' '
        { cst[NR]=$1; cis[NR]=$2; csb[NR]=$3 }
        END {
          for (i=1; i<=NR; i++) {
            if (cst[i]=="valid") continue
            if (cis[i]==csb[i]) {
              anchored=0
              for (j=1; j<=NR; j++) if (j!=i && cis[j]==csb[i]) anchored=1
              if (anchored) continue
            }
            print cst[i]; exit
          }
          print "valid"
        }' "$_kv_dir.res")
    fi
    rm -f "$_kv_dir.der" "$_kv_dir.res"
    echo "$_kv_result"
  )
}

# Earliest X.509 NotAfter among the leaf/intermediate certificates of a keybox,
# as YYYY-MM-DDTHH:MM:SSZ. Self-signed roots are trust anchors (not date-gated
# by verifiers) and are used only when no non-root certificate is present.
# Empty output on parse failure. Lets the WebUI show an expiry date and warn
# before a keybox (including the AOSP placeholder) lapses.
keybox_leaf_expiry() {
  (
    _ke_file="$1"
    [ -f "$_ke_file" ] || exit 0
    _ke_tmp="${SPECTER_DIR:-/data/adb/krintegrity}/tmp"
    mkdir -p "$_ke_tmp" 2>/dev/null || exit 0
    chmod 700 "$_ke_tmp" 2>/dev/null || true
    _ke_dir=$(mktemp -d "$_ke_tmp/specter-exp.XXXXXX") || exit 0
    trap 'rm -rf "$_ke_dir" "$_ke_dir.der"' EXIT
    sed 's/-----BEGIN CERTIFICATE-----/\n-----BEGIN CERTIFICATE-----\n/g; s/-----END CERTIFICATE-----/\n-----END CERTIFICATE-----\n/g' "$_ke_file" \
    | awk -v dir="$_ke_dir" '
      /-----BEGIN CERTIFICATE-----/ { if (inside) { bad=1; exit } inside=1; n++; next }
      /-----END CERTIFICATE-----/ { if (!inside) { bad=1; exit } close(dir "/" n); inside=0; next }
      inside { gsub(/[[:space:]]/, ""); print > (dir "/" n) }
      END { if (bad || inside || !n) exit 1 }
    ' || exit 0
    _ke_best=""; _ke_best_any=""
    for _ke_c in "$_ke_dir"/*; do
      [ -f "$_ke_c" ] || continue
      base64 -d < "$_ke_c" > "$_ke_dir.der" 2>/dev/null || continue
      _ke_line=$(od -An -v -tx1 "$_ke_dir.der" | tr -d ' \n' | awk '
        function byte(p){return index("0123456789abcdef",substr(hex,p,1))-1}
        function number(p){return byte(p)*16+byte(p+1)}
        function tlv(p,limit, len,n,i){
          if(p+3>limit||byte(p)<0||byte(p+1)<0)return 0
          tag=substr(hex,p,2);len=number(p+2);p+=4
          if(len>=128){n=len-128;if(n<1||n>4||p+n*2-1>limit)return 0;len=0;for(i=0;i<n;i++)len=len*256+number(p+i*2);p+=n*2}
          start=p;end=p+len*2-1;nextpos=end+1;return end<=limit
        }
        function xtime(p,e, s,i,c,y){
          s="";for(i=p;i<=e;i+=2){c=number(i);if(c<0||c>127)return "";s=s sprintf("%c",c)}
          if(tag=="17"&&s~/^[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]Z$/){y=substr(s,1,2)+0;return (y>=50?"19":"20") substr(s,1,12)}
          if(tag=="18"&&s~/^[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]Z$/)return substr(s,1,14)
          return ""
        }
        { hex=tolower($0);limit=length(hex)
          if(!tlv(1,limit)||tag!="30"||nextpos!=limit+1)exit 1
          if(!tlv(start,end)||tag!="30")exit 1
          tbsend=end;p=start
          if(!tlv(p,tbsend))exit 1
          if(tag=="a0"){p=nextpos;if(!tlv(p,tbsend))exit 1}
          if(tag!="02")exit 1
          p=nextpos;if(!tlv(p,tbsend)||tag!="30")exit 1
          p=nextpos;ip=p;if(!tlv(p,tbsend)||tag!="30")exit 1
          issuer=substr(hex,ip,nextpos-ip)
          p=nextpos;if(!tlv(p,tbsend)||tag!="30")exit 1
          vnext=nextpos;vend=end;p=start
          if(!tlv(p,vend))exit 1;before=xtime(start,end);p=nextpos
          if(!tlv(p,vend))exit 1;after=xtime(start,end)
          if(before==""||after=="")exit 1
          p=vnext;sp=p;if(!tlv(p,tbsend)||tag!="30")exit 1
          subject=substr(hex,sp,nextpos-sp)
          print after "|" (issuer==subject?"root":"leaf")
        }
      ') || continue
      _ke_after=${_ke_line%\|*}
      case "$_ke_after" in *[!0-9]*|"") continue ;; esac
      if [ -z "$_ke_best_any" ] || [ "$_ke_after" -lt "$_ke_best_any" ]; then _ke_best_any=$_ke_after; fi
      case "$_ke_line" in
        *"|leaf") if [ -z "$_ke_best" ] || [ "$_ke_after" -lt "$_ke_best" ]; then _ke_best=$_ke_after; fi ;;
      esac
    done
    rm -f "$_ke_dir.der"
    [ -n "$_ke_best" ] || _ke_best=$_ke_best_any
    [ -n "$_ke_best" ] || exit 0
    printf '%s\n' "$_ke_best" | sed 's/\(....\)\(..\)\(..\)\(..\)\(..\)\(..\)/\1-\2-\3T\4:\5:\6Z/'
  )
}

# True when FILE is the standard AOSP software-attestation keybox shipped as
# the default template by keystore backends (KriKey, KriKey,
# KriKey). Its certificates are valid and unrevoked, but it is not a
# usable hardware keybox. Match the fixed AOSP key material after stripping
# whitespace so reformatted copies are still detected.
keybox_is_aosp() {
  _kia_file="$1"
  [ -f "$_kia_file" ] || { unset _kia_file; return 1; }
  if tr -d '[:space:]' < "$_kia_file" 2>/dev/null | grep -F 'MHcCAQEEICHghkMqFRmEWc82OlD8FMnarfk19SfC39ceTW28QuVEoAoGCCqGSM49' >/dev/null; then
    unset _kia_file
    return 0
  fi
  unset _kia_file
  return 1
}

decode_keybox_blob() {
  _dkb_in="$1" _dkb_out="$2"
  _dkb_tmp_dir="${SPECTER_DIR:-/data/adb/krintegrity}/tmp"
  mkdir -p "$_dkb_tmp_dir" 2>/dev/null || return 1
  chmod 700 "$_dkb_tmp_dir" 2>/dev/null || true
  _dkb_tmp="$_dkb_tmp_dir/_dkb_$$.tmp"
  decode_substitution "$_dkb_in" "$_dkb_tmp" 2>/dev/null || { rm -f "$_dkb_tmp"; return 1; }
  base64 -d < "$_dkb_tmp" > "$_dkb_out" 2>/dev/null || { rm -f "$_dkb_tmp"; return 1; }
  rm -f "$_dkb_tmp"
  unset _dkb_in _dkb_out _dkb_tmp _dkb_tmp_dir
}

# shellcheck disable=SC3057,SC3052
_parse_serial() {
  _h="$1"
  case "${_h:0:1}" in "") return 1 ;; esac 2>/dev/null || { log_w "KEYBOX" "Shell lacks string slicing, skipping serial decode"; return 1; }
  case "$_h" in 30*) _h="${_h#30}" ;; *) return 1 ;; esac
  _l_hex="${_h:0:2}" _l_dec=$((16#$_l_hex))
  [ $_l_dec -ge 128 ] && _h="${_h:2 + ($_l_dec - 128) * 2}" || _h="${_h:2}"

  case "$_h" in 30*) _h="${_h#30}" ;; *) return 1 ;; esac
  _l_hex="${_h:0:2}" _l_dec=$((16#$_l_hex))
  [ $_l_dec -ge 128 ] && _h="${_h:2 + ($_l_dec - 128) * 2}" || _h="${_h:2}"

  case "$_h" in
    a0*)
      _ctx_len_hex="${_h:2:2}"
      _ctx_len=$((16#$_ctx_len_hex))
      _h="${_h:4 + _ctx_len * 2}"
      ;;
  esac

  case "$_h" in 02*) _h="${_h#02}" ;; *) return 1 ;; esac
  _l_hex="${_h:0:2}" _l_dec=$((16#$_l_hex))
  if [ $_l_dec -ge 128 ]; then
    _n=$((_l_dec - 128))
    _sl=$((16#${_h:2:_n * 2}))
    _serial_hex="${_h:2 + _n * 2:$_sl * 2}"
  else
    _serial_hex="${_h:2:$_l_dec * 2}"
  fi

  _serial=$(echo "$_serial_hex" | sed 's/^0*//')
  [ -z "$_serial" ] && _serial="0"
  return 0
}

decode_keybox_serial() {
  _b64=$(sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p; /-----END CERTIFICATE-----/q' "$1" | grep -v 'CERTIFICATE' | sed 's/^[[:space:]]*//' | tr -d '\n')
  [ -z "$_b64" ] && return 1
  _hex=$(echo "$_b64" | base64 -d 2>/dev/null | od -v -tx1 | awk 'BEGIN{ORS=""} {for(i=2;i<=NF;i++) printf "%s", $i}')
  [ -z "$_hex" ] && return 1
  _parse_serial "$_hex" || return 1
  echo "$_serial"
}

# Security-level metadata of the leaf certificate, independent of the optional
# RKP provisioning extension. Native OMK accepts both O=StrongBox/TEE and the
# legacy X.520 title attribute; WebUI telemetry must recognize the same chains.
keybox_leaf_security_level() {
  _klsl_b64=$(sed -n '/-----BEGIN CERTIFICATE-----/,/-----END CERTIFICATE-----/p; /-----END CERTIFICATE-----/q' "$1" 2>/dev/null | grep -v 'CERTIFICATE' | sed 's/^[[:space:]]*//' | tr -d '\n')
  [ -n "$_klsl_b64" ] || { unset _klsl_b64; echo unknown; return 0; }
  _klsl_hex=$(printf '%s' "$_klsl_b64" | base64 -d 2>/dev/null | od -v -tx1 | awk 'BEGIN{ORS=""} {for(i=2;i<=NF;i++) printf "%s", $i}')
  _klsl_level=unknown
  case "$_klsl_hex" in
    *55040a0c095374726f6e67426f78*|*55040a13095374726f6e67426f78*) _klsl_level=strongbox ;;
    *55040a0c03544545*|*55040a1303544545*) _klsl_level=tee ;;
    *55040c0c095374726f6e67426f78*|*55040c13095374726f6e67426f78*) _klsl_level=strongbox ;;
    *55040c0c03544545*|*55040c1303544545*) _klsl_level=tee ;;
  esac
  unset _klsl_b64 _klsl_hex
  echo "$_klsl_level"
  unset _klsl_level
}

hex_to_dec() {
  # Certificate serials are wider than 64 bits, so keep the big-integer
  # conversion in awk instead of a per-digit shell loop with subshells.
  awk -v h="$1" '
    BEGIN {
      h = tolower(h)
      out = "0"
      for (i = 1; i <= length(h); i++) {
        d = index("0123456789abcdef", substr(h, i, 1)) - 1
        if (d < 0) { print ""; exit 1 }
        carry = d
        res = ""
        for (j = length(out); j >= 1; j--) {
          x = (substr(out, j, 1) + 0) * 16 + carry
          res = (x % 10) res
          carry = int(x / 10)
        }
        while (carry > 0) {
          res = (carry % 10) res
          carry = int(carry / 10)
        }
        out = res
      }
      print out
    }
  '
}

# Shared catalog fetch. keybox.sh and keybox_info.sh run back to back in the
# action pipeline; a short cache keeps them from downloading it twice.
keybox_catalog() {
  _kc_cache="$SPECTER_DIR/cache/keybox_catalog.json"
  # Providers/softbans move slowly; Google revocation is checked separately.
  # An app-open --fresh check bypasses this cache.
  _kc_ttl="${KEYBOX_CATALOG_TTL:-1800}"
  if [ -s "$_kc_cache" ]; then
    _kc_age=$(( $(date +%s) - $(stat -c %Y "$_kc_cache" 2>/dev/null || echo 0) ))
    if [ "$_kc_age" -ge 0 ] && [ "$_kc_age" -lt "$_kc_ttl" ]; then
      cat "$_kc_cache"
      unset _kc_cache _kc_ttl _kc_age
      return 0
    fi
  fi
  _kc_json=""
  for _kc_url in "$CATALOG_URL" "$CATALOG_URL_FALLBACK"; do
    [ -n "$_kc_url" ] || continue
    _kc_try=$(download "$_kc_url") || _kc_try=""
    case "$_kc_try" in
      *'"entries"'*) _kc_json="$_kc_try"; break ;;
    esac
  done

  if [ -n "$_kc_json" ]; then
    ensure_dir "$SPECTER_DIR/cache"
    printf '%s' "$_kc_json" > "$_kc_cache" 2>/dev/null || true
    printf '%s' "$_kc_json"
    unset _kc_cache _kc_ttl _kc_age _kc_json _kc_url _kc_try
    return 0
  fi

  # A valid stale catalog is better than an outage: never overwrite the cache
  # with an error body, and keep serving the last known good copy.
  if [ -s "$_kc_cache" ] && grep -q '"entries"' "$_kc_cache" 2>/dev/null; then
    cat "$_kc_cache"
    unset _kc_cache _kc_ttl _kc_age _kc_json _kc_url _kc_try
    return 0
  fi

  unset _kc_cache _kc_ttl _kc_age _kc_json _kc_url _kc_try
  return 1
}

# True when the catalog cache is still within its TTL, so callers can skip a
# network probe before reusing it.
keybox_catalog_fresh() {
  _kcf_cache="$SPECTER_DIR/cache/keybox_catalog.json"
  _kcf_ttl="${KEYBOX_CATALOG_TTL:-300}"
  [ -s "$_kcf_cache" ] || { unset _kcf_cache _kcf_ttl; return 1; }
  _kcf_age=$(( $(date +%s) - $(stat -c %Y "$_kcf_cache" 2>/dev/null || echo 0) ))
  if [ "$_kcf_age" -ge 0 ] && [ "$_kcf_age" -lt "$_kcf_ttl" ]; then
    unset _kcf_cache _kcf_ttl _kcf_age
    return 0
  fi
  unset _kcf_cache _kcf_ttl _kcf_age
  return 1
}

# Print the path to a fresh (or newly downloaded) Google revocation cache.
_google_revocation_cache_file() {
  _grc_cache="$SPECTER_DIR/cache/google_revocation.json"
  _grc_ttl="${GOOGLE_REVOCATION_TTL:-3600}"
  _grc_file=""
  if [ -s "$_grc_cache" ]; then
    _grc_age=$(( $(date +%s) - $(stat -c %Y "$_grc_cache" 2>/dev/null || echo 0) ))
    if [ "$_grc_age" -ge 0 ] && [ "$_grc_age" -lt "$_grc_ttl" ]; then
      _grc_file="$_grc_cache"
    fi
  fi
  if [ -z "$_grc_file" ]; then
    _grc_resp=$(download "$GOOGLE_REVOCATION_URL") || _grc_resp=""
    if [ -n "$_grc_resp" ]; then
      ensure_dir "$SPECTER_DIR/cache"
      # Write atomically (tmp + rename) so a concurrent reader never sees a
      # partially downloaded revocation list.
      _grc_tmp="$_grc_cache.tmp.$$"
      cat > "$_grc_tmp" <<EOF
$_grc_resp
EOF
      if ! mv -f "$_grc_tmp" "$_grc_cache" 2>/dev/null; then rm -f "$_grc_tmp" 2>/dev/null || true; fi
      _grc_file="$_grc_cache"
    elif [ -s "$_grc_cache" ]; then
      # No answer: the last list still counts, a revoked keybox must not turn valid offline.
      _grc_file="$_grc_cache"
    fi
  fi
  [ -n "$_grc_file" ] && grep -q '"entries"' "$_grc_file" 2>/dev/null && printf '%s\n' "$_grc_file"
  unset _grc_cache _grc_ttl _grc_file _grc_resp _grc_age _grc_tmp
}

# Print "STATUS|REASON" for a certificate serial, or nothing when not listed.
# Google lists serials in string form (the hex string for RKP keys, the digit
# string the serial spells for classic keys); a few are listed by decimal
# integer value instead. Try the serial as given first, then its decimal form.
google_revocation_info() {
  _gri_file=$(_google_revocation_cache_file 2>/dev/null || true)
  [ -n "$_gri_file" ] || return 1
  _gri_dec=$(hex_to_dec "$1")
  _gri_obj=""
  for _gri_key in "$1" "$_gri_dec"; do
    [ -n "$_gri_key" ] || continue
    _gri_obj=$(tr -d '\n\r' < "$_gri_file" 2>/dev/null \
      | grep -o "\"$_gri_key\"[[:space:]]*:[[:space:]]*{[^}]*}" 2>/dev/null \
      | head -1 || true)
    [ -n "$_gri_obj" ] && break
  done
  if [ -z "$_gri_obj" ]; then
    unset _gri_file _gri_dec _gri_key _gri_obj
    return 1
  fi
  _gri_status=$(printf '%s' "$_gri_obj" | sed -n 's/.*"status"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  [ -n "$_gri_status" ] || { unset _gri_file _gri_dec _gri_obj _gri_status; return 1; }
  _gri_reason=$(printf '%s' "$_gri_obj" | sed -n 's/.*"reason"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  printf '%s|%s\n' "$_gri_status" "$_gri_reason"
  unset _gri_file _gri_dec _gri_key _gri_obj _gri_status _gri_reason
}

check_google_revocation() {
  [ -n "$(google_revocation_info "$1")" ]
}

# -- Device-pin (#46 B) ------------------------------------------------------
# Bind ONE keybox to this device so refreshes and the integrity rite KEEP it,
# and only a genuine Google revocation or a real cert/RKP expiry rotates it —
# instead of re-rolling a random catalog keybox every run (a detectable churn).
# Pin state lives in CONFIG_DIR (survives a module reinstall) plus a durable copy
# of the keybox bytes: a TAKR download URL is one-time, so the file itself must
# be kept, never re-fetched. All helpers fail safe and never abort under set -e.
keybox_pin_enabled() { [ "$(cfg_get toggle_keybox_pin 1)" = "1" ]; }

keybox_pinned_serial() {
  cat "$CONFIG_DIR/val/keybox_pin_serial.val" 2>/dev/null || true
}

# keybox_pin_write <serial> <source> <version> <active-keybox-path>
# Records the pin for the keybox just installed. A no-op when pinning is off or
# the file is the AOSP/software placeholder (which can never be a device keybox).
keybox_pin_write() {
  _kpw_ser="$1" _kpw_src="$2" _kpw_ver="$3" _kpw_box="$4"
  if ! keybox_pin_enabled; then unset _kpw_ser _kpw_src _kpw_ver _kpw_box; return 0; fi
  if [ -z "$_kpw_box" ] || [ ! -f "$_kpw_box" ] || keybox_is_aosp "$_kpw_box" 2>/dev/null; then
    unset _kpw_ser _kpw_src _kpw_ver _kpw_box; return 0
  fi
  mkdir -p "$CONFIG_DIR/val" 2>/dev/null || true
  printf '%s' "${_kpw_ser:-}" > "$CONFIG_DIR/val/keybox_pin_serial.val" 2>/dev/null || true
  printf '%s' "${_kpw_src:-}" > "$CONFIG_DIR/val/keybox_pin_source.val" 2>/dev/null || true
  printf '%s' "${_kpw_ver:-}" > "$CONFIG_DIR/val/keybox_pin_version.val" 2>/dev/null || true
  ensure_dir "$BACKUP_DIR" 2>/dev/null || true
  cat "$_kpw_box" > "$BACKUP_DIR/keybox.pinned.xml" 2>/dev/null || true
  unset _kpw_ser _kpw_src _kpw_ver _kpw_box
}

# Forget the pin — call only when the pinned keybox is genuinely dead
# (revoked / expired / AOSP), so a fresh one can be chosen and re-pinned.
keybox_pin_clear() {
  for _kpc_k in keybox_pin_serial keybox_pin_source keybox_pin_version; do
    printf '%s' "" > "$CONFIG_DIR/val/$_kpc_k.val" 2>/dev/null || true
  done
  rm -f "$BACKUP_DIR/keybox.pinned.xml" 2>/dev/null || true
  unset _kpc_k
}

# A persistent per-device number used to make the auto keybox pick DETERMINISTIC
# (a device that must choose — no pin yet, or the pin died — lands on the same
# entry every run instead of a fresh random one). Generated once from urandom,
# then reused; still device-specific, never shared across devices.
keybox_device_salt() {
  _kds_f="$CONFIG_DIR/val/device_salt.val"
  _kds_v=""
  if [ -f "$_kds_f" ]; then IFS= read -r _kds_v < "$_kds_f" 2>/dev/null || true; fi
  case "${_kds_v:-}" in ''|*[!0-9]*) _kds_v="" ;; esac
  if [ -z "$_kds_v" ]; then
    # Prefer the kernel UUID (present on every Android, no external tool); fall back to
    # urandom via hexdump, then to the PID. Whichever is used, the value is persisted
    # once and reused forever, so the per-device pick stays stable across boots.
    _kds_hex=$(cat /proc/sys/kernel/random/uuid 2>/dev/null | tr -d '-' | cut -c1-8)
    case "${_kds_hex:-}" in ''|*[!0-9A-Fa-f]*) _kds_hex="" ;; esac
    [ -n "$_kds_hex" ] || _kds_hex=$(hexdump -n 4 -e '4/4 "%08X"' /dev/urandom 2>/dev/null || true)
    case "${_kds_hex:-}" in ''|*[!0-9A-Fa-f]*) _kds_hex="" ;; esac
    if [ -n "$_kds_hex" ]; then _kds_v=$(( 0x${_kds_hex} )) 2>/dev/null || _kds_v=""; fi
    case "${_kds_v:-}" in ''|*[!0-9]*) _kds_v=$(( $$ + 1 )) ;; esac
    mkdir -p "$CONFIG_DIR/val" 2>/dev/null || true
    printf '%s' "$_kds_v" > "$_kds_f" 2>/dev/null || true
  fi
  printf '%s' "$_kds_v"
  unset _kds_f _kds_v _kds_hex
}

# One-time pin adoption (#46 B): when pinning is on but nothing is pinned yet and the
# installed keybox is healthy (valid cert, not the AOSP placeholder), bind THAT keybox
# to the device. This lets an already-good keybox — one installed before the pin
# feature existed — become the device pin on the next boot with no user action and
# without re-downloading/rotating it. Cert validity is checked live from the file, so
# it works even before keybox_info.json is refreshed. A dead/AOSP keybox is left alone.
keybox_pin_adopt_current() {  # <active-keybox-path>
  _kpa_box="$1"
  if ! keybox_pin_enabled; then unset _kpa_box; return 0; fi
  if [ -n "$(keybox_pinned_serial)" ]; then unset _kpa_box; return 0; fi
  if [ -z "$_kpa_box" ] || [ ! -f "$_kpa_box" ] || keybox_is_aosp "$_kpa_box" 2>/dev/null; then
    unset _kpa_box; return 0; fi
  if [ "$(keybox_cert_validity "$_kpa_box" 2>/dev/null || echo unknown)" != "valid" ]; then
    unset _kpa_box; return 0; fi
  _kpa_ser=$(decode_keybox_serial "$_kpa_box" 2>/dev/null || echo "")
  if [ -n "$_kpa_ser" ]; then
    keybox_pin_write "$_kpa_ser" "" "" "$_kpa_box"
    log_i "KEYBOX" "Adopted installed keybox as the device pin"
  fi
  unset _kpa_box _kpa_ser
}

find_kmInstallKeybox() {
  _fk_abi=$(getprop ro.product.cpu.abi 2>/dev/null || echo "arm64")
  _fk_lib_dir="/vendor/lib64"
  [ "$_fk_abi" != "arm64" ] && [ "$_fk_abi" != "x86_64" ] && _fk_lib_dir="/vendor/lib"
  _fk_bin=""
  for _fk_dir in "$_fk_lib_dir/hw" "$_fk_lib_dir" "/vendor/bin"; do
    _fk_bin=$(find "$_fk_dir" -iname "*kmInstallKeybox*" 2>/dev/null | head -1)
    [ -n "$_fk_bin" ] && break
  done
  echo "${_fk_bin:-}"
  unset _fk_abi _fk_lib_dir _fk_bin _fk_dir
}

# True if catalog entry for SOURCE/VERSION is softbanned.
keybox_is_softbanned() {
  echo "$1" | grep -o '"entries":\[[^]]*\]' | grep -o '{[^}]*"source":"'"$2"'"[^}]*"version":"'"$3"'"[^}]*}' | head -1 | grep -q '"softbanned":true'
}

# Print the active catalog entry for SOURCE/VERSION, if one exists.
# Revoked, softbanned, and expired RKP entries are treated as inactive.
keybox_select_entry() {
  _kse_hist="$1" _kse_src="$2" _kse_ver="$3"
  printf '%s' "$_kse_hist" \
    | grep -o '"entries":\[[^]]*\]' \
    | grep -o '{[^}]*}' \
    | grep -v '"revoked":true' \
    | grep -v '"softbanned":true' \
    | keybox_filter_expired_rkp \
    | awk -v src="$_kse_src" -v ver="$_kse_ver" \
        'index($0, "\"source\":\"" src "\"") && index($0, "\"version\":\"" ver "\"") { print; exit }'
  unset _kse_hist _kse_src _kse_ver
}

# True if an RKP catalog entry has reached its X.509 expiry.
# $1 = one JSON entry, $2 = optional fixed now (UTC ISO) for tests.
keybox_rkp_expired() {
  _kre_entry="$1"
  _kre_now="${2:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"

  printf '%s' "$_kre_entry" | grep -Eq '"rkp"[[:space:]]*:[[:space:]]*true' || {
    unset _kre_entry _kre_now
    return 1
  }

  _kre_exp=$(printf '%s' "$_kre_entry" | sed -n 's/.*"expires_at"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  if [ -z "$_kre_exp" ]; then
    unset _kre_entry _kre_now _kre_exp
    return 0
  fi

  _kre_exp=$(printf '%s' "$_kre_exp" | sed 's/\.[0-9]*Z$/Z/')
  case "$_kre_exp" in *Z) ;; *) _kre_exp="${_kre_exp}Z" ;; esac
  _kre_now=$(printf '%s' "$_kre_now" | sed 's/\.[0-9]*Z$/Z/')
  case "$_kre_now" in *Z) ;; *) _kre_now="${_kre_now}Z" ;; esac

  awk -v expiry="$_kre_exp" -v now="$_kre_now" 'BEGIN { exit !(expiry <= now) }'
  _kre_rc=$?
  unset _kre_entry _kre_now _kre_exp
  return $_kre_rc
}

# Drop expired RKP entries from a newline-separated candidate list.
keybox_filter_expired_rkp() {
  while IFS= read -r _kfe_line || [ -n "$_kfe_line" ]; do
    [ -n "$_kfe_line" ] || continue
    keybox_rkp_expired "$_kfe_line" && continue
    printf '%s\n' "$_kfe_line"
  done
  unset _kfe_line
}

# Keep only the RKP entry with the latest expires_at; leave non-RKP entries.
keybox_dedupe_rkp_freshest() {
  awk '
    function field(obj, key,   r) {
      if (!match(obj, "\"" key "\":\"[^\"]*\"")) return ""
      r = substr(obj, RSTART, RLENGTH)
      sub("^\"" key "\":\"", "", r)
      sub("\"$", "", r)
      return r
    }
    {
      if ($0 ~ /"rkp":true/) {
        expiry = field($0, "expires_at")
        if (best == "" || expiry > best) {
          best = expiry
          bestline = $0
        }
      } else {
        print $0
      }
    }
    END { if (bestline != "") print bestline }
  '
}

# Prefer active (non-softbanned) candidates. stdin: one JSON object per line
# with source/version. $1 = full catalog JSON. stdout: preferred pool.
keybox_prefer_active() {
  _kpa_hist="$1"
  KEYBOX_CATALOG="$_kpa_hist" awk '
    function field(obj, key,   r) {
      if (!match(obj, "\"" key "\":\"[^\"]*\"")) return ""
      r = substr(obj, RSTART, RLENGTH)
      sub("^\"" key "\":\"", "", r)
      sub("\"$", "", r)
      return r
    }
    BEGIN {
      hist = ENVIRON["KEYBOX_CATALOG"]
      if (match(hist, /"entries":\[[^]]*\]/)) {
        hist = substr(hist, RSTART, RLENGTH)
      } else {
        hist = ""
      }
      while (match(hist, /\{[^{}]*\}/)) {
        obj = substr(hist, RSTART, RLENGTH)
        hist = substr(hist, RSTART + RLENGTH)
        src = field(obj, "source")
        ver = field(obj, "version")
        if (src != "" && ver != "") {
          soft[src SUBSEP ver] = (obj ~ /"softbanned":true/) ? 1 : 0
        }
      }
    }
    {
      src = field($0, "source")
      ver = field($0, "version")
      if (((src SUBSEP ver) in soft) && soft[src, ver]) {
        softout = softout $0 "\n"
      } else {
        activeout = activeout $0 "\n"
      }
    }
    END {
      if (activeout != "") printf "%s", activeout
      else printf "%s", softout
    }
  '
  unset _kpa_hist
}

# Latest version for PROVIDER from catalog, preferring non-softbanned and non-revoked.
keybox_latest_for_provider() {
  _klp_hist="$1"
  _klp_prov="$2"
  _klp_entries=$(echo "$_klp_hist" | grep -o '"entries":\[[^]]*\]' | grep -o '{[^}]*"source":"'"$_klp_prov"'"[^}]*}' | grep -v '"revoked":true' | keybox_filter_expired_rkp | keybox_dedupe_rkp_freshest)
  _klp_ver=$(printf '%s\n' "$_klp_entries" | grep -v '"softbanned":true' | sed 's/.*"version":"\([^"]*\)".*/\1/' | sort -rn | head -1)
  [ -z "$_klp_ver" ] && _klp_ver=$(printf '%s\n' "$_klp_entries" | grep '"softbanned":true' | sed 's/.*"version":"\([^"]*\)".*/\1/' | sort -rn | head -1)
  echo "$_klp_ver"
  unset _klp_hist _klp_prov _klp_entries _klp_ver
}

# keybox_rkp_score <decoded-keybox-file> <manufacturer>
# Ranks a DOWNLOADED keybox by how well its Google-signed RKP metadata matches a
# legitimate device, printing "<score> <vb> <brandmatch> <distinct>". Score 0-7:
#   +4 vb_state green, +2 donor brand == device manufacturer, +1 TEE and StrongBox
# intermediates were both read and differ (one chain proves nothing). Higher is
# better; 7 is green + brand match + distinct. An unreadable field scores 0 for
# that part - it never guesses. Reads only; used by the auto picker in keybox.sh.
keybox_rkp_score() {
  _krs_file="$1"
  _krs_mfr=$(printf '%s' "${2:-}" | tr '[:upper:]' '[:lower:]')
  _krs_score=0; _krs_vb="unknown"; _krs_bm=0; _krs_distinct=0
  _krs_prov=$(keybox_rkp_provisioning "$_krs_file" 2>/dev/null || true)
  if [ -n "$_krs_prov" ]; then
    _krs_brand=$(printf '%s' "$_krs_prov" | cut -d'|' -f1 | tr '[:upper:]' '[:lower:]')
    _krs_vb=$(printf '%s' "$_krs_prov" | cut -d'|' -f2)
    [ -n "$_krs_vb" ] || _krs_vb="unknown"
    [ "$_krs_vb" = "green" ] && _krs_score=$((_krs_score + 4))
    if [ -n "$_krs_mfr" ] && [ -n "$_krs_brand" ] && [ "$_krs_brand" = "$_krs_mfr" ]; then
      _krs_bm=1; _krs_score=$((_krs_score + 2))
    fi
  fi
  _krs_chains=$(keybox_rkp_chains "$_krs_file" 2>/dev/null || true)
  if [ -n "$_krs_chains" ]; then
    _krs_tee=$(printf '%s\n' "$_krs_chains" | awk -F'|' '$1=="tee"{print $4; exit}')
    _krs_sb=$(printf '%s\n' "$_krs_chains" | awk -F'|' '$1=="strongbox"{print $4; exit}')
    # Both must be known to be compared: a missing one is not "distinct".
    if [ -n "$_krs_tee" ] && [ -n "$_krs_sb" ] && [ "$_krs_tee" != "$_krs_sb" ]; then
      _krs_distinct=1
    fi
  fi
  [ "$_krs_distinct" = 1 ] && _krs_score=$((_krs_score + 1))
  printf '%s %s %s %s\n' "$_krs_score" "$_krs_vb" "$_krs_bm" "$_krs_distinct"
  unset _krs_file _krs_mfr _krs_score _krs_vb _krs_bm _krs_distinct _krs_prov _krs_brand _krs_chains _krs_tee _krs_sb
}

# keybox_rkp_provisioning <keybox-file>
# Reads the RKP provisioning extension (OID 1.3.6.1.4.1.11129.2.1.30) from the
# first certificate in the chain that carries it and prints "brand|vb_state"
# (e.g. "nubia|orange"). Both are recorded INSIDE the Google-signed chain at
# provisioning time, so they cannot be patched — a keybox provisioned on an
# unlocked (orange) or foreign-brand donor is what detectors flag as the
# "VB KEY MISMATCH" / RKP-manufacturer contradiction. Prints nothing and
# returns 1 when no provisioning metadata is found (never guesses).
keybox_rkp_provisioning() {
  _krp_file="$1"
  [ -f "$_krp_file" ] || return 1
  _krp_dir="${TMPDIR:-/data/local/tmp}/.krp.$$"
  rm -rf "$_krp_dir" 2>/dev/null
  mkdir -p "$_krp_dir" 2>/dev/null || { unset _krp_file _krp_dir; return 1; }
  sed 's/-----BEGIN CERTIFICATE-----/\n-----BEGIN CERTIFICATE-----\
/g; s/-----END CERTIFICATE-----/\n-----END CERTIFICATE-----\
/g' "$_krp_file" |
    awk -v d="$_krp_dir" '
      /-----BEGIN CERTIFICATE-----/ { inside=1; n++; next }
      /-----END CERTIFICATE-----/ { inside=0; next }
      inside { print > (d "/cert" n ".pem") }
    '
  _krp_out=""
  for _krp_c in "$_krp_dir"/cert*.pem; do
    [ -f "$_krp_c" ] || continue
    _krp_hex=$(sed 's/^[[:space:]]*//' "$_krp_c" | grep -v 'CERTIFICATE' | tr -d '\n' |
      base64 -d 2>/dev/null | od -v -tx1 | awk 'BEGIN{ORS=""} {for(i=2;i<=NF;i++) printf "%s", $i}')
    [ -n "$_krp_hex" ] || continue
    case "$_krp_hex" in
      *2b06010401d67902011e*) ;;
      *) continue ;;
    esac
    _krp_out=$(awk '
      function bval(pos) { return strtonum_hex(substr(h, pos, 2)) }
      function strtonum_hex(s,   i, d, v) {
        v = 0
        for (i = 1; i <= length(s); i++) { d = index("0123456789abcdef", substr(s, i, 1)) - 1; if (d < 0) return -1; v = v * 16 + d }
        return v
      }
      function cbor_head(pos,   ib) {
        ib = bval(pos); pos += 2
        c_major = int(ib / 32); c_ai = ib % 32
        if (c_ai < 24) { c_len = c_ai }
        else if (c_ai == 24) { c_len = bval(pos); pos += 2 }
        else if (c_ai == 25) { c_len = strtonum_hex(substr(h, pos, 4)); pos += 4 }
        else if (c_ai == 26) { c_len = strtonum_hex(substr(h, pos, 8)); pos += 8 }
        else if (c_ai == 27) { c_len = strtonum_hex(substr(h, pos, 16)); pos += 16 }
        else { c_len = -1 }
        c_next = pos
      }
      function cbor_skip(pos,   i, n, m) {
        cbor_head(pos); pos = c_next
        m = c_major; n = c_len
        if (m == 0 || m == 1) return pos
        if (m == 7) return pos
        if (m == 2 || m == 3) return pos + n * 2
        if (m == 6) return cbor_skip(pos)
        if (m == 4) { for (i = 0; i < n; i++) pos = cbor_skip(pos); return pos }
        if (m == 5) { for (i = 0; i < n * 2; i++) pos = cbor_skip(pos); return pos }
        return -1
      }
      function cbor_text(pos,   i) {
        cbor_head(pos)
        if (c_major != 3 || c_len < 0 || c_len > 64) { r_ok = 0; return }
        r_text = ""
        for (i = 0; i < c_len; i++) r_text = r_text sprintf("%c", bval(c_next + i * 2))
        r_ok = 1
      }
      BEGIN {
        h = ARGV[1]; ARGV[1] = ""
        p = index(h, "2b06010401d67902011e")
        if (p == 0) exit 1
        pos = p + 20
        if (bval(pos) != 4) exit 1
        pos += 2
        lb = bval(pos); pos += 2
        if (lb >= 128) pos += (lb - 128) * 2
        cbor_head(pos)
        if (c_major != 5) exit 1
        n = c_len; pos = c_next
        brand = ""; vb = ""
        for (i = 0; i < n; i++) {
          cbor_head(pos)
          key = (c_major == 0) ? c_len : -1
          pos = c_next
          if (key == 3 || key == 8) {
            cbor_text(pos)
            if (r_ok) { if (key == 3) brand = r_text; else vb = r_text }
          }
          pos = cbor_skip(pos)
        }
        printf "%s|%s", brand, vb
      }
    ' "$_krp_hex")
    [ -n "$_krp_out" ] && break
  done
  rm -rf "$_krp_dir" 2>/dev/null
  [ -n "$_krp_out" ] || { unset _krp_file _krp_dir _krp_c _krp_hex _krp_out; return 1; }
  printf '%s\n' "$_krp_out"
  unset _krp_file _krp_dir _krp_c _krp_hex _krp_out
}

# keybox_rkp_chains <keybox-file>
# Per-chain RKP report. A keybox can carry SEVERAL chains (a TEE chain and a
# StrongBox chain, provisioned from different donor batches). Prints one line
# per chain that carries the provisioning extension (OID 1.3.6.1.4.1.11129.2.1.30):
#   type|brand|vb_state|intermediate_id
# where
#   type            - "tee" / "strongbox" / "unknown", from the leaf subject's
#                     organizationName: the DER pattern 55040a0c03+"TEE" resp.
#                     55040a0c09+"StrongBox" (O=..., UTF8String). A heuristic —
#                     "unknown" when neither pattern is present, never guessed.
#   intermediate_id - first 12 hex of md5 over the PEM block that FOLLOWS the
#                     leaf (its issuer). TEE and SB chains provisioned from
#                     different batches have DIFFERENT intermediates; a single
#                     keybox serving both shares one — that shared intermediate
#                     is what detectors flag as "single keybox reuse" (Honeypot
#                     A2 / Duck TEE note). Empty when the leaf is the last block.
# Prints nothing and returns 1 when no provisioning extension exists anywhere.
keybox_rkp_chains() {
  _krc_file="$1"
  [ -f "$_krc_file" ] || return 1
  _krc_dir="${TMPDIR:-/data/local/tmp}/.krc.$$"
  rm -rf "$_krc_dir" 2>/dev/null
  mkdir -p "$_krc_dir" 2>/dev/null || { unset _krc_file _krc_dir; return 1; }
  sed 's/-----BEGIN CERTIFICATE-----/\n-----BEGIN CERTIFICATE-----\
/g; s/-----END CERTIFICATE-----/\n-----END CERTIFICATE-----\
/g' "$_krc_file" |
    awk -v d="$_krc_dir" '
      /-----BEGIN CERTIFICATE-----/ { inside=1; n++; next }
      /-----END CERTIFICATE-----/ { inside=0; next }
      inside { print > (d "/cert" n ".pem") }
    '
  _krc_out=""
  _krc_pend=""        # deferred "type|brand|vb" of the previous leaf, awaits its issuer id
  _krc_i=1
  while [ -f "$_krc_dir/cert$_krc_i.pem" ]; do
    _krc_c="$_krc_dir/cert$_krc_i.pem"
    _krc_hex=$(sed 's/^[[:space:]]*//' "$_krc_c" | grep -v 'CERTIFICATE' | tr -d '\n' |
      base64 -d 2>/dev/null | od -v -tx1 | awk 'BEGIN{ORS=""} {for(i=2;i<=NF;i++) printf "%s", $i}')
    if [ -n "$_krc_pend" ]; then
      # The block right after a leaf is its issuer: identify it, then flush the line.
      _krc_im=$(md5sum "$_krc_c" 2>/dev/null | awk '{print substr($1,1,12)}')
      _krc_out="${_krc_out}${_krc_pend}|${_krc_im}
"
      _krc_pend=""
    fi
    case "$_krc_hex" in
      *2b06010401d67902011e*)
        # O=... may be UTF8String (0c) or PrintableString (13) — real chains
        # use both (e.g. a TEE leaf as 55040a1303"TEE").
        case "$_krc_hex" in
          *55040a0c095374726f6e67426f78*|*55040a13095374726f6e67426f78*) _krc_type="strongbox" ;;
          *55040a0c03544545*|*55040a1303544545*)                         _krc_type="tee" ;;
          *)                                                              _krc_type="unknown" ;;
        esac
        _krc_prov=$(awk '
          function bval(pos) { return strtonum_hex(substr(h, pos, 2)) }
          function strtonum_hex(s,   i, d, v) {
            v = 0
            for (i = 1; i <= length(s); i++) { d = index("0123456789abcdef", substr(s, i, 1)) - 1; if (d < 0) return -1; v = v * 16 + d }
            return v
          }
          function cbor_head(pos,   ib) {
            ib = bval(pos); pos += 2
            c_major = int(ib / 32); c_ai = ib % 32
            if (c_ai < 24) { c_len = c_ai }
            else if (c_ai == 24) { c_len = bval(pos); pos += 2 }
            else if (c_ai == 25) { c_len = strtonum_hex(substr(h, pos, 4)); pos += 4 }
            else if (c_ai == 26) { c_len = strtonum_hex(substr(h, pos, 8)); pos += 8 }
            else if (c_ai == 27) { c_len = strtonum_hex(substr(h, pos, 16)); pos += 16 }
            else { c_len = -1 }
            c_next = pos
          }
          function cbor_skip(pos,   i, n, m) {
            cbor_head(pos); pos = c_next
            m = c_major; n = c_len
            if (m == 0 || m == 1) return pos
            if (m == 7) return pos
            if (m == 2 || m == 3) return pos + n * 2
            if (m == 6) return cbor_skip(pos)
            if (m == 4) { for (i = 0; i < n; i++) pos = cbor_skip(pos); return pos }
            if (m == 5) { for (i = 0; i < n * 2; i++) pos = cbor_skip(pos); return pos }
            return -1
          }
          function cbor_text(pos,   i) {
            cbor_head(pos)
            if (c_major != 3 || c_len < 0 || c_len > 64) { r_ok = 0; return }
            r_text = ""
            for (i = 0; i < c_len; i++) r_text = r_text sprintf("%c", bval(c_next + i * 2))
            r_ok = 1
          }
          BEGIN {
            h = ARGV[1]; ARGV[1] = ""
            p = index(h, "2b06010401d67902011e")
            if (p == 0) exit 1
            pos = p + 20
            if (bval(pos) != 4) exit 1
            pos += 2
            lb = bval(pos); pos += 2
            if (lb >= 128) pos += (lb - 128) * 2
            cbor_head(pos)
            if (c_major != 5) exit 1
            n = c_len; pos = c_next
            brand = ""; vb = ""
            for (i = 0; i < n; i++) {
              cbor_head(pos)
              key = (c_major == 0) ? c_len : -1
              pos = c_next
              if (key == 3 || key == 8) {
                cbor_text(pos)
                if (r_ok) { if (key == 3) brand = r_text; else vb = r_text }
              }
              pos = cbor_skip(pos)
            }
            printf "%s|%s", brand, vb
          }
        ' "$_krc_hex")
        [ -n "$_krc_prov" ] && _krc_pend="$_krc_type|$_krc_prov"
        ;;
    esac
    _krc_i=$((_krc_i + 1))
  done
  # A leaf that is the last block: no issuer follows, id stays empty.
  [ -n "$_krc_pend" ] && _krc_out="${_krc_out}${_krc_pend}|
"
  rm -rf "$_krc_dir" 2>/dev/null
  [ -n "$_krc_out" ] || { unset _krc_file _krc_dir _krc_c _krc_hex _krc_out _krc_pend _krc_i _krc_im _krc_type _krc_prov; return 1; }
  printf '%s' "$_krc_out"
  unset _krc_file _krc_dir _krc_c _krc_hex _krc_out _krc_pend _krc_i _krc_im _krc_type _krc_prov
}
