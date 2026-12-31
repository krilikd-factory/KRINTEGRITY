#!/system/bin/sh
# shellcheck shell=ksh
# KRINTEGRITY — install a keybox that the WebUI fetched from the TAKR repo.
#
# TAKR (keybox.kowx712.cc) gates every download behind a Cloudflare Turnstile
# challenge, so the shell cannot fetch it. Instead the WebUI loads TAKR in an
# iframe (the challenge is solved there, at TAKR's own origin, where the
# domain-locked site key is valid), receives a one-time download URL by
# postMessage, fetches the raw <AndroidAttestation> XML cross-origin and writes
# it to a temp file. This script validates that file the same way the catalog
# download path does and installs it into the active keystore.
#   keybox_import.sh <path-to-raw-keybox.xml> [source-label] [version]
#
# NO `set -e` here on purpose. Every step below is explicitly guarded with
# `|| die`, and this script runs on a monolith where the vendored engines are
# not standalone modules — so helper functions (module_detect via detect_*,
# decode_keybox_serial, cert parsers) legitimately return non-zero. Under
# `set -e` an unguarded `VAR=$(helper)` would abort the whole script SILENTLY,
# which is the bug that made every TAKR import die right after the first log
# line with no diagnosable reason. Explicit guards give a real message instead.
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

_src="${1:-}"
[ -n "$_src" ] && [ -f "$_src" ] || die "keybox_import: source file missing"
# The WebUI's temp is single-use; drop it on the way out whatever happens.
trap 'rm -f "$_src" 2>/dev/null' EXIT

log_i "KEYBOX" "Importing keybox from TAKR ($KEYBOX_REPO_URL)"

detect_keystore_manager
ksm_available || die "No keystore engine (KriKey) data directory found"

# It must be a real keybox: an attestation key block and an identifier. Match the
# algorithm attribute tolerantly (case, quote style, surrounding spacing) — a
# valid keybox fetched from TAKR must never be refused over cosmetic XML
# formatting. The Tricky Addon writes the fetched XML verbatim with no key-tag
# check at all, so fall back to generic key/cert material before refusing.
_has_ecdsa=$(grep -iE '<Key[[:space:]]+algorithm=["'"'"']?ecdsa' "$_src" 2>/dev/null | head -1)
_has_rsa=$(grep -iE '<Key[[:space:]]+algorithm=["'"'"']?rsa' "$_src" 2>/dev/null | head -1)
_has_id=$(( $(grep -c '<serial>' "$_src" 2>/dev/null || true) + $(grep -c 'DeviceID' "$_src" 2>/dev/null || true) ))
_has_keymat=$(grep -icE 'PRIVATE KEY|<PrivateKey|<CertificateChain|<Certificate' "$_src" 2>/dev/null || true)
if [ -z "$_has_ecdsa" ] && [ -z "$_has_rsa" ] && [ "${_has_keymat:-0}" -eq 0 ]; then
  die "keybox_import: no attestation key/certificate material in the file"
fi
[ "$_has_id" -eq 0 ] && die "keybox_import: no serial/DeviceID in the file"
[ -n "$_has_ecdsa" ] || log_w "KEYBOX" "Imported keybox has no explicit ECDSA block"

# Never install the AOSP/software placeholder — it cannot pass attestation.
if keybox_is_aosp "$_src" 2>/dev/null; then
  die "keybox_import: this is the AOSP/software keybox — refusing"
fi

# The certificate chain should be valid. Our openssl-free X.509 parser fails
# CLOSED to "unknown" on cert encodings it cannot read (e.g. some RKP chains);
# the Tricky Addon does no cert check at all, so treat "unknown" as a warning and
# install anyway, refusing only a certificate we can positively read as lapsed.
_validity=$(keybox_cert_validity "$_src")
case "$_validity" in
  valid) : ;;
  expired|not_yet_valid) die "keybox_import: certificate is $_validity" ;;
  *) log_w "KEYBOX" "Certificate validity '$_validity' (dates unreadable); installing anyway" ;;
esac

# Refuse anything Google already revoked (best-effort: only when online).
_serial=$(decode_keybox_serial "$_src" 2>/dev/null || echo "")
if [ -n "$_serial" ]; then
  if check_network 2>/dev/null; then
    if check_google_revocation "$_serial"; then
      die "keybox_import: this keybox is revoked by Google"
    fi
    log_i "KEYBOX" "Imported keybox is not revoked (serial $_serial)"
  else
    log_w "KEYBOX" "Offline: skipping Google revocation check"
  fi
else
  log_w "KEYBOX" "Could not extract serial for the revocation check"
fi

ksm_install_keybox "$_src" || die "keybox_import: failed to install into $KSM_KEYBOX"

# A fresh manual import supersedes any pending catalog selection and the
# "private keybox" marker, so the next action run keeps this keybox.
printf '%s' "" > "$CONFIG_DIR/val/keybox_private.val" 2>/dev/null || true
printf '%s' "" > "$CONFIG_DIR/val/keybox_select_source.val" 2>/dev/null || true
printf '%s' "" > "$CONFIG_DIR/val/keybox_select_version.val" 2>/dev/null || true

# Stamp the provenance — a source label (default "Imported"; the WebUI's TAKR flow
# passes "TAKR"), an optional version, and the serial it belongs to — so keybox_info
# shows a real source instead of a blank "—". The serial lets keybox_info drop this
# label automatically once a different keybox is installed by another path.
printf '%s' "${2:-Imported}" > "$CONFIG_DIR/val/keybox_import_source.val" 2>/dev/null || true
printf '%s' "${3:-}" > "$CONFIG_DIR/val/keybox_import_version.val" 2>/dev/null || true
printf '%s' "${_serial:-}" > "$CONFIG_DIR/val/keybox_import_serial.val" 2>/dev/null || true

# Device-pin (#46 B): bind this imported keybox to the device and keep a durable
# copy of its bytes. A TAKR download URL is one-time, so the file itself is what
# lets a later rite/reinstall reuse the SAME keybox instead of churning to a new
# one. From here the rite keeps it until it is genuinely revoked/expired.
keybox_pin_write "${_serial:-}" "${2:-Imported}" "${3:-}" "$KSM_KEYBOX"

# RKP provisioning verdict. The extension (Google-signed, inside cert[0]) records
# the brand and verified-boot state of the donor device this keybox was
# provisioned on. Detectors compare it against the attested boot state, so a
# keybox provisioned on an unlocked ("orange") or different-brand donor shows up
# as a VB key mismatch. It cannot be edited — it sits under Google's signature —
# so surface a loud warning and let the user pick another entry from the catalog.
_rkp_prov=$(keybox_rkp_provisioning "$KSM_KEYBOX" 2>/dev/null || true)
if [ -n "$_rkp_prov" ]; then
  _rkp_brand="${_rkp_prov%%\|*}"
  _rkp_vb="${_rkp_prov#*\|}"
  [ "$_rkp_vb" = "$_rkp_prov" ] && _rkp_vb=""
  _manufacturer=$(getprop ro.product.manufacturer 2>/dev/null | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
  _rkp_brand_lc=$(printf '%s' "$_rkp_brand" | tr '[:upper:]' '[:lower:]' 2>/dev/null || echo "")
  _rkp_bad=""
  if [ -n "$_rkp_vb" ] && [ "$_rkp_vb" != "green" ]; then
    _rkp_bad="vb_state=$_rkp_vb (expected green)"
  fi
  if [ -n "$_manufacturer" ] && [ -n "$_rkp_brand_lc" ] && [ "$_rkp_brand_lc" != "$_manufacturer" ]; then
    _rkp_bad="${_rkp_bad:+$_rkp_bad, }brand=$_rkp_brand (device is $_manufacturer)"
  fi
  if [ -n "$_rkp_bad" ]; then
    log_w "KEYBOX" "RKP provisioning mismatch ($_rkp_bad) - detectors will flag this keybox; try another one from the catalog"
  else
    log_i "KEYBOX" "RKP provisioning consistent (brand=${_rkp_brand:-unknown}, vb_state=${_rkp_vb:-unknown})"
  fi
  unset _rkp_prov _rkp_brand _rkp_vb _manufacturer _rkp_brand_lc _rkp_bad
else
  log_d "KEYBOX" "No RKP provisioning extension in the imported keybox"
fi

# Per-chain verdict: TEE and StrongBox chains living in ONE keybox must not
# share an intermediate — real devices are always provisioned in separate
# batches, so a shared intermediate is the hard "single keybox reuse" tell
# (Honeypot A2). The user just installed this file, so say it at once.
_rkp_chains=$(keybox_rkp_chains "$KSM_KEYBOX" 2>/dev/null || true)
if [ -n "$_rkp_chains" ]; then
  _rc_see_tee=false; _rc_see_sb=false; _rc_im_first=""; _rc_shared=false
  while IFS='|' read -r _rc_type _rc_brand _rc_vb _rc_im; do
    [ -n "$_rc_type" ] || continue
    case "$_rc_type" in
      strongbox) _rc_see_sb=true ;;
      tee)       _rc_see_tee=true ;;
    esac
    if [ -n "$_rc_im" ]; then
      if [ -z "$_rc_im_first" ]; then _rc_im_first="$_rc_im"
      elif [ "$_rc_im" = "$_rc_im_first" ]; then _rc_shared=true; fi
    fi
  done <<_KRCIEOF
$_rkp_chains
_KRCIEOF
  if [ "$_rc_see_tee" = "true" ] && [ "$_rc_see_sb" = "true" ]; then
    if [ "$_rc_shared" = "true" ]; then
      log_w "KEYBOX" "RKP: TEE and StrongBox chains share ONE intermediate (single keybox reuse) - detectors flag this; prefer a keybox with separate SB chains or mask StrongBox"
    else
      log_i "KEYBOX" "RKP: TEE and StrongBox chains have separate intermediates"
    fi
  fi
  unset _rc_type _rc_brand _rc_vb _rc_im _rc_see_tee _rc_see_sb _rc_im_first _rc_shared
fi
unset _rkp_chains

log_i "KEYBOX" "Keybox imported and installed (source ${2:-Imported})"
echo "ok"
