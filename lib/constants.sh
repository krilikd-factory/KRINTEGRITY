# shellcheck shell=ksh disable=SC2034

# -- URL definitions --
KEYBOX_URL="https://rawbin.dpejoh.com/key"
KEYBOX_URL_FALLBACK="https://rawbin.dpejoh.workers.dev/key"
ATTESTATION_URL="https://rawbin.dpejoh.com/clips/attestation"
CATALOG_URL="https://rawbin.dpejoh.com/catalog"
CATALOG_URL_FALLBACK="https://rawbin.dpejoh.workers.dev/catalog"
# TAKR — the original Tricky Addon Keybox Repository (KOWX712). Its per-keybox
# downloads are Cloudflare-Turnstile-gated, so the shell cannot fetch them; the
# WebUI loads this site in an iframe (the challenge is solved at its own origin,
# where the domain-locked site key is valid), receives a one-time download URL by
# postMessage, fetches the raw XML cross-origin (the service sends ACAO: *) and
# hands it to features/keybox_import.sh. dpejoh above stays the ungated mirror the
# shell auto path uses — it lags TAKR by days, so TAKR is the fresh source.
KEYBOX_REPO_URL="https://keybox.kowx712.cc"
GOOGLE_REVOCATION_URL="https://android.googleapis.com/attestation/status?encrypted=0"
FALLBACK_KEYBOXES="Yuri/8"

# -- Paths (defaults, overridable by env) --
: "${MODULES_BASE:=/data/adb/modules}"
: "${SPECTER_DIR:=/data/adb/krintegrity}"
: "${CONFIG_DIR:=$SPECTER_DIR/config}"
: "${TRICKY_DIR:=/data/adb/tricky_store}"
# PIF location id: Fork renamed from playintegrityfix to playintegrityfork.
# In the monolith KRINTEGRITY hosts the PIF zygisk lib itself and keeps only a
# config stash at modules/playintegrityfork WITHOUT a module.prop (so the
# manager never lists it) — so accept the stash marker / autopif tooling here,
# not just a real module.prop. Prefer the Fork id, then the legacy id.
pif_module_id() {
  for _pmi in playintegrityfork playintegrityfix; do
    for _pmd in "$MODULES_BASE/$_pmi" "${MODULES_BASE}_update/$_pmi"; do
      if [ -f "$_pmd/module.prop" ] || [ -f "$_pmd/.pif_stash" ] || [ -f "$_pmd/autopif4.sh" ]; then
        printf '%s\n' "$_pmi"; unset _pmi _pmd; return 0
      fi
    done
  done
  unset _pmi _pmd
  printf '%s\n' playintegrityfork
}
: "${PIF_DIR:=$MODULES_BASE/$(pif_module_id)}"
: "${ZYNEXT_DIR:=$MODULES_BASE/zygisksu}"
: "${TARGET_FILE:=$TRICKY_DIR/keybox.xml}"
: "${BACKUP_FILE:=$SPECTER_DIR/backup/keybox.xml.bak}"
: "${TARGET_TXT:=$TRICKY_DIR/target.txt}"
: "${TRICKY_CONFIG:=$TRICKY_DIR/config.ini}"
: "${SECURITY_PATCH_FILE:=$TRICKY_DIR/security_patch.txt}"
# KriKey generate-mode switch. teeBroken=true makes the engine GENERATE
# the attestation chain from the keybox instead of leaf-patching the real RKP/TEE
# chain — required on an unlocked bootloader (and on Android 13+ RKP devices the
# real path reports the true unlocked RootOfTrust, which only full generation
# replaces → MEETS_DEVICE / STRONG).
: "${TEE_STATUS_FILE:=$TRICKY_DIR/tee_status}"
: "${GMS_PROPS_FILE:=/data/system/gms_certified_props.json}"
: "${BACKUP_DIR:=$SPECTER_DIR/backup}"
# Stamped once the first-boot GMS data clear has run, so later fixes skip it.
: "${GMS_FIRSTCLEAR_MARKER:=$SPECTER_DIR/.gms_firstclear_done}"

pif_prop_for_module() {
  case "$1" in
    *Fork*) printf '%s\n' "${PIF_DIR:-$MODULES_BASE/$(pif_module_id)}/custom.pif.prop" ;;
    *) printf '%s\n' "/data/adb/pif.prop" ;;
  esac
}

pif_prop_candidates() {
  _ppc_own=""
  if [ -f "$PIF_DIR/module.prop" ]; then
    _ppc_name=$(grep '^name=' "$PIF_DIR/module.prop" 2>/dev/null | cut -d= -f2-)
    if [ -n "$_ppc_name" ]; then
      _ppc_own=$(pif_prop_for_module "$_ppc_name")
    fi
    unset _ppc_name
  fi
  if [ -n "$_ppc_own" ]; then
    printf '%s\n' "$_ppc_own"
  fi
  for _ppc_p in \
    "/data/adb/pif.prop" \
    "$PIF_DIR/custom.pif.prop" \
    "$PIF_DIR/pif.prop" \
    "/data/adb/pif.json" \
    "$PIF_DIR/pif.json" \
    "$PIF_DIR/autopif.json" \
    "$PIF_DIR/custom.pif.json"; do
    if [ "$_ppc_p" != "$_ppc_own" ]; then
      printf '%s\n' "$_ppc_p"
    fi
  done
  unset _ppc_own _ppc_p
}

# KRINTEGRITY owns keystore attestation through the active engine, so
# KriPIF must NOT install its own keystore provider: spoofProvider=1
# makes PIF serve AOSP/software attestation and overrides the engine's hardware
# (keybox-generated) chain → MEETS_DEVICE / STRONG fail. Force spoofProvider to
# the configured value (cfg pif_spoof_provider, default 0) in every *.prop PIF
# config. Idempotent; touches only .prop files (the Fork format we vendor), never
# invents a value for a JSON config we cannot parse here.
pif_enforce_provider() {
  _pep_val=$(cfg_get pif_spoof_provider 0 2>/dev/null) || _pep_val=0
  case "$_pep_val" in 0|1) ;; *) _pep_val=0 ;; esac
  pif_prop_candidates | while IFS= read -r _pep_f; do
    case "$_pep_f" in
      *.prop) ;;
      *) continue ;;
    esac
    [ -f "$_pep_f" ] || continue
    if grep -q '^spoofProvider=' "$_pep_f" 2>/dev/null; then
      _pep_cur=$(grep '^spoofProvider=' "$_pep_f" 2>/dev/null | head -1 | cut -d= -f2)
      [ "$_pep_cur" = "$_pep_val" ] && continue
      sed -i "s/^spoofProvider=.*/spoofProvider=$_pep_val/" "$_pep_f" 2>/dev/null || true
    else
      printf 'spoofProvider=%s\n' "$_pep_val" >> "$_pep_f" 2>/dev/null || true
    fi
  done
  unset _pep_val _pep_f _pep_cur
}

# Locate exactly the same keymint helper the daemon prefers. The current module
# payload wins over a legacy hot-update copy so upgrades cannot keep executing
# stale Rust code. No daemon is started just to service a management command.
omk_keymint_bin() {
  for _okb_candidate in \
    "$OMK_HOME/keymint" \
    "$OMK_HOME/libs/arm64-v8a/keymint" \
    "$OMK_HOME/libs/x86_64/keymint" \
    "$OMK_RESTART_DIR/keymint"; do
    if [ -f "$_okb_candidate" ] && [ -x "$_okb_candidate" ]; then
      printf '%s\n' "$_okb_candidate"
      unset _okb_candidate
      return 0
    fi
  done
  unset _okb_candidate
  return 1
}

# Import the active Fork .prop through OMK's own parser/persistence API. OMK
# requires MANUFACTURER and SECURITY_PATCH in addition to FINGERPRINT/MODEL;
# missing or unsupported values fail honestly and leave the previous profile
# untouched. The hash guard avoids reactivating GMS/Play Store on every boot.
omk_sync_pif_profile() {
  _osp_src="${1:-$PIF_DIR/custom.pif.prop}"
  [ -f "$_osp_src" ] || { unset _osp_src; return 1; }
  case "$_osp_src" in *.prop) ;; *) unset _osp_src; return 1 ;; esac

  for _osp_key in FINGERPRINT MODEL MANUFACTURER SECURITY_PATCH; do
    _osp_value=$(sed -n "s/^$_osp_key=//p" "$_osp_src" 2>/dev/null | head -1)
    if [ -z "$_osp_value" ]; then
      log_w "PIF" "OMK import skipped: $_osp_key missing in $_osp_src"
      unset _osp_src _osp_key _osp_value
      return 1
    fi
  done

  _osp_bin=$(omk_keymint_bin) || {
    log_w "PIF" "OMK import unavailable: keymint helper not found"
    unset _osp_src _osp_key _osp_value _osp_bin
    return 1
  }
  _osp_stamp="$SPECTER_DIR/omk_pif_import.sha256"
  _osp_hash=$(sha256sum "$_osp_src" 2>/dev/null | awk '{print $1}')
  if [ -n "$_osp_hash" ] && [ -f "$_osp_stamp" ] &&
     [ "$_osp_hash" = "$(cat "$_osp_stamp" 2>/dev/null)" ]; then
    _osp_state=$("$_osp_bin" --webui-get-pif-fingerprint-state 2>/dev/null) || _osp_state=""
    case "$_osp_state" in
      *'"enabled":true'*|*'"enabled": true'*)
        unset _osp_src _osp_key _osp_value _osp_bin _osp_stamp _osp_hash _osp_state
        return 0
        ;;
    esac
  fi

  # Translate only the legacy Fork switches into the unified OMK vocabulary.
  # The source file remains untouched; OMK receives a temporary .prop, still
  # parsed exclusively by its own importer (no handwritten JSON conversion).
  _osp_tmp="$SPECTER_DIR/tmp/omk_pif_import.$$.prop"
  mkdir -p "$SPECTER_DIR/tmp" 2>/dev/null || true
  awk '
    /^spoofVendingFinger[[:space:]]*=/ {
      legacy = $0; sub(/^[^=]*=/, "", legacy); gsub(/[[:space:]]/, "", legacy)
      next
    }
    /^spoofVendingBuild[[:space:]]*=/ { explicit = 1; print; next }
    /^spoofSignature[[:space:]]*=/ { print "spoofSignature=0"; next }
    /^spoofVendingSdk[[:space:]]*=/ { print "spoofVendingSdk=0"; next }
    /^spoofProvider[[:space:]]*=/ { print "spoofProvider=0"; next }
    { print }
    END {
      if (!explicit && legacy != "") print "spoofVendingBuild=" legacy
    }
  ' "$_osp_src" > "$_osp_tmp" 2>/dev/null || _osp_tmp=""
  if [ -z "$_osp_tmp" ] || [ ! -s "$_osp_tmp" ]; then
    [ -z "$_osp_tmp" ] || rm -f "$_osp_tmp"
    unset _osp_src _osp_key _osp_value _osp_bin _osp_stamp _osp_hash _osp_state _osp_payload _osp_tmp
    return 1
  fi
  _osp_payload=$(base64 < "$_osp_tmp" 2>/dev/null | tr -d '\r\n')
  rm -f "$_osp_tmp"
  if [ -z "$_osp_payload" ]; then
    unset _osp_src _osp_key _osp_value _osp_bin _osp_stamp _osp_hash _osp_state _osp_payload _osp_tmp
    return 1
  fi
  _osp_result=$("$_osp_bin" --webui-import-pif-fingerprint "$_osp_payload" 1 1 1 2>/dev/null) || _osp_result=""
  case "$_osp_result" in
    *'"enabled":true'*|*'"enabled": true'*) ;;
    *)
      log_w "PIF" "OMK rejected the active profile; previous OMK fingerprint retained"
      unset _osp_src _osp_key _osp_value _osp_bin _osp_stamp _osp_hash _osp_state _osp_payload _osp_result
      return 1
      ;;
  esac
  [ -z "$_osp_hash" ] || printf '%s' "$_osp_hash" > "$_osp_stamp" 2>/dev/null || true
  log_i "PIF" "Active fingerprint imported into the unified OMK payload"
  unset _osp_src _osp_key _osp_value _osp_bin _osp_stamp _osp_hash _osp_state _osp_payload _osp_result
  return 0
}

# -- KriKey (OMK) paths (defaults, overridable by env) --
# v3.0.0: OMK is the SINGLE keystore engine and is vendored INSIDE KRINTEGRITY
# (binaries under $OMK_HOME), not a separate oh_my_keymint module. OMK_MODULE is
# kept only so a legacy standalone install is still detected and disabled.
: "${OMK_MODULE:=$MODULES_BASE/oh_my_keymint}"
: "${OMK_DIR:=/data/misc/keystore/omk}"
: "${OMK_KEYBOX:=$OMK_DIR/keybox.xml}"
: "${OMK_INJECTOR:=$OMK_DIR/injector.toml}"
: "${OMK_CONFIG:=$OMK_DIR/config.toml}"
: "${OMK_RESTART_DIR:=/data/adb/omk}"
# KRINTEGRITY's OWN stamp that gates post-fs-data early patch replay (version=1
# marks "synced"). It MUST NOT be $OMK_DIR/data/security_patch_defaults.toml:
# that file is PRIVATE to the keymint engine, which records the original patch
# values there and reads them back to restore the props IN PLACE after each
# attestation. Our old code wrote a [trust]-schema file to that same path, so
# keymint hit a TOML parse error ("unknown field `trust`"), could not restore in
# place, and fell back to DELETING the two security-patch props -> two empty-leaf
# holes in system_prop (Duck "System Properties" / Honeypot prop_area_integrity).
# Keeping a separate stamp hands security_patch_defaults.toml back to keymint.
: "${OMK_PATCH_SNAPSHOT:=$OMK_DIR/data/krintegrity_patch_stamp.toml}"

# -- JingMatrix KriKey (id=teesim); RS still uses TRICKY_DIR --
: "${TEESIM_DIR:=/data/adb/teesim}"
: "${TEESIM_CONFIG:=$TEESIM_DIR/config.json}"
: "${TEESIM_KEYBOX:=$TEESIM_DIR/keybox.xml}"

# -- Vendored keystore engines (monolith: run from INSIDE KRINTEGRITY) --------
# teesim and trickystore are no longer separate modules; KRINTEGRITY ships them
# under its own tree and service.sh starts exactly one. Their DATA dirs stay as
# above ($TEESIM_DIR) and $TRICKY_DIR — independent of the module dir.
: "${KRINT_HOME:=$MODULES_BASE/krintegrity}"
: "${ENGINES_DIR:=$KRINT_HOME/krintegrity_backends}"
# v3.0.0: OMK is the only vendored engine. (TEESIM_HOME/TS_HOME kept for the
# install-time cleanup of any leftover older layout; the engines themselves are
# gone from the tree.)
: "${OMK_HOME:=$ENGINES_DIR/omk}"
: "${TEESIM_HOME:=$ENGINES_DIR/teesim}"
: "${TS_HOME:=$ENGINES_DIR/trickystore}"

# -- HMA-OSS (service data dir is /data/misc/hide_my_applist<random>) --
: "${HMAOSS_BASE:=/data/misc}"
: "${HMAOSS_UID:=1000}"

# -- Package lists --
GMS_APPS="com.android.vending com.google.android.gsf com.google.android.gms com.google.android.contactkeys com.google.android.ims com.google.android.safetycore com.google.android.apps.walletnfcrel com.google.android.apps.nbu.paisa.user"
FIXED_TARGETS="$GMS_APPS"
GMS_KILL_LIST="$GMS_APPS com.google.android.gms.persistent com.google.android.gms.unstable com.google.android.rkpdapp com.android.chrome com.google.android.googlequicksearchbox"
TOOL_APPS="bin.mt.plus bin.mt.plus.canary com.omarea.vtools moe.shizuku.privileged.api com.estrongs.android.pop com.coolapk.market com.sevtinge.hyperceiler com.coderstory.toolkit"

# -- Decode substitution --
STD_ALPHABET="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
SHUFFLED_ALPHABET="1dgWnocayqxU3r6vA5lCIPYfHmkV08b4tz+KMsp2NQ9LRXihODwSj7BEFJ/ZuGTe"

decode_substitution() {
  tr "$SHUFFLED_ALPHABET" "$STD_ALPHABET" < "$1" > "$2"
}

# -- Config env --
cfg_get() {
  _cg_key="$1" _cg_default="$2"
  _cg_val=""
  if [ -f "$CONFIG_DIR/val/$_cg_key.val" ]; then
    IFS= read -r _cg_val < "$CONFIG_DIR/val/$_cg_key.val" || true
  fi
  printf '%s' "${_cg_val:-$_cg_default}"
  unset _cg_key _cg_default _cg_val
}

cfg_set() {
  mkdir -p "$CONFIG_DIR/val" 2>/dev/null
  printf '%s' "$2" > "$CONFIG_DIR/val/$1.val"
}

# gms_clear_data:0 — per-fix pm clear of GMS data (off: keeps login/Wallet/watch).
# firstboot_gms_clear:1 — ONE pm clear of com.google.android.gms AFTER the first
#   install's pipeline, so Play/Wallet drop the stale "device not certified" verdict
#   and re-evaluate on the new attestation (shows "phone meets security standards").
#   It logs the accounts out once; cards + Bluetooth watch are re-added after. Runs
#   exactly once (guarded by $SPECTER_DIR/.gms_firstclear_done); later fixes never clear.
# patch_pin_mode: device (use the device's own build.prop patch) | fixed (use patch_pin_date).
SPECTER_TOGGLE_DEFAULTS="
toggle_prop_handler:1 toggle_boot_state_props:1 toggle_bootmode_spoof:1
toggle_boot_hash:1
toggle_adb_disabler:0
toggle_adb_disabler_dev_options:1 toggle_adb_disabler_usb_debug:1
toggle_adb_disabler_oem_unlock:1
toggle_rom_fingerprint:1 toggle_custom_rom_props:0 toggle_pif_props:1
rom_fingerprint_pif:1
toggle_rom_fingerprint_names:1 toggle_rom_fingerprint_prefix:1
toggle_rom_fingerprint_build_type:1
toggle_action_gms:1 toggle_action_target:1
toggle_action_security_patch:1 toggle_action_pif:1 toggle_action_keybox:1
toggle_action_hma:0
toggle_action_force_target:0
toggle_action_force_hma:0
toggle_action_force_keybox:0
toggle_action_security_patch_device:1 toggle_action_security_patch_bulletin:1
toggle_action_security_patch_synthetic:1
toggle_action_gms_force_stop:1 toggle_action_gms_clear_data:0
toggle_firstboot_gms_clear:1
patch_pin_mode:device patch_pin_date:
toggle_auto_hma:0
hma_scope_mode:detectors hma_prune_non_detectors:0
toggle_auto_target:1 toggle_keybox_info:1 toggle_keybox_auto_replace:1 toggle_autopif:0
toggle_keybox_pin:1
keystore_manager:auto
tee_broken:1
toggle_mask_strongbox:0
pif_spoof_provider:0
"

_apply_toggle_defaults() {
  _atd_force="${1:-}"
  for _tk_pair in $SPECTER_TOGGLE_DEFAULTS; do
    [ -n "$_tk_pair" ] || continue
    _key="${_tk_pair%%:*}"
    _def="${_tk_pair#*:}"
    if [ -n "$_atd_force" ] || [ ! -f "$CONFIG_DIR/val/$_key.val" ]; then
      cfg_set "$_key" "$_def"
    fi
  done
  unset _tk_pair _key _def _atd_force
}

# -- Utilities --
ensure_dir() { mkdir -p "$1" 2>/dev/null; }

_escape_json() {
  # mksh parameter expansion avoids one sed process per JSON field; on-device
  # process spawn is far more expensive than the substitution itself.
  _ej_val=$1
  _ej_val=${_ej_val//\\/\\\\}
  _ej_val=${_ej_val//\"/\\\"}
  printf '%s' "$_ej_val"
  unset _ej_val
}

version_ge() {
  _v_a="$1" _v_b="$2"
  _v_saved_ifs="$IFS"; IFS='.'; set -- $_v_a; _v_a1=${1:-0} _v_a2=${2:-0} _v_a3=${3:-0}
  set -- $_v_b; _v_b1=${1:-0} _v_b2=${2:-0} _v_b3=${3:-0}
  IFS="$_v_saved_ifs"
  [ "$_v_a1" -gt "$_v_b1" ] && unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3 && return 0
  [ "$_v_a1" -lt "$_v_b1" ] && unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3 && return 1
  [ "$_v_a2" -gt "$_v_b2" ] && unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3 && return 0
  [ "$_v_a2" -lt "$_v_b2" ] && unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3 && return 1
  [ "$_v_a3" -ge "$_v_b3" ] && unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3 && return 0
  unset _v_a _v_b _v_saved_ifs _v_a1 _v_a2 _v_a3 _v_b1 _v_b2 _v_b3
  return 1
}

run_device_info() {
  for _rdi_root in "$@"; do
    [ -n "$_rdi_root" ] || continue
    [ -f "$_rdi_root/webroot/common/device-info.sh" ] && sh "$_rdi_root/webroot/common/device-info.sh" && return 0
  done
  return 1
}
