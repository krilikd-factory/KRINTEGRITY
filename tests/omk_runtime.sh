#!/bin/sh
# Headless regression tests for OMK config ownership, PIF import and early digest.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL omk_runtime: $*" >&2; exit 1; }
pass() { echo "PASS omk_runtime: $*"; }

log_i() { :; }
log_w() { :; }
log_e() { :; }
cfg_get() { printf '%s' "$2"; }

export SPECTER_DIR="$T/state"
export CONFIG_DIR="$SPECTER_DIR/config"
export OMK_RESTART_DIR="$T/omk-runtime"
export OMK_HOME="$T/omk-home"
export OMK_DIR="$T/omk-data"
export OMK_CONFIG="$OMK_DIR/config.toml"
export OMK_KEYBOX="$OMK_DIR/keybox.xml"
export OMK_INJECTOR="$OMK_DIR/injector.toml"
export OMK_PATCH_SNAPSHOT="$OMK_DIR/data/patch-stamp.toml"
export PIF_DIR="$T/pif"
mkdir -p "$CONFIG_DIR" "$OMK_RESTART_DIR" "$OMK_DIR" "$OMK_HOME" "$PIF_DIR"

# shellcheck source=../lib/constants.sh
. "$ROOT/lib/constants.sh"
# shellcheck source=../lib/keystore_toml.sh
. "$ROOT/lib/keystore_toml.sh"
# shellcheck source=../lib/keystore.sh
. "$ROOT/lib/keystore.sh"
_ksm_wait_file() { [ -f "$1" ]; }
ksm_reload() { :; }

# Exercise the daemon selectors without entering their permanent runtime loops.
# A stale state copy must lose to the bundled payload, then become a fallback.
SELECTORS="$T/selectors"
mkdir -p "$SELECTORS/module/libs/arm64-v8a" "$SELECTORS/state"
awk '/^find_module_keymint\(\)/ { capture=1 } capture { print } capture && /^}/ { exit }' \
  "$ROOT/krintegrity_backends/omk/daemon" > "$SELECTORS/daemon.sh"
awk '/^find_module_injector\(\)/ { capture=1 } capture { print } capture && /^}/ { exit }' \
  "$ROOT/krintegrity_backends/omk/daemon-injector" > "$SELECTORS/injector.sh"
MODDIR="$SELECTORS/module"
STATE_DIR="$SELECTORS/state"
. "$SELECTORS/daemon.sh"
. "$SELECTORS/injector.sh"
: > "$MODDIR/libs/arm64-v8a/keymint"
: > "$MODDIR/libs/arm64-v8a/inject"
: > "$STATE_DIR/keymint"
: > "$STATE_DIR/inject"
[ "$(find_module_keymint)" = "$MODDIR/libs/arm64-v8a/keymint" ] || fail "daemon selected stale state keymint"
[ "$(find_module_injector)" = "$MODDIR/libs/arm64-v8a/inject" ] || fail "injector selected stale state inject"
rm -f "$MODDIR/libs/arm64-v8a/keymint" "$MODDIR/libs/arm64-v8a/inject"
[ "$(find_module_keymint)" = "$STATE_DIR/keymint" ] || fail "daemon lost legacy keymint fallback"
[ "$(find_module_injector)" = "$STATE_DIR/inject" ] || fail "injector lost legacy inject fallback"
unset MODDIR STATE_DIR
pass "daemon and injector prefer bundled binaries with legacy fallback"

# The old state-first path inherited system_file from OMK's hot-update deployer.
# Bundled-first startup must label BOTH payloads, not only daemon-injector's inject.
grep -F 'chcon u:object_r:system_file:s0 "$TARGET"' \
  "$ROOT/krintegrity_backends/omk/daemon" >/dev/null || fail "daemon does not label bundled keymint system_file"
grep -F 'chcon u:object_r:system_file:s0 "$_ob"' \
  "$ROOT/features/engine_start.sh" >/dev/null || fail "engine starter does not label both OMK payloads"
grep -F '"$OMK_SRC/libs/$ABI_DIR/keymint" "$OMK_SRC/libs/$ABI_DIR/inject"' \
  "$ROOT/customize.sh" >/dev/null || fail "installer does not label both OMK payloads"
pass "bundled keymint and inject receive the hot-update SELinux label"

cat > "$OMK_CONFIG" <<'EOF'
version = 3

[main]
ta_operation_delay_ms = [
  9,
  21,
]
ta_generation_delay_ms = [
  6,
  16,
]
ta_control_delay_ms = [
  1,
  4,
]
mask_strongbox_feature = false

[crypto]
root_kek_seed = "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"
kak_seed = "11112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"

[trust]
mask_strongbox_feature = true
force_skip_system_biometric_hat_verification = true
vb_hash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
EOF
crypto_before=$(awk '/^\[crypto\]/{capture=1} /^\[trust\]/{capture=0} capture' "$OMK_CONFIG")
KSM=omk
KSM_FORMAT=toml
KSM_CONFIG="$OMK_CONFIG"
ksm_migrate_omk_config || fail "config migration failed"
python3 - "$OMK_CONFIG" <<'PY' || fail "multiline delay migration produced invalid TOML"
import sys, tomllib
with open(sys.argv[1], 'rb') as stream:
    tomllib.load(stream)
PY
! grep -Eq '^[[:space:]]*(9|21|6|16|1|4),[[:space:]]*$' "$OMK_CONFIG" || fail "orphan delay values remain after multiline migration"
[ "$(_toml_get_main_key "$OMK_CONFIG" mask_strongbox_feature)" = true ] || fail "legacy StrongBox mask did not move to [main]"
[ "$(_toml_get_main_key "$OMK_CONFIG" force_skip_system_biometric_hat_verification)" = true ] || fail "legacy biometric switch did not move to [main]"
for key in ta_operation_delay_ms ta_generation_delay_ms ta_control_delay_ms; do
  [ "$(_toml_get_main_key "$OMK_CONFIG" "$key")" = "[0, 0]" ] || fail "$key was not zeroed in [main]"
done
awk '/^\[trust\]/{capture=1} capture' "$OMK_CONFIG" > "$T/trust-section"
! grep -Eq '^[[:space:]]*(mask_strongbox_feature|force_skip_system_biometric_hat_verification)[[:space:]]*=' "$T/trust-section" || fail "legacy keys remain in [trust]"
crypto_after=$(awk '/^\[crypto\]/{capture=1} /^\[trust\]/{capture=0} capture' "$OMK_CONFIG")
[ "$crypto_before" = "$crypto_after" ] || fail "[crypto] changed during migration"
first_hash=$(sha256sum "$OMK_CONFIG" | awk '{print $1}')
ksm_migrate_omk_config || fail "idempotent migration failed"
[ "$first_hash" = "$(sha256sum "$OMK_CONFIG" | awk '{print $1}')" ] || fail "second migration rewrote the config"
ksm_set_main_field mask_strongbox_feature false || fail "StrongBox read-back setter failed"
[ "$(_toml_get_main_key "$OMK_CONFIG" mask_strongbox_feature)" = false ] || fail "StrongBox false was not persisted"
pass "[main]/[trust] migration is scoped, verified and idempotent"

# A failed replacement write must not destroy the only saved legacy value.
MIGRATION_FAILURE="$T/migration-write-failure.toml"
cat > "$MIGRATION_FAILURE" <<'EOF'
[main]
ta_operation_delay_ms = [0, 0]
ta_generation_delay_ms = [0, 0]
ta_control_delay_ms = [0, 0]
mask_strongbox_feature = false

[trust]
mask_strongbox_feature = true
EOF
(
  ksm_set_main_field() { return 1; }
  KSM_CONFIG="$MIGRATION_FAILURE"
  if ksm_migrate_omk_config; then
    echo "migration unexpectedly succeeded after an injected write failure" >&2
    exit 1
  fi
) || fail "migration failure handling returned success"
[ "$(_toml_get_trust_key "$MIGRATION_FAILURE" mask_strongbox_feature)" = true ] || fail "failed migration deleted the legacy StrongBox value"
[ "$(_toml_get_main_key "$MIGRATION_FAILURE" mask_strongbox_feature)" = false ] || fail "failed migration changed the existing [main] value"

# The compatibility setter must remove a legacy duplicate only after [main] is set.
printf 'mask_strongbox_feature = true\n' >> "$OMK_CONFIG"
ksm_set_trust_field mask_strongbox_feature false || fail "StrongBox compatibility setter failed"
[ "$(_toml_get_main_key "$OMK_CONFIG" mask_strongbox_feature)" = false ] || fail "compatibility setter lost the [main] value"
awk '/^\[trust\]/{capture=1} capture' "$OMK_CONFIG" > "$T/trust-compat-section"
! grep -Eq '^[[:space:]]*mask_strongbox_feature[[:space:]]*=' "$T/trust-compat-section" || fail "compatibility setter left a legacy [trust] duplicate"
pass "failed migration preserves legacy values and compatibility removes duplicates"

# Reproduce the field failure from V3/V3.1: inline zero values followed by the
# old multiline array tails. The repair must remove only those known orphans.
CORRUPTED="$T/already-corrupted.toml"
cat > "$CORRUPTED" <<'EOF'
version = 3

[main]
ta_operation_delay_ms = [0, 0]
  9,
  21,
]
ta_generation_delay_ms = [0, 0]
  6,
  16,
]
ta_control_delay_ms = [0, 0]
  1,
  4,
]
mask_strongbox_feature = true

[crypto]
root_kek_seed = "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"

[trust]
vb_hash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
EOF
KSM_CONFIG="$CORRUPTED"
ksm_migrate_omk_config || fail "repair of already-corrupted config failed"
python3 - "$CORRUPTED" <<'PY' || fail "repaired field config is still invalid TOML"
import sys, tomllib
with open(sys.argv[1], 'rb') as stream:
    config = tomllib.load(stream)
assert config['main']['ta_operation_delay_ms'] == [0, 0]
assert config['main']['ta_generation_delay_ms'] == [0, 0]
assert config['main']['ta_control_delay_ms'] == [0, 0]
assert config['main']['mask_strongbox_feature'] is True
assert config['crypto']['root_kek_seed'] == '00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff'
PY
! grep -Eq '^[[:space:]]*(9|21|6|16|1|4),[[:space:]]*$' "$CORRUPTED" || fail "field corruption orphans were not removed"
repaired_hash=$(sha256sum "$CORRUPTED" | awk '{print $1}')
ksm_migrate_omk_config || fail "repaired config migration is not idempotent"
[ "$repaired_hash" = "$(sha256sum "$CORRUPTED" | awk '{print $1}')" ] || fail "repaired config changed on the second pass"
KSM_CONFIG="$OMK_CONFIG"
pass "multiline and already-corrupted delay arrays are repaired safely"

# TOML permits whitespace and comments after table headers. They must not cause
# a duplicate table or prevent legacy-key cleanup.
COMMENTED="$T/commented-table-headers.toml"
cat > "$COMMENTED" <<'EOF'
version = 3

[main] # managed settings
ta_operation_delay_ms = [0, 0]
ta_generation_delay_ms = [0, 0]
ta_control_delay_ms = [0, 0]
mask_strongbox_feature = false

[trust] # legacy fields
mask_strongbox_feature = true
vb_hash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
EOF
KSM_CONFIG="$COMMENTED"
ksm_migrate_omk_config || fail "migration failed with commented table headers"
python3 - "$COMMENTED" <<'PY' || fail "commented table headers produced invalid or duplicate TOML"
import sys, tomllib
with open(sys.argv[1], 'rb') as stream:
    config = tomllib.load(stream)
assert config['main']['mask_strongbox_feature'] is True
assert 'mask_strongbox_feature' not in config['trust']
PY
[ "$(_toml_get_main_key "$COMMENTED" mask_strongbox_feature)" = true ] || fail "commented [main] header was not read"
KSM_CONFIG="$OMK_CONFIG"
pass "TOML table headers with comments remain unique and parseable"

# A fake bundled keymint records management calls and returns OMK state. The
# executable legacy copy deliberately fails if an upgrade accidentally uses it.
export STUB_DIR="$T/keymint-stub"
mkdir -p "$STUB_DIR" "$OMK_HOME/libs/arm64-v8a"
cat > "$OMK_HOME/libs/arm64-v8a/keymint" <<'EOF'
#!/bin/sh
case "${1:-}" in
  --webui-get-pif-fingerprint-state)
    cat "$STUB_DIR/state" 2>/dev/null || printf '{"enabled":false}\n'
    ;;
  --webui-import-pif-fingerprint)
    [ "$#" -eq 5 ] || exit 2
    printf '1\n' >> "$STUB_DIR/imports"
    printf '%s' "$2" | base64 -d > "$STUB_DIR/last-import.prop"
    cat "$STUB_DIR/import-result"
    ;;
  --webui-read-vbmeta-public-key-digest)
    printf 'called\n' >> "$STUB_DIR/digest-calls"
    cat "$STUB_DIR/digest-result"
    ;;
  *) exit 2 ;;
esac
EOF
cat > "$OMK_RESTART_DIR/keymint" <<'EOF'
#!/bin/sh
printf 'stale hot-update keymint was selected\n' >&2
exit 91
EOF
chmod +x "$OMK_HOME/libs/arm64-v8a/keymint" "$OMK_RESTART_DIR/keymint"
[ "$(omk_keymint_bin)" = "$OMK_HOME/libs/arm64-v8a/keymint" ] || fail "management selected stale hot-update keymint"
printf '{"enabled":true}\n' > "$STUB_DIR/state"
printf '{"enabled":true}\n' > "$STUB_DIR/import-result"
cat > "$PIF_DIR/custom.pif.prop" <<'EOF'
FINGERPRINT=google/test_device/test_device:15/TEST/1:user/release-keys
MODEL=Test Pixel
MANUFACTURER=Google
SECURITY_PATCH=2026-01-01
spoofProvider=0
EOF
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" || fail "initial PIF import failed"
[ "$(wc -l < "$STUB_DIR/imports")" -eq 1 ] || fail "initial PIF import count is not one"
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" || fail "cached PIF state failed"
[ "$(wc -l < "$STUB_DIR/imports")" -eq 1 ] || fail "unchanged PIF was imported twice"
printf 'spoofProps=1\n' >> "$PIF_DIR/custom.pif.prop"
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" || fail "changed PIF import failed"
[ "$(wc -l < "$STUB_DIR/imports")" -eq 2 ] || fail "changed PIF did not trigger exactly one new import"
cat >> "$PIF_DIR/custom.pif.prop" <<'EOF'
spoofVendingFinger=1
spoofSignature=1
spoofVendingSdk=1
EOF
omk_sync_pif_profile "$PIF_DIR/custom.pif.prop" || fail "legacy PIF flag migration failed"
[ "$(wc -l < "$STUB_DIR/imports")" -eq 3 ] || fail "legacy PIF flags did not trigger one import"
grep -qx 'spoofVendingBuild=1' "$STUB_DIR/last-import.prop" || fail "spoofVendingFinger did not migrate"
grep -qx 'spoofSignature=0' "$STUB_DIR/last-import.prop" || fail "unsupported signature flag was not disabled in the import copy"
grep -qx 'spoofVendingSdk=0' "$STUB_DIR/last-import.prop" || fail "unsupported Vending SDK flag was not disabled in the import copy"
! grep -q '^spoofVendingFinger=' "$STUB_DIR/last-import.prop" || fail "legacy Vending flag reached OMK"
cp "$PIF_DIR/custom.pif.prop" "$PIF_DIR/invalid.prop"
sed -i '/^MANUFACTURER=/d' "$PIF_DIR/invalid.prop"
! omk_sync_pif_profile "$PIF_DIR/invalid.prop" || fail "incomplete PIF was accepted"
[ "$(wc -l < "$STUB_DIR/imports")" -eq 3 ] || fail "incomplete PIF reached keymint"
pass "PIF uses OMK import API with hash/state read-back"

# Flag changes are transactional: a rejected candidate must not modify the active
# prop or provider cfg, while a successful import publishes exactly one new value.
export SPECTER_PIF_FLAGS="$T/pif-flags.json"
printf '{"enabled":false}\n' > "$STUB_DIR/import-result"
active_before=$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')
if sh "$ROOT/features/pif_flags.sh" set spoofBuild 1 >/dev/null 2>&1; then
  fail "PIF flag setter accepted a rejected OMK import"
fi
[ "$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')" = "$active_before" ] || fail "failed OMK import changed the active PIF prop"
if find "$PIF_DIR" -type f -name '*.new.*.prop' | grep -q .; then
  fail "failed OMK import left a candidate prop behind"
fi
mkdir -p "$CONFIG_DIR/val"
printf '1\n' > "$CONFIG_DIR/val/pif_spoof_provider.val"
sed -i 's/^spoofProvider=.*/spoofProvider=1/' "$PIF_DIR/custom.pif.prop"
active_before=$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')
rm -f "$SPECTER_DIR/omk_pif_import.sha256"
if sh "$ROOT/features/pif_flags.sh" set spoofProvider 0 >/dev/null 2>&1; then
  fail "provider setter accepted a rejected OMK import"
fi
[ "$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')" = "$active_before" ] || fail "failed provider import changed the active prop"
[ "$(cat "$CONFIG_DIR/val/pif_spoof_provider.val")" = 1 ] || fail "failed provider import changed its cfg value"
printf '{"enabled":true}\n' > "$STUB_DIR/import-result"
sh "$ROOT/features/pif_flags.sh" set spoofBuild 1 >/dev/null 2>&1 || fail "valid transactional PIF update failed"
grep -qx 'spoofBuild=1' "$PIF_DIR/custom.pif.prop" || fail "successful OMK import did not publish the PIF flag"
pass "PIF flag updates roll back cleanly on OMK rejection"

# Early-boot digest tests run the real feature with only Android tools stubbed.
EARLY="$T/early"
mkdir -p "$EARLY/bin" "$EARLY/props"
cat > "$EARLY/bin/getprop" <<'EOF'
#!/bin/sh
cat "$EARLY_PROPS/$1" 2>/dev/null || true
EOF
cat > "$EARLY/bin/resetprop" <<'EOF'
#!/bin/sh
if [ "$1" = "-n" ]; then
  printf '%s\n' "$3" > "$EARLY_PROPS/$2"
  exit 0
fi
exit 2
EOF
chmod +x "$EARLY/bin/getprop" "$EARLY/bin/resetprop"
export EARLY_PROPS="$EARLY/props"
export MODULES_BASE="$T/modules"
export KRINT_HOME="$MODULES_BASE/krintegrity"
export ENGINES_DIR="$KRINT_HOME/krintegrity_backends"
export PATH="$EARLY/bin:$PATH"
export OMK_HOME

run_early() { sh "$ROOT/features/omk_early.sh" >/dev/null 2>&1; }

# A migration reload must survive post-fs-data. engine_start.sh alone decides
# whether a live daemon needs it or a not-yet-started child should have it cleared.
sed -i 's/^ta_operation_delay_ms = \[0, 0\]$/ta_operation_delay_ms = [7, 9]/' "$OMK_CONFIG"
rm -f "$OMK_RESTART_DIR/restart.keymint"
run_early
[ -f "$OMK_RESTART_DIR/restart.keymint" ] || fail "early boot discarded the migration reload request"
rm -f "$OMK_RESTART_DIR/restart.keymint"
grep -F 'if ! _es_pid_alive "$OMK_RESTART_DIR/keymint-daemon.pid" "$_home/daemon"; then' \
  "$ROOT/features/engine_start.sh" >/dev/null || fail "engine starter does not distinguish a live daemon before clearing reload"
pass "migration reload survives early boot and is conditional at engine start"

VALID=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
COMPUTED=cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc
printf '%s\n' "$VALID" > "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest"
printf '%s\n' "$COMPUTED" > "$STUB_DIR/digest-result"
run_early
[ "$(cat "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest")" = "$VALID" ] || fail "existing bootloader public-key digest was overwritten"
rm -f "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest" "$STUB_DIR/digest-calls"
run_early
[ "$(cat "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest")" = "$COMPUTED" ] || fail "verified computed digest was not applied"
[ -f "$STUB_DIR/digest-calls" ] || fail "verified keymint digest source was not called"
rm -f "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest"
printf 'not-a-digest\n' > "$STUB_DIR/digest-result"
run_early
[ ! -s "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest" ] || fail "invalid digest source populated the property"
printf '%s\n' bootloader-opaque > "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest"
run_early
[ "$(cat "$EARLY_PROPS/ro.boot.vbmeta.public_key_digest")" = bootloader-opaque ] || fail "opaque bootloader value was replaced"
pass "early public-key digest is source-verified and never fabricated"

rm -f "$OMK_HOME/libs/arm64-v8a/keymint"
[ "$(omk_keymint_bin)" = "$OMK_RESTART_DIR/keymint" ] || fail "management lost legacy keymint fallback"
pass "management commands use the same bundled-first selection"

echo "ALL OMK RUNTIME TESTS PASSED"
