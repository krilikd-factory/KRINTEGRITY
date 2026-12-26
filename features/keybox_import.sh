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
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

_src="${1:-}"
[ -n "$_src" ] && [ -f "$_src" ] || die "keybox_import: source file missing"
# The WebUI's temp is single-use; drop it on the way out whatever happens.
trap 'rm -f "$_src" 2>/dev/null' EXIT

log_i "KEYBOX" "Importing keybox from TAKR ($KEYBOX_REPO_URL)"

detect_keystore_manager
ksm_available || die "No keystore manager (Tricky Store / TEESimulator / OhMyKeymint) data directory found"

# It must be a real keybox: an attestation key block and an identifier.
_has_ecdsa=$(sed -n '/<Key algorithm="ecdsa">/,/<\/Key>/p' "$_src" 2>/dev/null)
_has_rsa=$(sed -n '/<Key algorithm="rsa">/,/<\/Key>/p' "$_src" 2>/dev/null)
_has_id=$(( $(grep -c '<serial>' "$_src" 2>/dev/null || true) + $(grep -c 'DeviceID' "$_src" 2>/dev/null || true) ))
if [ -z "$_has_ecdsa" ] && [ -z "$_has_rsa" ]; then
  die "keybox_import: no ECDSA/RSA attestation key in the file"
fi
[ "$_has_id" -eq 0 ] && die "keybox_import: no serial/DeviceID in the file"
[ -n "$_has_ecdsa" ] || log_w "KEYBOX" "Imported keybox has no ECDSA block"

# The certificate chain must still be valid.
_validity=$(keybox_cert_validity "$_src")
[ "$_validity" = "valid" ] || die "keybox_import: certificate is $_validity"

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

log_i "KEYBOX" "Keybox imported and installed (source ${2:-Imported})"
echo "ok"
