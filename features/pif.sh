#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/pif_preferred.sh"

log_i "PIF" "Starting KriPIF fingerprint update"

: "${PIF_DIR:=$MODULES_BASE/$(pif_module_id)}"

# Monolith: PIF lives as a module.prop-less stash (so the manager never lists
# it) that still carries the autopif tooling. Gate on that tooling, and when no
# module.prop is present, assume the Fork variant we vendor.
if [ ! -d "$PIF_DIR" ] || { [ ! -f "$PIF_DIR/autopif4.sh" ] && [ ! -f "$PIF_DIR/autopif.sh" ]; }; then
  log_e "PIF" "KriPIF tooling not found at $PIF_DIR"
  exit 1
fi

_NAME=$(grep "^name=" "$PIF_DIR/module.prop" 2>/dev/null | cut -d= -f2-)
# The monolith stash carries NO module.prop (customize.sh strips it so the root
# manager never lists the stash as a module), so the name lookup above is empty.
# The case below, pif_apply_device and pif_prop_for_module all branch on the
# variant token (*Fork* / *INJECT*), so an empty or plain "KriPIF" name falls
# through to the "unknown module" branch and aborts the entire fingerprint step
# BEFORE any profile is written — the device profile never applies and only
# BASIC is ever reachable. Fall back to the variant implied by the tooling the
# gate above already confirmed: autopif4.sh is the Fork line we vendor (Play
# Integrity Fork); a bare autopif.sh is the INJECT line.
if [ -z "$_NAME" ] || [ "$_NAME" = "KriPIF" ]; then
  if [ -f "$PIF_DIR/autopif4.sh" ]; then _NAME="Play Integrity Fork"
  elif [ -f "$PIF_DIR/autopif.sh" ]; then _NAME="Play Integrity INJECT"
  else _NAME="KriPIF"
  fi
fi
log_i "PIF" "Detected: $_NAME"

# WebUI device picker: a pinned Pixel product id (set by pif_devices.sh).
_pinned=$(cfg_get pif_device '' 2>/dev/null)

_pif_apply_or_random() {
  # Pinned device: generate a valid Canary fingerprint for exactly that Pixel,
  # bypassing preferred/random selection. The INJECT path keeps its own flow.
  if [ -n "$_pinned" ] && [ "$1" != inject ]; then
    # autopif4 fills MODEL/DEVICE only in its random/-m branches, which it skips
    # when PRODUCT is pre-set — so passing PRODUCT alone yields a broken profile
    # (empty MODEL, empty DEVICE, malformed FINGERPRINT). Resolve the model from
    # the real harvested Pixel list and apply through pif_apply_device, the same
    # helper preferred/random use: it passes DEVICE+MODEL+PRODUCT to autopif4 and
    # keeps the GitHub device-prop fallback. check_network is handled inside it.
    _pin_model=$(cfg_get pif_device_model '' 2>/dev/null)
    if [ -z "$_pin_model" ]; then
      _pin_cache="$SPECTER_DIR/cache/pif_devices.list"
      [ -s "$_pin_cache" ] && _pin_model=$(awk -F'|' -v p="$_pinned" '$2==p{print $1; exit}' "$_pin_cache" 2>/dev/null)
      unset _pin_cache
    fi
    _pin_rc=0
    pif_apply_device "$_pin_model" "$_pinned" "$(pif_prop_dest "$_NAME")" "$_NAME" || _pin_rc=$?
    if [ "$_pin_rc" -eq 0 ]; then
      log_i "PIF" "Pinned device applied: ${_pin_model:-$_pinned}"
      rm -f "$SPECTER_DIR/.pif_pin_fallback" 2>/dev/null || true
    else
      # The pinned Pixel has no fetchable Canary build (a brand-new codename the
      # upstream catalog/device-prop repo does not carry yet) and the GitHub
      # fallback missed too. Aborting here used to write NOTHING: the profile
      # stayed empty, "Профиль устройства" read "нет" and EVERY Play Integrity
      # check went red — exactly the "fingerprint never applied" symptom. Degrade
      # to a known-good random Canary so a VALID fingerprint still lands (keeps
      # BASIC, and DEVICE where the keybox allows), and record which pin could not
      # be fetched so the WebUI can say so. Only a genuine network outage aborts.
      log_w "PIF" "Pinned device '$_pinned' unavailable (rc=$_pin_rc); falling back to a random Canary profile"
      if check_network; then
        _pif_out=$(sh "$PIF_DIR/autopif4.sh" -m 2>/dev/null) || log_w "PIF" "autopif4.sh random fallback failed"
        _pif_model=$(echo "$_pif_out" | grep '^MODEL=' | head -1 | sed 's/^MODEL=//')
        # Confirm the profile actually LANDED in the file KriPIF reads before
        # claiming success. autopif4 echoes MODEL= to stdout BEFORE it installs
        # custom.pif.prop up to the module root, so a MODEL in stdout alone does
        # not prove the read-file is valid. Validate the dest the same way
        # pif_apply_device does (non-empty FINGERPRINT AND MODEL), and only then
        # record the pin marker. Otherwise fail honestly — same as the no-network
        # branch below — so the one-time Play re-cert gate defers and no Google
        # account is signed out for an empty profile.
        _pif_dest=$(pif_prop_dest "$_NAME")
        if [ -n "$_pif_model" ] && pif_prop_valid "$_pif_dest"; then
          log_i "PIF" "Fallback device applied: $_pif_model"
          printf '%s\n' "$_pinned" > "$SPECTER_DIR/.pif_pin_fallback" 2>/dev/null || true
          unset _pif_out _pif_model _pif_dest
        else
          log_e "PIF" "Random fallback produced no valid profile at ${_pif_dest:-dest} - device fingerprint unchanged"
          unset _pif_out _pif_model _pif_dest _pin_model _pin_rc
          exit 1
        fi
      else
        log_e "PIF" "No internet connection for fallback profile"
        unset _pin_model _pin_rc
        exit 1
      fi
    fi
    unset _pin_model _pin_rc
    return 0
  fi
  _pap_rc=0
  pif_apply_preferred "$_NAME" || _pap_rc=$?
  if [ "$_pap_rc" -eq 2 ]; then
    unset _NAME _pap_rc
    exit 1
  fi
  if [ "$_pap_rc" -ne 0 ]; then
    check_network || { log_e "PIF" "No internet connection"; exit 1; }
    if [ "$1" = inject ]; then
      sh "$PIF_DIR/autopif_ota.sh" 2>/dev/null || true
      _pif_out=$(sh "$PIF_DIR/autopif.sh" 2>/dev/null) || log_w "PIF" "autopif.sh failed"
    else
      _pif_out=$(sh "$PIF_DIR/autopif4.sh" -m 2>/dev/null) || log_w "PIF" "autopif4.sh failed"
    fi
    _pif_model=$(echo "$_pif_out" | grep '^MODEL=' | head -1 | sed 's/^MODEL=//')
    [ -n "$_pif_model" ] && log_i "PIF" "Selected Device: $_pif_model"
    unset _pif_out _pif_model
  fi
  unset _pap_rc
}

case "$_NAME" in
  *INJECT*) _pif_apply_or_random inject ;;
  *Fork*)   _pif_apply_or_random fork ;;
  *Hybrid*)
    log_i "PIF" "Hybrid manages fingerprints itself, skipping"
    ;;
  *)
    log_e "PIF" "Unknown module '$_NAME', can't update"
    log_w "PIF" "Unsupported fingerprint module"
    exit 1
    ;;
esac

unset _NAME

# The active keystore engine owns attestation — keep PIF out of the keystore
# provider path so a re-applied fingerprint never reintroduces spoofProvider=1.
pif_enforce_provider || true

# The root Zygisk slot is now OMK's unified PIF/Soter/Engineer/StrongBox
# payload. Import through its validated API rather than leaving the fingerprint
# only in the legacy KriPIF stash, which that payload deliberately does not read.
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" || {
  log_e "PIF" "Fingerprint was not activated in OMK"
  exit 1
}

log_i "PIF" "KriPIF fingerprint updating complete"
exit 0
