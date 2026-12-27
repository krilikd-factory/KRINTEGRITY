#!/system/bin/sh
# features/omk_early.sh — OMK (KriKey) post-fs-data stage.
#
# Runs from post-fs-data.sh, BEFORE the Android framework starts, so the two
# synchronised props a verifier cross-checks are already in place when
# zygote/system_server cache them:
#   1. ro.boot.vbmeta.digest   <- [trust].vb_hash   (attested boot hash match)
#   2. ro.{vendor.build,build.version}.security_patch
#                              <- [trust].security_patch (framework == native ==
#                                 attestation, so Duck's System-Properties card
#                                 stays clean instead of flagging a layer drift)
# It also seeds the OMK data dir (keystore uid 1017) with the bundled keybox +
# injector so the keymint daemon has a config on the very first boot. The keymint
# daemon itself generates config.toml; this script only REPLAYS the already-synced
# [trust] values it finds there. The security_patch replay is gated by the snapshot
# the patch writer stamps; the vb_hash replay has its own validation (hex, length,
# skip-if-equal) and is intentionally not tied to that patch snapshot.
#
# Ported from KriKey's post-fs-data.sh (James Clef / ITxiao6666).
# No `set -e`: every step is best-effort; boot must continue regardless.
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/constants.sh"

# --- 1. Seed the keystore data dir (uid/gid 1017 = AID_KEYSTORE) ---------------
mkdir -p "$OMK_DIR" "$OMK_DIR/data" "$OMK_DIR/logs" 2>/dev/null || true
chmod 0770 "$OMK_DIR" "$OMK_DIR/data" "$OMK_DIR/logs" 2>/dev/null || true
chown 1017:1017 "$OMK_DIR" "$OMK_DIR/data" "$OMK_DIR/logs" 2>/dev/null || true

if [ ! -f "$OMK_KEYBOX" ] && [ -f "$OMK_HOME/keybox.xml" ]; then
  cp "$OMK_HOME/keybox.xml" "$OMK_KEYBOX" 2>/dev/null || true
fi
if [ ! -f "$OMK_INJECTOR" ] && [ -f "$OMK_HOME/injector.toml" ]; then
  cp "$OMK_HOME/injector.toml" "$OMK_INJECTOR" 2>/dev/null || true
fi
if [ ! -f "$OMK_DIR/google_attestation_status.json" ] && [ -f "$OMK_HOME/google_attestation_status.json" ]; then
  cp "$OMK_HOME/google_attestation_status.json" "$OMK_DIR/google_attestation_status.json" 2>/dev/null || true
fi
[ -f "$OMK_KEYBOX" ]   && { chmod 0600 "$OMK_KEYBOX"   2>/dev/null; chown 1017:1017 "$OMK_KEYBOX"   2>/dev/null; } || true
[ -f "$OMK_INJECTOR" ] && { chmod 0600 "$OMK_INJECTOR" 2>/dev/null; chown 1017:1017 "$OMK_INJECTOR" 2>/dev/null; } || true

# Clear stale restart signals so service.sh does not immediately bounce a daemon
# it is about to start (the pid files themselves are preserved on a soft reboot).
rm -f "$OMK_RESTART_DIR/restart.keymint" "$OMK_RESTART_DIR/restart.injector" \
      "$OMK_RESTART_DIR/restart.all" 2>/dev/null || true

# --- resetprop locator (works pre-framework on KSU / Magisk / APatch) ----------
_oe_find_resetprop() {
  OE_RESETPROP_MODE=direct
  OE_RESETPROP_BIN=
  for _c in /data/adb/ksu/bin/resetprop /data/adb/magisk/resetprop /data/adb/ap/bin/resetprop; do
    [ -x "$_c" ] && { OE_RESETPROP_BIN=$_c; break; }
  done
  if [ -z "$OE_RESETPROP_BIN" ] && [ -x /data/adb/ksud ]; then
    OE_RESETPROP_BIN=/data/adb/ksud; OE_RESETPROP_MODE=ksud
  elif [ -z "$OE_RESETPROP_BIN" ] && [ -x /data/adb/apd ]; then
    OE_RESETPROP_BIN=/data/adb/apd; OE_RESETPROP_MODE=apd
  fi
  [ -n "$OE_RESETPROP_BIN" ] || OE_RESETPROP_BIN=$(command -v resetprop 2>/dev/null)
  if [ -z "$OE_RESETPROP_BIN" ]; then
    for _c in /system_ext/bin/resetprop /system/bin/resetprop; do
      [ -x "$_c" ] && { OE_RESETPROP_BIN=$_c; break; }
    done
  fi
  unset _c
}

_oe_resetprop_set() {
  # ALWAYS in-place (-n). NEVER fall back to the default `resetprop NAME VALUE`
  # mode: default mode deletes and re-creates the prop node, leaving an empty-leaf
  # hole in the system_prop area that integrity detectors flag as a hard resetprop
  # signature (Duck "Custom ROM" / "System Properties", Honeypot prop_area_integrity).
  # The unconditional security-patch replay here set two ro.* props every boot, and
  # on this device the old `-n || bare` fallback fired for both → exactly the two
  # stable holes (@0x560, @0xeec). An in-place update overwrites the value in the
  # existing node (no hole); if it cannot apply, this is a best-effort no-op and a
  # later boot pass (boot_hash / apply_boot_props, both -n) sets the same value.
  # Skip entirely when the prop already holds the target, so nothing is written.
  [ "$(_oe_getprop "$1")" = "$2" ] && return 0
  if [ "$OE_RESETPROP_MODE" = ksud ] || [ "$OE_RESETPROP_MODE" = apd ]; then
    "$OE_RESETPROP_BIN" resetprop -n "$1" "$2" >/dev/null 2>&1 || true
    return 0
  fi
  "$OE_RESETPROP_BIN" -n "$1" "$2" >/dev/null 2>&1 || true
  return 0
}

_oe_getprop() { getprop "$1" 2>/dev/null; }

# --- 2. Replay the synced security patch before the framework caches it --------
# Only fires when the patch writer stamped the snapshot (version=1) AND all four
# [trust] patch fields are the SAME YYYY-MM-DD — i.e. props == attestation.
_oe_reapply_security_patch() (
  [ -r "$OMK_CONFIG" ] || return 0
  [ -f "$OMK_PATCH_SNAPSHOT" ] || return 0
  grep -Eq '^[[:space:]]*version[[:space:]]*=[[:space:]]*1[[:space:]]*$' \
    "$OMK_PATCH_SNAPSHOT" 2>/dev/null || return 0

  _fields=$(awk '
    BEGIN { in_trust = 0; sec = ""; os = ""; ven = ""; boot = "" }
    /^[[:space:]]*\[[^]]+\][[:space:]]*$/ { in_trust = ($0 ~ /^[[:space:]]*\[trust\][[:space:]]*$/); next }
    in_trust {
      line = $0; sub(/[[:space:]]*#.*/, "", line)
      key = line; sub(/[[:space:]]*=.*/, "", key); gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
      if (key != "security_patch" && key != "os_patchlevel" && key != "vendor_patchlevel" && key != "boot_patchlevel") next
      val = line; sub(/^[^=]*=[[:space:]]*/, "", val)
      if (substr(val,1,1) != "\"") next
      val = substr(val,2); q = index(val,"\""); if (q == 0) next; val = substr(val,1,q-1)
      if (key == "security_patch") sec = val
      else if (key == "os_patchlevel") os = val
      else if (key == "vendor_patchlevel") ven = val
      else if (key == "boot_patchlevel") boot = val
    }
    END { if (sec != "" && os != "" && ven != "" && boot != "") printf "%s %s %s %s\n", sec, os, ven, boot }
  ' "$OMK_CONFIG" 2>/dev/null)
  [ -n "$_fields" ] || return 0

  set -f
  IFS=' '
  # shellcheck disable=SC2086
  set -- $_fields
  [ "$#" -eq 4 ] || return 0
  [ "$1" = "$2" ] && [ "$1" = "$3" ] && [ "$1" = "$4" ] || return 0
  case "$1" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
    *) return 0 ;;
  esac
  _date=$1

  _oe_find_resetprop
  [ -n "$OE_RESETPROP_BIN" ] || return 0
  _oe_resetprop_set ro.vendor.build.security_patch "$_date"
  _oe_resetprop_set ro.build.version.security_patch "$_date"
  log_i "OMK_EARLY" "Replayed security patch $_date (vendor+system) before framework"
  return 0
)

# --- 3. Mirror [trust].vb_hash into ro.boot.vbmeta.digest ----------------------
_oe_reapply_vbmeta_digest() (
  [ -r "$OMK_CONFIG" ] || return 0
  _vb=$(awk '
    BEGIN { in_trust = 0; val = "" }
    /^[[:space:]]*\[[^]]+\][[:space:]]*$/ { in_trust = ($0 ~ /^[[:space:]]*\[trust\][[:space:]]*$/); next }
    in_trust {
      line = $0; sub(/[[:space:]]*#.*/, "", line)
      key = line; sub(/[[:space:]]*=.*/, "", key); gsub(/^[[:space:]]+|[[:space:]]+$/, "", key)
      if (key != "vb_hash") next
      val = line; sub(/^[^=]*=[[:space:]]*/, "", val)
      if (substr(val,1,1) != "\"") next
      val = substr(val,2); q = index(val,"\""); if (q == 0) next; val = substr(val,1,q-1)
    }
    END { if (val != "") print val }
  ' "$OMK_CONFIG" 2>/dev/null)
  [ -n "$_vb" ] || return 0
  case "$_vb" in *[!0-9a-fA-F]*) return 0 ;; esac
  [ ${#_vb} -ge 32 ] || return 0

  _oe_find_resetprop
  [ -n "$OE_RESETPROP_BIN" ] || return 0
  [ "$(_oe_getprop ro.boot.vbmeta.digest)" = "$_vb" ] && return 0
  _oe_resetprop_set ro.boot.vbmeta.digest "$_vb"
  log_i "OMK_EARLY" "Mirrored vb_hash into ro.boot.vbmeta.digest before framework"
  return 0
)

_oe_reapply_security_patch || true
_oe_reapply_vbmeta_digest || true
exit 0
