#!/bin/sh
# Multi-engine selection, conservative migration and singleton regressions.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL multi_engine: $*" >&2; exit 1; }
pass() { echo "PASS multi_engine: $*"; }

export SPECTER_DIR="$T/state"
export CONFIG_DIR="$SPECTER_DIR/config"
export MODULES_BASE="$T/modules"
export KRINT_HOME="$MODULES_BASE/krintegrity"
export ENGINES_DIR="$KRINT_HOME/krintegrity_backends"
export OMK_HOME="$ENGINES_DIR/omk"
export OMK_MODULE="$OMK_HOME"
export OMK_DIR="$T/omk-data"
export OMK_RESTART_DIR="$T/omk-runtime"
export OMK_CONFIG="$OMK_DIR/config.toml"
export OMK_KEYBOX="$OMK_DIR/keybox.xml"
export OMK_INJECTOR="$OMK_DIR/injector.toml"
export OMK_PATCH_SNAPSHOT="$OMK_DIR/data/patch-stamp.toml"
export TRICKY_DIR="$T/tricky-data"
export TARGET_FILE="$TRICKY_DIR/keybox.xml"
export TARGET_TXT="$TRICKY_DIR/target.txt"
export TRICKY_CONFIG="$TRICKY_DIR/config.ini"
export SECURITY_PATCH_FILE="$TRICKY_DIR/security_patch.txt"
export KSM_ACTIVE_FILE="$SPECTER_DIR/active_keystore_engine"
export INTEGRITY_PROC="$T/proc"

log_i() { :; }
log_w() { :; }
log_e() { :; }
pidof() { return 1; }
pgrep() { return 1; }
cfg_get() {
  _cg_file="$CONFIG_DIR/val/$1.val"
  if [ -f "$_cg_file" ]; then cat "$_cg_file"; else printf '%s' "$2"; fi
}

# shellcheck source=../lib/constants.sh
. "$ROOT/lib/constants.sh"
# shellcheck source=../lib/keystore_toml.sh
. "$ROOT/lib/keystore_toml.sh"
# shellcheck source=../lib/keystore_txt.sh
. "$ROOT/lib/keystore_txt.sh"
# shellcheck source=../lib/keystore.sh
. "$ROOT/lib/keystore.sh"

mkdir -p "$CONFIG_DIR/val" "$OMK_DIR" "$OMK_HOME" "$TRICKY_DIR" "$SPECTER_DIR"
printf 'auto\n' > "$CONFIG_DIR/val/keystore_manager.val"

# Default and requested-vs-active state.
detect_keystore_manager
[ "$KSM" = omk ] && [ "$KSM_REQUESTED" = omk ] && [ "$KSM_PENDING" = 0 ] || fail "CMK is not the default"
[ "$KSM_FORMAT" = toml ] || fail "CMK no longer uses its TOML contract"
printf 'tee\n' > "$CONFIG_DIR/val/keystore_manager.val"
printf 'omk\n' > "$KSM_ACTIVE_FILE"
detect_keystore_manager
[ "$KSM" = omk ] && [ "$KSM_REQUESTED" = trickystore ] && [ "$KSM_PENDING" = 1 ] || fail "requested engine replaced the active one before boot"
pass "CMK default and pending TEESimulator selection"

# OMK -> TEE: only missing destination files receive migrated data.
cat > "$OMK_KEYBOX" <<'EOF'
<AndroidAttestation>fixture-keybox</AndroidAttestation>
EOF
cat > "$OMK_INJECTOR" <<'EOF'
scoop = [
  "com.example.one",
  "com.example.two",
]
EOF
printf 'legacy=do-not-select\n' > "$TRICKY_CONFIG"
ksm_boot_select
[ "$(cat "$KSM_ACTIVE_FILE")" = trickystore ] || fail "boot did not activate TEESimulator"
[ "$KSM" = trickystore ] && [ "$KSM_PENDING" = 0 ] || fail "TEESimulator active state is inconsistent"
cmp -s "$OMK_KEYBOX" "$TARGET_FILE" || fail "keybox was not carried into TEESimulator"
grep -qx 'com.example.one' "$TARGET_TXT" || fail "first target was not migrated"
grep -qx 'com.example.two' "$TARGET_TXT" || fail "second target was not migrated"
[ "$KSM_FORMAT" = txt ] && [ "$KSM_CONFIG" = "$SECURITY_PATCH_FILE" ] || fail "TEESimulator txt contract was not selected"
[ "$KSM_CONFIG" != "$TRICKY_CONFIG" ] || fail "legacy config.ini was selected instead of security_patch.txt"
pass "OMK to TEESimulator migration uses keybox.xml/target.txt/security_patch.txt"

# TEE -> OMK: existing TEE files and per-app modes survive, a freshly seeded
# default OMK target list is replaced by the migrated user list.
printf 'com.example.keep!\ncom.example.two?\n' > "$TARGET_TXT"
tee_keybox_hash=$(sha256sum "$TARGET_FILE" | awk '{print $1}')
tee_targets_hash=$(sha256sum "$TARGET_TXT" | awk '{print $1}')
omk_keybox_hash=$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')
cat > "$OMK_HOME/injector.toml" <<'EOF'
scoop = ["com.default.only"]
EOF
rm -f "$OMK_INJECTOR"
printf 'omk\n' > "$CONFIG_DIR/val/keystore_manager.val"
ksm_boot_select
[ "$(cat "$KSM_ACTIVE_FILE")" = omk ] || fail "boot did not reactivate CMK"
[ "$(sha256sum "$TARGET_FILE" | awk '{print $1}')" = "$tee_keybox_hash" ] || fail "existing TEE keybox changed"
[ "$(sha256sum "$TARGET_TXT" | awk '{print $1}')" = "$tee_targets_hash" ] || fail "existing TEE target modes changed"
[ "$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')" = "$omk_keybox_hash" ] || fail "existing OMK keybox changed"
grep -q 'com.example.keep' "$OMK_INJECTOR" || fail "first TEE target was not carried back"
grep -q 'com.example.two' "$OMK_INJECTOR" || fail "second TEE target was not carried back"
! grep -q 'com.default.only' "$OMK_INJECTOR" || fail "fresh default target list survived migration"
pass "reverse migration preserves existing files and per-app modes"

# A hand-written OMK target list is not replaced when it already exists.
cat > "$OMK_INJECTOR" <<'EOF'
scoop = ["com.manual.choice"]
EOF
omk_injector_hash=$(sha256sum "$OMK_INJECTOR" | awk '{print $1}')
printf 'tee\n' > "$CONFIG_DIR/val/keystore_manager.val"
ksm_boot_select
[ "$(sha256sum "$OMK_INJECTOR" | awk '{print $1}')" = "$omk_injector_hash" ] || fail "manual OMK target list was overwritten"
[ "$(sha256sum "$TARGET_TXT" | awk '{print $1}')" = "$tee_targets_hash" ] || fail "existing destination targets were overwritten"
pass "manual target files are never overwritten"

# Soft reboot: a live old backend wins and the requested change stays pending.
rm -f "$TARGET_FILE" "$TARGET_TXT"
printf 'omk\n' > "$KSM_ACTIVE_FILE"
ksm_backend_alive() { [ "$1" = omk ]; }
ksm_boot_select
[ "$(cat "$KSM_ACTIVE_FILE")" = omk ] || fail "soft reboot replaced a live backend"
[ "$KSM" = omk ] && [ "$KSM_REQUESTED" = trickystore ] && [ "$KSM_PENDING" = 1 ] || fail "soft-reboot pending state was lost"
[ ! -e "$TARGET_FILE" ] && [ ! -e "$TARGET_TXT" ] || fail "soft-reboot guard migrated into the deferred engine"
pass "soft reboot never activates two backends"

# TEESimulator runtime state does not depend on OMK pidfiles.
# shellcheck source=../lib/integrity.sh
. "$ROOT/lib/integrity.sh"
KSM=trickystore
pidof() { [ "$1" = TEESimulator ]; }
[ "$(integrity_engine_state)" = running ] || fail "running TEESimulator was treated as stopped without OMK pidfiles"
pidof() { return 1; }
[ "$(integrity_engine_state)" = stopped ] || fail "absent TEESimulator was not reported as stopped"
pass "engine-neutral runtime state"

# Late startup is bounded and duplicate launcher/supervisor paths are guarded.
grep -F 'sys.boot_completed' "$ROOT/features/engine_start.sh" >/dev/null || fail "late TEESimulator start is missing"
grep -F '_et_wait" -lt 180' "$ROOT/features/engine_start.sh" >/dev/null || fail "boot_completed wait is not bounded"
grep -F '_es_tee_launching' "$ROOT/features/engine_start.sh" >/dev/null || fail "duplicate launcher guard is missing"
grep -F 'tee-supervisor.pid' "$ROOT/features/engine_start.sh" >/dev/null || fail "supervisor state is not recorded"
pass "bounded late start and duplicate-launch guards"

echo "multi_engine: OK"
