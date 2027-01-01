# shellcheck shell=sh
# KRINTEGRITY carries two KeyMint engines, but exactly one is active:
#   omk         KriKey/CMK (default; TOML contract)
#   trickystore TEESimulator-RS (user-facing id "tee"; txt contract)
#
# Keystore manager contract (set by detect_keystore_manager):
#   KSM              active backend id: trickystore | omk | none
#   KSM_NAME         display name
#   KSM_DIR          the backend's data directory
#   KSM_KEYBOX       keybox file
#   KSM_TARGETS      target/app list file
#   KSM_CONFIG       security-patch/main configuration
#   KSM_FORMAT       file format: txt | ini | json | toml
#   KSM_PER_APP_MODES  1 when per-app !/? suffixes are meaningful
#   KSM_REQUESTED    backend requested in config, before the next reboot
#   KSM_PENDING      1 when the requested backend differs from the active one
#
# Feature scripts and the WebUI consume only this contract; backend-specific
# lifecycle code is limited to engine_start.sh and integrity.sh.

_ksm_auto_pick() {
  # CMK remains the safe default. TEESimulator-RS is always an explicit choice.
  printf '%s\n' omk
}

_ksm_requested_id() {
  _kri_override=$(cfg_get keystore_manager auto 2>/dev/null) || _kri_override=auto
  case "$_kri_override" in
    tee|trickystore) _kri_id=trickystore ;;
    omk) _kri_id=omk ;;
    *) _kri_id=$(_ksm_auto_pick) ;;
  esac
  printf '%s\n' "$_kri_id"
  unset _kri_override _kri_id
}

# Legacy helper retained for old standalone TrickyStore data. TEESimulator-RS
# uses its own AUTO/PATCH/GENERATE target modes and does not need this file.
ksm_write_tee_status() {
  [ -d "$TRICKY_DIR" ] || mkdir -p "$TRICKY_DIR" 2>/dev/null || return 0
  _kwts_on=$(cfg_get tee_broken 1 2>/dev/null) || _kwts_on=1
  if [ "$_kwts_on" = "0" ]; then
    rm -f "$TEE_STATUS_FILE" 2>/dev/null
    unset _kwts_on
    return 0
  fi
  if [ "$(cat "$TEE_STATUS_FILE" 2>/dev/null)" != "teeBroken=true" ]; then
    printf 'teeBroken=true' > "$TEE_STATUS_FILE" 2>/dev/null || true
    chmod 0644 "$TEE_STATUS_FILE" 2>/dev/null || true
  fi
  unset _kwts_on
}

ksm_enforce_singleton() {
  # Both engines are data files inside this module. Only engine_start.sh starts
  # the active contract; the active id changes solely in ksm_boot_select().
  return 0
}

detect_keystore_manager() {
  # NB: keep command-substitution assignments guarded for callers using set -e.
  _dkm_requested=$(_ksm_requested_id) || _dkm_requested=omk
  _dkm_active=""
  if [ "${KSM_BOOT_SELECT:-0}" != 1 ] && [ -f "$KSM_ACTIVE_FILE" ]; then
    IFS= read -r _dkm_active < "$KSM_ACTIVE_FILE" || _dkm_active=""
  fi
  case "$_dkm_active" in omk|trickystore) ;; *) _dkm_active=$_dkm_requested ;; esac
  KSM=$_dkm_active
  KSM_REQUESTED=$_dkm_requested
  [ "$KSM" = "$KSM_REQUESTED" ] && KSM_PENDING=0 || KSM_PENDING=1

  case "$KSM" in
    trickystore)
      KSM_NAME="TEESimulator-RS"
      KSM_DIR="$TRICKY_DIR"
      KSM_KEYBOX="$TARGET_FILE"
      KSM_TARGETS="$TARGET_TXT"
      KSM_CONFIG="$SECURITY_PATCH_FILE"
      # TEESimulator-RS reads this txt contract itself. Do not select the legacy
      # standalone TrickyStore config.ini here: the engine would keep watching
      # target.txt/security_patch.txt while KRINTEGRITY edited a different file.
      KSM_FORMAT="txt"
      KSM_PER_APP_MODES=1
      ;;
    omk)
      KSM_NAME="KriKey/CMK"
      KSM_DIR="$OMK_DIR"
      KSM_KEYBOX="$OMK_KEYBOX"
      KSM_TARGETS="$OMK_INJECTOR"
      KSM_CONFIG="$OMK_CONFIG"
      KSM_FORMAT="toml"
      KSM_PER_APP_MODES=0
      ;;
    *)
      KSM=none
      KSM_NAME=""
      KSM_DIR=""
      KSM_KEYBOX=""
      KSM_TARGETS=""
      KSM_CONFIG=""
      KSM_FORMAT=""
      KSM_PER_APP_MODES=0
      ;;
  esac

  export KSM KSM_NAME KSM_DIR KSM_KEYBOX KSM_TARGETS KSM_CONFIG KSM_FORMAT \
    KSM_PER_APP_MODES KSM_REQUESTED KSM_PENDING
  unset _dkm_requested _dkm_active
}

# Process-level guard used only to prevent a soft reboot from exchanging one
# live engine for another. It never kills a process: a full reboot is required
# while the previous backend still owns KeyMint.
ksm_backend_alive() {
  case "$1" in
    omk)
      for _kba_f in keymint-daemon.pid injector-daemon.pid; do
        _kba_p=$(cat "$OMK_RESTART_DIR/$_kba_f" 2>/dev/null) || _kba_p=""
        case "$_kba_p" in ''|*[!0-9]*) continue ;; esac
        if kill -0 "$_kba_p" 2>/dev/null &&
           tr '\0' ' ' < "/proc/$_kba_p/cmdline" 2>/dev/null | grep -qF '/daemon'; then
          unset _kba_f _kba_p
          return 0
        fi
      done
      ;;
    trickystore)
      if pidof TEESimulator >/dev/null 2>&1 || pgrep -f 'org.matrix.TEESimulator.App' >/dev/null 2>&1; then
        return 0
      fi
      _kba_p=$(cat "$SPECTER_DIR/tee-launch.pid" 2>/dev/null) || _kba_p=""
      case "$_kba_p" in ''|*[!0-9]*) ;; *)
        if kill -0 "$_kba_p" 2>/dev/null; then
          unset _kba_p
          return 0
        fi
        ;;
      esac
      ;;
  esac
  unset _kba_f _kba_p
  return 1
}

# Select a new backend only during the boot path. Existing per-backend files
# win: a switch never silently replaces an older import, a pin or a hand-edited
# target list. Only a missing destination receives the previous backend's data.
ksm_boot_select() {
  KSM_BOOT_SELECT=1
  detect_keystore_manager
  unset KSM_BOOT_SELECT
  _kbs_new=$KSM
  _kbs_old=""
  [ -f "$KSM_ACTIVE_FILE" ] && IFS= read -r _kbs_old < "$KSM_ACTIVE_FILE" || _kbs_old=""
  case "$_kbs_old" in omk|trickystore) ;; *) _kbs_old="" ;; esac
  mkdir -p "$SPECTER_DIR" 2>/dev/null || true

  if [ -n "$_kbs_old" ] && [ "$_kbs_old" != "$_kbs_new" ] && ksm_backend_alive "$_kbs_old"; then
    log_w "KSM" "Previous KeyMint engine is still alive; keeping it until a full reboot"
    _kbs_new=$_kbs_old
    printf '%s\n' "$_kbs_old" > "$KSM_ACTIVE_FILE.soft.$$" 2>/dev/null || true
    mv -f "$KSM_ACTIVE_FILE.soft.$$" "$KSM_ACTIVE_FILE" 2>/dev/null || rm -f "$KSM_ACTIVE_FILE.soft.$$"
    detect_keystore_manager
  fi

  if [ -n "$_kbs_old" ] && [ "$_kbs_old" != "$_kbs_new" ]; then
    case "$_kbs_old:$_kbs_new" in
      omk:trickystore)
        if [ ! -f "$TARGET_FILE" ] && [ -f "$OMK_KEYBOX" ]; then
          mkdir -p "$TRICKY_DIR" 2>/dev/null || true
          if cp "$OMK_KEYBOX" "$TARGET_FILE.migrate.$$" 2>/dev/null; then
            mv -f "$TARGET_FILE.migrate.$$" "$TARGET_FILE" 2>/dev/null || rm -f "$TARGET_FILE.migrate.$$"
          fi
        fi
        if [ ! -f "$TARGET_TXT" ] && [ -f "$OMK_INJECTOR" ]; then
          mkdir -p "$TRICKY_DIR" 2>/dev/null || true
          _toml_read_scoop "$OMK_INJECTOR" | _ksm_filter_pkgs > "$TARGET_TXT.migrate.$$"
          mv -f "$TARGET_TXT.migrate.$$" "$TARGET_TXT" 2>/dev/null || rm -f "$TARGET_TXT.migrate.$$"
        fi
        ;;
      trickystore:omk)
        if [ ! -f "$OMK_KEYBOX" ] && [ -f "$TARGET_FILE" ]; then
          mkdir -p "$OMK_DIR" 2>/dev/null || true
          if cp "$TARGET_FILE" "$OMK_KEYBOX.migrate.$$" 2>/dev/null; then
            mv -f "$OMK_KEYBOX.migrate.$$" "$OMK_KEYBOX" 2>/dev/null || rm -f "$OMK_KEYBOX.migrate.$$"
          fi
        fi
        _kbs_seed_omk=0
        if [ ! -f "$OMK_INJECTOR" ] && [ -f "$OMK_HOME/injector.toml" ]; then
          mkdir -p "$OMK_DIR" 2>/dev/null || true
          cp "$OMK_HOME/injector.toml" "$OMK_INJECTOR" 2>/dev/null && _kbs_seed_omk=1 || true
        fi
        if [ -f "$OMK_INJECTOR" ] && [ -f "$TARGET_TXT" ] &&
           { [ "$_kbs_seed_omk" = 1 ] ||
             ! grep -Eq '^[[:space:]]*scoop[[:space:]]*=' "$OMK_INJECTOR" 2>/dev/null; }; then
          awk '
            { sub(/\r$/, ""); if ($0 == "" || $0 ~ /^\[/) next
              sub(/[!?]$/, ""); if ($0 ~ /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)*$/) print }
          ' "$TARGET_TXT" | _toml_write_scoop "$OMK_INJECTOR" ||
            log_w "KSM" "Could not carry the TEESimulator target list into CMK"
        fi
        unset _kbs_seed_omk
        ;;
    esac
  fi

  _kbs_tmp="$KSM_ACTIVE_FILE.new.$$"
  if printf '%s\n' "$_kbs_new" > "$_kbs_tmp" 2>/dev/null; then
    mv -f "$_kbs_tmp" "$KSM_ACTIVE_FILE" 2>/dev/null || rm -f "$_kbs_tmp"
  else
    rm -f "$_kbs_tmp"
  fi
  [ "$KSM" = "$KSM_REQUESTED" ] && KSM_PENDING=0 || KSM_PENDING=1
  export KSM_PENDING
  log_i "KSM" "Boot engine: $KSM_NAME ($_kbs_new)"
  unset _kbs_new _kbs_old _kbs_tmp
}

ksm_available() {
  [ "$KSM" != "none" ] && [ -n "$KSM_DIR" ] && [ -d "$KSM_DIR" ] || return 1
  [ "$KSM_FORMAT" != "ini" ] || [ -f "$KSM_CONFIG" ]
}

# Explicit Tools for injector; keymint also auto-touches on trust field saves.
ksm_reload() {
  [ "$KSM" = "omk" ] || return 0
  mkdir -p "$OMK_RESTART_DIR" 2>/dev/null || true
  touch "$OMK_RESTART_DIR/restart.keymint" 2>/dev/null
}

ksm_reload_injector() {
  [ "$KSM" = "omk" ] || return 0
  mkdir -p "$OMK_RESTART_DIR" 2>/dev/null || true
  touch "$OMK_RESTART_DIR/restart.injector" 2>/dev/null
}

_ksm_inplace_from() {
  _kif_src="$1" _kif_dst="$2"
  [ -f "$_kif_dst" ] || { unset _kif_src _kif_dst; return 1; }
  cat "$_kif_src" > "$_kif_dst" || { unset _kif_src _kif_dst; return 1; }
  unset _kif_src _kif_dst
}

_ksm_filter_pkgs() {
  awk '
    {
      sub(/\r$/, "", $0)
      if ($0 == "") next
      base = $0
      sub(/[!?]$/, "", base)
      if (base !~ /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)*$/) next
      print
    }
  '
}

# One awk pass per file: parsing the target list line-by-line in shell spawns
# a subshell + grep per entry, which costs tens of seconds on Android.
ksm_read_targets() {
  case "$KSM_FORMAT" in
    ini)
      # _ini_read_targets already emits validated [target] entries.
      _ini_read_targets "$KSM_TARGETS" | awk '{ sub(/[!?]$/, ""); if ($0 != "") print }'
      ;;
    json)
      _teesim_read_apps "$KSM_TARGETS" | _ksm_filter_pkgs
      ;;
    toml)
      [ -f "$KSM_TARGETS" ] || return 0
      _toml_read_scoop "$KSM_TARGETS" | _ksm_filter_pkgs
      ;;
    *)
      [ -f "$KSM_TARGETS" ] || return 0
      awk '
        {
          sub(/\r$/, "", $0)
          if ($0 == "" || $0 ~ /^\[/) next
          base = $0
          sub(/[!?]$/, "", base)
          if (base !~ /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)*$/) next
          print base
        }
      ' "$KSM_TARGETS"
      ;;
  esac
}

ksm_read_targets_raw() {
  case "$KSM_FORMAT" in
    ini) _ini_read_targets "$KSM_TARGETS" ;;
    # UI-facing list: package names only — uid:/pkg@user tokens are the
    # KriKey WebUI's concern and are preserved on commit regardless.
    json) _teesim_read_apps "$KSM_TARGETS" default | _ksm_filter_pkgs ;;
    toml) ksm_read_targets ;;
    *)
      [ -f "$KSM_TARGETS" ] || return 0
      awk '
        {
          sub(/\r$/, "", $0)
          if ($0 == "") next
          if ($0 ~ /^\[/) { print; next }
          base = $0
          sub(/[!?]$/, "", base)
          if (base !~ /^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)*$/) next
          print
        }
      ' "$KSM_TARGETS"
      ;;
  esac
}

ksm_lock_targets() {
  mkdir -p "$SPECTER_DIR/.lock" || return 1
  _klt="$SPECTER_DIR/.lock/targets"
  _klt_n=0
  while ! ln -s "$$" "$_klt" 2>/dev/null; do
    _klt_pid=$(readlink "$_klt" 2>/dev/null || true)
    if [ -n "$_klt_pid" ] && [ -d "/proc/$_klt_pid" ]; then
      _klt_cmd=""
      # shellcheck disable=SC2002
      [ -f "/proc/$_klt_pid/cmdline" ] &&
        _klt_cmd=$(cat "/proc/$_klt_pid/cmdline" 2>/dev/null | tr '\0' ' ' || echo "")
      case "$_klt_cmd" in
        *target.sh*) ;;
        *)
          rm -rf "$_klt"
          continue
          ;;
      esac
      _klt_n=$((_klt_n + 1))
      [ "$_klt_n" -ge 15 ] && {
        log_w "KSM" "timed out waiting for target lock (pid $_klt_pid)"
        unset _klt _klt_n _klt_pid _klt_cmd
        return 1
      }
      sleep 1
      continue
    fi
    rm -rf "$_klt"
  done
  unset _klt _klt_n _klt_pid _klt_cmd
}

ksm_commit_targets() {
  _kct_src="$1"
  case "$KSM_FORMAT" in
    ini)
      _ini_write_targets "$KSM_TARGETS" "$_kct_src" || {
        unset _kct_src
        return 1
      }
      ;;
    json)
      _teesim_commit_apps "$KSM_TARGETS" "$_kct_src" || {
        unset _kct_src
        return 1
      }
      ;;
    toml)
      _kct_tmp="${KSM_TARGETS}.pkgs.$$"
      awk '
        {
          sub(/\r$/, "", $0)
          if ($0 == "" || $0 ~ /^\[/) next
          sub(/[!?]$/, "", $0)
          if ($0 != "") print
        }
      ' "$_kct_src" > "$_kct_tmp"
      _toml_write_scoop "$KSM_TARGETS" < "$_kct_tmp" || {
        rm -f "$_kct_tmp"
        unset _kct_tmp _kct_src
        return 1
      }
      rm -f "$_kct_tmp"
      unset _kct_tmp
      ;;
    *)
      rm -f "${KSM_TARGETS}.bak"
      [ -f "$KSM_TARGETS" ] && cp "$KSM_TARGETS" "${KSM_TARGETS}.bak"
      mv -f "$_kct_src" "$KSM_TARGETS"
      ;;
  esac
  unset _kct_src
}

# Commit a desired flat package list (one per line, optional !/? suffix) while
# preserving configuration the flat list cannot express:
#  - txt: [name.xml] keybox scoping sections and their member packages
#  - json: non-default KriKey profiles (only the default profile's apps
#    are managed; ksm_read_targets_raw already returns default-only)
#  - toml: no sections, same as ksm_commit_targets
ksm_commit_targets_merge() {
  _kcm_src="$1"
  case "$KSM_FORMAT" in
    ini) _ini_write_targets "$KSM_TARGETS" "$_kcm_src" || { unset _kcm_src; return 1; } ;;
    txt)
      if [ -f "$KSM_TARGETS" ]; then
        _ksm_txt_merge "$_kcm_src" || { unset _kcm_src; return 1; }
      else
        ksm_commit_targets "$_kcm_src" || { unset _kcm_src; return 1; }
      fi
      ;;
    json) _teesim_commit_apps "$KSM_TARGETS" "$_kcm_src" || { unset _kcm_src; return 1; } ;;
    toml) ksm_commit_targets "$_kcm_src" || { unset _kcm_src; return 1; } ;;
  esac
  unset _kcm_src
}

ksm_get_security_patch() {
  case "$KSM_FORMAT" in
    ini) _ini_get_boot_patch "$KSM_CONFIG" ;;
    json)
      _teesim_get_boot_patch "$KSM_CONFIG"
      ;;
    toml)
      [ -f "$KSM_CONFIG" ] || return 1
      grep -E '^[ ]*security_patch[ ]*=' "$KSM_CONFIG" 2>/dev/null | head -1 |
        sed 's/.*=[ ]*"\([^"]*\)".*/\1/'
      ;;
    *)
      [ -f "$KSM_CONFIG" ] || return 1
      _kgsp=$(awk '
        /^[[:space:]]*\[/ { exit }
        /^[[:space:]]*boot=/ { sub(/^[[:space:]]*boot=/,""); sub(/[[:space:]]*$/,""); if ($0 != "") { print; exit } }
      ' "$KSM_CONFIG") || _kgsp=""
      if [ -z "$_kgsp" ]; then
        _kgsp=$(awk '
          /^[[:space:]]*\[/ { exit }
          /^[[:space:]]*all=/ { sub(/^[[:space:]]*all=/,""); sub(/[[:space:]]*$/,""); if ($0 != "") { print; exit } }
        ' "$KSM_CONFIG") || _kgsp=""
      fi
      [ -n "$_kgsp" ] || { unset _kgsp; return 1; }
      printf '%s\n' "$_kgsp"
      unset _kgsp
      ;;
  esac
}

# Stamp KRINTEGRITY's OWN snapshot that gates omk_early.sh's pre-framework patch
# replay. Only its presence + `version = 1` matter to the early stage (it re-reads
# the live values from config.toml); the [trust] block is written for readability.
# OMK_PATCH_SNAPSHOT is krintegrity_patch_stamp.toml, NOT keymint's private
# security_patch_defaults.toml — see lib/constants.sh: keymint owns that file (its
# in-place restore snapshot), and sharing the path made it delete the patch props.
_ksm_write_patch_snapshot() {
  [ "$KSM" = "omk" ] || return 0
  _wps_date="$1"
  _wps_dir=$(dirname "$OMK_PATCH_SNAPSHOT")
  mkdir -p "$_wps_dir" 2>/dev/null || true
  {
    printf 'version = 1\n\n[trust]\n'
    printf 'security_patch = "%s"\n' "$_wps_date"
    printf 'os_patchlevel = "%s"\n' "$_wps_date"
    printf 'vendor_patchlevel = "%s"\n' "$_wps_date"
    printf 'boot_patchlevel = "%s"\n' "$_wps_date"
  } > "$OMK_PATCH_SNAPSHOT" 2>/dev/null || true
  chmod 0660 "$OMK_PATCH_SNAPSHOT" 2>/dev/null || true
  chown 1017:1017 "$OMK_PATCH_SNAPSHOT" 2>/dev/null || true
  chown 1017:1017 "$_wps_dir" 2>/dev/null || true
  unset _wps_date _wps_dir
}

ksm_set_security_patch() {
  _ksp_date="$1"
  case "$KSM_FORMAT" in
    ini)
      _ini_set_patch "$KSM_CONFIG" "$_ksp_date" || {
        unset _ksp_date
        return 1
      }
      ;;
    json)
      _teesim_set_patch "$KSM_CONFIG" "$_ksp_date" || {
        unset _ksp_date
        return 1
      }
      ;;
    toml)
      _ksm_wait_file "$KSM_CONFIG" 10 || {
        log_w "KSM" "KriKey config not available yet, skip security patch"
        unset _ksp_date
        return 1
      }
      # Write ALL FOUR [trust] patch fields to the SAME date. The keymint engine
      # derives the attestation os/vendor/boot patchLevel from these, and
      # omk_early.sh replays the same value into the system props before the
      # framework caches them — so attestation == props (no layer drift that a
      # detector would flag). Four-equal is also the condition omk_early requires
      # before it fires the early replay.
      for _ksp_k in security_patch os_patchlevel vendor_patchlevel boot_patchlevel; do
        _toml_set_trust_key "$KSM_CONFIG" "$_ksp_k" "\"$_ksp_date\"" || {
          unset _ksp_date _ksp_k
          return 1
        }
      done
      unset _ksp_k
      _ksm_write_patch_snapshot "$_ksp_date"
      ksm_reload
      ;;
    *)
      _ksp_vendor=$(getprop ro.vendor.build.security_patch 2>/dev/null || echo "")
      if [ -z "$_ksp_vendor" ] && [ -f /vendor/build.prop ]; then
        _ksp_vendor=$(grep '^ro.vendor.build.security_patch=' /vendor/build.prop 2>/dev/null |
          head -1 | cut -d= -f2 | tr -d '[:space:]') || _ksp_vendor=""
      fi
      [ -n "$_ksp_vendor" ] || _ksp_vendor="$_ksp_date"
      _ksp_yyyymm=$(printf '%s' "$_ksp_date" | cut -d'-' -f1-2 | tr -d '-')
      _ksp_tmp="${KSM_CONFIG}.new.$$"
      {
        printf 'system=%s\nboot=%s\nvendor=%s\n' "$_ksp_yyyymm" "$_ksp_date" "$_ksp_vendor"
        if [ -f "$KSM_CONFIG" ]; then
          # Keep per-package [pkg] sections and their contents untouched.
          awk '/^[[:space:]]*\[/ { emit = 1 } emit { print }' "$KSM_CONFIG"
        fi
      } > "$_ksp_tmp"
      if [ -f "$KSM_CONFIG" ]; then
        _ksm_inplace_from "$_ksp_tmp" "$KSM_CONFIG" || {
          rm -f "$_ksp_tmp"
          unset _ksp_date _ksp_vendor _ksp_yyyymm _ksp_tmp
          return 1
        }
        rm -f "$_ksp_tmp"
      else
        mv -f "$_ksp_tmp" "$KSM_CONFIG" || {
          rm -f "$_ksp_tmp"
          unset _ksp_date _ksp_vendor _ksp_yyyymm _ksp_tmp
          return 1
        }
      fi
      unset _ksp_vendor _ksp_yyyymm _ksp_tmp
      ;;
  esac
  unset _ksp_date
}

ksm_get_mode() {
  case "$KSM_FORMAT" in
    json) _teesim_get_mode "$KSM_TARGETS" ;;
    *) printf '' ;;
  esac
}

ksm_set_mode() {
  case "$KSM_FORMAT" in
    json) _teesim_set_mode "$KSM_TARGETS" "$1" ;;
    *) return 1 ;;
  esac
}

ksm_get_trust_field() {
  _kgt_key="$1"
  case "$KSM_FORMAT" in
    toml) _toml_get_trust_key "$KSM_CONFIG" "$_kgt_key" ;;
    *) printf '' ;;
  esac
  unset _kgt_key
}

ksm_set_main_field() {
  _ksmf_key="$1" _ksmf_val="$2"
  [ "$KSM_FORMAT" = "toml" ] || { unset _ksmf_key _ksmf_val; return 1; }
  _ksm_wait_file "$KSM_CONFIG" 10 || {
    log_w "KSM" "KriKey config not available yet, skip main field"
    unset _ksmf_key _ksmf_val
    return 1
  }
  case "$_ksmf_key" in
    mask_strongbox_feature|force_skip_system_biometric_hat_verification)
      case "$_ksmf_val" in true) _ksmf_val=true ;; *) _ksmf_val=false ;; esac
      ;;
    ta_operation_delay_ms|ta_generation_delay_ms|ta_control_delay_ms)
      [ "$_ksmf_val" = "[0, 0]" ] || { unset _ksmf_key _ksmf_val; return 1; }
      ;;
    *)
      unset _ksmf_key _ksmf_val
      return 1
      ;;
  esac
  _toml_set_main_key "$KSM_CONFIG" "$_ksmf_key" "$_ksmf_val" || {
    unset _ksmf_key _ksmf_val
    return 1
  }
  _ksmf_actual=$(_toml_get_main_key "$KSM_CONFIG" "$_ksmf_key") || _ksmf_actual=""
  if [ "$_ksmf_actual" != "$_ksmf_val" ]; then
    log_e "KSM" "Read-back mismatch for main.$_ksmf_key"
    unset _ksmf_key _ksmf_val _ksmf_actual
    return 1
  fi
  unset _ksmf_key _ksmf_val _ksmf_actual
  ksm_reload
}

# Migrate fields whose owner is [main], not [trust]. The old KRINTEGRITY writer
# put StrongBox and biometric switches into [trust], which current OMK rejects.
# Existing TA delay ranges are explicitly retired: their timing is visible to
# callers and is not needed for Keystore2/AOSP compatibility. Writes go through
# the existing inode, preserving uid/gid and leaving [crypto] byte-for-byte intact.
ksm_migrate_omk_config() {
  [ "$KSM" = "omk" ] && [ "$KSM_FORMAT" = "toml" ] || return 0
  [ -f "$KSM_CONFIG" ] || return 0
  _kmoc_failed=0

  # V3/V3.1 could leave orphan numeric lines after converting a multiline delay
  # array to [0, 0]. Repair that narrow, known corruption before parsing fields.
  _toml_repair_delay_array_tails "$KSM_CONFIG" || _kmoc_failed=1

  for _kmoc_key in mask_strongbox_feature force_skip_system_biometric_hat_verification; do
    _kmoc_legacy=$(_toml_get_trust_key "$KSM_CONFIG" "$_kmoc_key") || _kmoc_legacy=""
    if [ -n "$_kmoc_legacy" ]; then
      _kmoc_current=$(_toml_get_main_key "$KSM_CONFIG" "$_kmoc_key") || _kmoc_current=""
      if [ "$_kmoc_current" != "$_kmoc_legacy" ]; then
        case "$_kmoc_legacy" in
          true|false)
            # Keep the legacy value until its replacement is fully verified.
            # Otherwise a failed write would remove the owner's only saved setting.
            ksm_set_main_field "$_kmoc_key" "$_kmoc_legacy" || {
              _kmoc_failed=1
              continue
            }
            ;;
          *)
            # Never destroy an unrecognized value that cannot be migrated safely.
            _kmoc_failed=1
            continue
            ;;
        esac
      fi
      _toml_remove_table_key "$KSM_CONFIG" trust "$_kmoc_key" || _kmoc_failed=1
    fi
  done

  for _kmoc_key in ta_operation_delay_ms ta_generation_delay_ms ta_control_delay_ms; do
    _kmoc_current=$(_toml_get_main_key "$KSM_CONFIG" "$_kmoc_key") || _kmoc_current=""
    if [ "$_kmoc_current" != "[0, 0]" ]; then
      ksm_set_main_field "$_kmoc_key" "[0, 0]" || _kmoc_failed=1
    fi
  done

  unset _kmoc_key _kmoc_legacy _kmoc_current
  [ "$_kmoc_failed" = "0" ] || { unset _kmoc_failed; return 1; }
  unset _kmoc_failed
  return 0
}

# PackageManager half of the StrongBox mask (V3). Since V3 the bundled Zygisk payload
# no longer acts on [main].mask_strongbox_feature in system_server: its in-memory
# DEX helper called SystemConfig.getInstance() at specialization, ahead of the
# framework, and on ColorOS/OxygenOS that changed the screen's colour rendering.
# Instead the module ships Android's own <unavailable-feature> entry, which
# SystemConfig applies after reading every permissions XML, at its normal time
# (frameworks/base SystemConfig.java: mUnavailableFeatures -> removeFeature).
# The file lives in the module's system/ tree, so the root manager mounts it at
# boot; post-fs-data runs before that mount on KernelSU/APatch/Magisk. With the mask
# off the whole system/ tree is removed, so nothing is mounted at all.
SBMASK_XML_REL="system/etc/permissions/krintegrity-strongbox-mask.xml"
sbmask_overlay_sync() {
  _sos_root="${KRINT_HOME:-$MODULES_BASE/krintegrity}"
  [ -d "$_sos_root" ] || { unset _sos_root; return 1; }
  _sos_xml="$_sos_root/$SBMASK_XML_REL"
  if [ "$1" = "1" ]; then
    _sos_body='<?xml version="1.0" encoding="utf-8"?>
<permissions>
    <unavailable-feature name="android.hardware.strongbox_keystore" />
</permissions>'
    if [ "$(cat "$_sos_xml" 2>/dev/null)" != "$_sos_body" ]; then
      mkdir -p "${_sos_xml%/*}" &&
        printf '%s\n' "$_sos_body" > "$_sos_xml.tmp" &&
        mv -f "$_sos_xml.tmp" "$_sos_xml" || { rm -f "$_sos_xml.tmp"; unset _sos_root _sos_xml _sos_body; return 1; }
    fi
    chmod 0755 "$_sos_root/system" "$_sos_root/system/etc" "${_sos_xml%/*}" 2>/dev/null
    chmod 0644 "$_sos_xml" 2>/dev/null
    chcon -R u:object_r:system_file:s0 "$_sos_root/system" 2>/dev/null
    unset _sos_body
  else
    rm -rf "$_sos_root/system" 2>/dev/null
  fi
  unset _sos_root _sos_xml
  return 0
}

ksm_set_trust_field() {
  _kst_key="$1" _kst_val="$2"
  case "$KSM_FORMAT" in
    toml)
      _ksm_wait_file "$KSM_CONFIG" 10 || {
        log_w "KSM" "KriKey config not available yet, skip trust field"
        unset _kst_key _kst_val
        return 1
      }
      case "$_kst_key" in
        os_version)
          case "$_kst_val" in auto) _kst_val='"auto"' ;; esac
          _toml_set_trust_key "$KSM_CONFIG" "os_version" "$_kst_val" || {
            unset _kst_key _kst_val
            return 1
          }
          ;;
        vb_key|vb_hash)
          _toml_set_trust_key "$KSM_CONFIG" "$_kst_key" "\"$_kst_val\"" || {
            unset _kst_key _kst_val
            return 1
          }
          ;;
        mask_strongbox_feature)
          # Compatibility entry point for older callers; current OMK owns this
          # switch in [main]. ksm_set_main_field also verifies the read-back.
          ksm_set_main_field "$_kst_key" "$_kst_val" || {
            unset _kst_key _kst_val
            return 1
          }
          # A duplicate legacy key is rejected by current OMK. Remove it only
          # after the new [main] value has passed the read-back check.
          _toml_remove_table_key "$KSM_CONFIG" trust "$_kst_key" || {
            unset _kst_key _kst_val
            return 1
          }
          ;;
        *)
          unset _kst_key _kst_val
          return 1
          ;;
      esac
      ksm_reload
      ;;
    *) unset _kst_key _kst_val; return 1 ;;
  esac
  unset _kst_key _kst_val
}

# MODE "copy" keeps SRC; default "move" consumes it.
ksm_install_keybox() {
  _kik_src="$1" _kik_mode="${2:-move}"
  case "$KSM" in
    omk)
      _ksm_inplace_from "$_kik_src" "$KSM_KEYBOX" || {
        unset _kik_src _kik_mode
        return 1
      }
      [ "$_kik_mode" = "copy" ] || rm -f "$_kik_src"
      ;;
    teesim)
      mkdir -p "$TEESIM_DIR" 2>/dev/null
      if [ "$_kik_mode" = "copy" ]; then
        cp "$_kik_src" "$KSM_KEYBOX" || { unset _kik_src _kik_mode; return 1; }
      else
        mv "$_kik_src" "$KSM_KEYBOX" || { unset _kik_src _kik_mode; return 1; }
      fi
      _teesim_ensure_keybox_field "$TEESIM_CONFIG" || {
        unset _kik_src _kik_mode
        return 1
      }
      ;;
    *)
      mkdir -p "$(dirname "$KSM_KEYBOX")" 2>/dev/null
      if [ "$_kik_mode" = "copy" ]; then
        cp "$_kik_src" "$KSM_KEYBOX" || { unset _kik_src _kik_mode; return 1; }
      else
        mv "$_kik_src" "$KSM_KEYBOX" || { unset _kik_src _kik_mode; return 1; }
      fi
      ;;
  esac
  unset _kik_src _kik_mode
}

