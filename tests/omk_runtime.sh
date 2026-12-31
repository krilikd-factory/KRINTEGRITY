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

# Removing a managed key whose value is a multiline array must drop the whole
# value, not leave its element lines behind as bare (invalid) TOML keys.
MULTI_REMOVE="$T/multiline-remove.toml"
cat > "$MULTI_REMOVE" <<'EOF'
[main]
mask_strongbox_feature = false

[trust]
mask_strongbox_feature = [
  1,
  2,
]
vb_hash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
EOF
_toml_remove_table_key "$MULTI_REMOVE" trust mask_strongbox_feature || fail "multiline key removal failed"
python3 - "$MULTI_REMOVE" <<'PY2' || fail "multiline key removal produced invalid TOML"
import sys, tomllib
with open(sys.argv[1], 'rb') as stream:
    config = tomllib.load(stream)
assert 'mask_strongbox_feature' not in config['trust']
assert config['trust']['vb_hash'] == 'a' * 64
assert config['main']['mask_strongbox_feature'] is False
PY2
pass "multiline managed keys are removed through their closing bracket"

# A "]" inside a comment or a string, or a nested array, is not the end of the
# value: the remover and the setter follow the bracket depth outside strings.
TRICKY="$T/tricky-array.toml"
cat > "$TRICKY" <<'TOMLEOF'
[main]
legacy = [
  1, # ]
  "a]b",
  'c]',
  [2, 3],
  4,
]
keep = 1

[trust]
mask_strongbox_feature = [ # ]
  [1],
  2,
]
vb_hash = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
TOMLEOF
_toml_remove_table_key "$TRICKY" main legacy || fail "removal of an array with bracket text failed"
_toml_set_table_key "$TRICKY" trust mask_strongbox_feature false || fail "replacing an array with bracket text failed"
python3 - "$TRICKY" <<'PY3' || fail "array with a bracket in a comment or string left invalid TOML"
import sys, tomllib
with open(sys.argv[1], 'rb') as stream:
    config = tomllib.load(stream)
assert config['main'] == {'keep': 1}, config
assert config['trust']['mask_strongbox_feature'] is False, config
assert config['trust']['vb_hash'] == 'a' * 64, config
PY3
pass "array values end at bracket depth zero, not at a bracket in a comment or string"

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
    [ -f "$STUB_DIR/import-delay" ] && sleep "$(cat "$STUB_DIR/import-delay")"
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

# OMK accepted the candidate but the prop could not be renamed into place: OMK
# must be put back on the prop that is still active, and the call reports err.
# The PIF flag lock is released when its newest generation carries a .done
# marker (or there is no generation at all).
pf_lock_free() {
  pf_g=$(ls "$SPECTER_DIR/.lock" 2>/dev/null | sed -n 's/^pif_flags\.g\.\([0-9][0-9]*\)$/\1/p' | sort -n | tail -n 1)
  [ -z "$pf_g" ] || [ -e "$SPECTER_DIR/.lock/pif_flags.g.$pf_g.done" ]
}
pf_lock_tidy() {   # nothing but the newest generation and its marker is left
  [ -z "$(ls "$SPECTER_DIR/.lock" 2>/dev/null | grep -v '^pif_flags\.g\.[0-9][0-9]*\(\.done\)\{0,1\}$')" ] &&
    [ "$(ls "$SPECTER_DIR/.lock" 2>/dev/null | grep -c '^pif_flags\.g\.[0-9][0-9]*$')" -le 1 ]
}
sed -i 's/^spoofBuild=.*/spoofBuild=1/' "$PIF_DIR/custom.pif.prop"
active_before=$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')
mkdir -p "$T/mvfail"
printf '#!/bin/sh\nfor a; do last=$a; done\ncase "$last" in *custom.pif.prop) exit 1 ;; esac\nexec %s "$@"\n' "$(command -v mv)" > "$T/mvfail/mv"
chmod +x "$T/mvfail/mv"
imports_before=$(wc -l < "$STUB_DIR/imports")
rm -f "$SPECTER_DIR/omk_pif_import.sha256"
if out=$(PATH="$T/mvfail:$PATH" sh "$ROOT/features/pif_flags.sh" set spoofBuild 0 2>/dev/null); then
  fail "PIF setter reported success after the prop rename failed"
fi
[ "$out" = err ] || fail "failed prop rename did not report err"
[ "$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')" = "$active_before" ] || fail "failed prop rename changed the active prop"
[ "$(wc -l < "$STUB_DIR/imports")" -eq $((imports_before + 2)) ] || fail "OMK was not re-imported from the active prop after a failed rename"
grep -qx 'spoofBuild=1' "$STUB_DIR/last-import.prop" || fail "OMK kept the unpublished candidate after a failed rename"
pf_lock_free || fail "PIF flag lock was not released after a failed rename"
pf_lock_tidy || fail "PIF flag lock left a private pid file or an old generation behind"
pass "a failed prop rename re-imports the active prop into OMK"

# spoofProvider: cfg is written and verified before the import. Success mirrors
# the verified value into the prop; a failed cfg write changes nothing and
# reports an error instead of ok.
sh "$ROOT/features/pif_flags.sh" set spoofProvider 0 >/dev/null 2>&1 || fail "valid provider update failed"
[ "$(cat "$CONFIG_DIR/val/pif_spoof_provider.val")" = 0 ] || fail "successful provider update did not persist cfg"
grep -qx 'spoofProvider=0' "$PIF_DIR/custom.pif.prop" || fail "provider enforcement did not mirror the verified cfg value"
printf '1\n' > "$CONFIG_DIR/val/pif_spoof_provider.val"
sed -i 's/^spoofProvider=.*/spoofProvider=1/' "$PIF_DIR/custom.pif.prop"
rm -f "$CONFIG_DIR/val/pif_spoof_provider.val"
mkdir "$CONFIG_DIR/val/pif_spoof_provider.val"
active_before=$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')
imports_before=$(wc -l < "$STUB_DIR/imports")
rm -f "$SPECTER_DIR/omk_pif_import.sha256"
if out=$(sh "$ROOT/features/pif_flags.sh" set spoofProvider 0 2>/dev/null); then
  fail "provider setter reported success after a failed cfg write"
fi
[ "$out" = err ] || fail "failed provider cfg write did not report err"
[ "$(sha256sum "$PIF_DIR/custom.pif.prop" | awk '{print $1}')" = "$active_before" ] || fail "failed provider cfg write changed the active prop"
[ "$(wc -l < "$STUB_DIR/imports")" -eq "$imports_before" ] || fail "failed provider cfg write still imported into OMK"
rmdir "$CONFIG_DIR/val/pif_spoof_provider.val"
printf '0\n' > "$CONFIG_DIR/val/pif_spoof_provider.val"
sed -i 's/^spoofProvider=.*/spoofProvider=0/' "$PIF_DIR/custom.pif.prop"
pf_lock_free || fail "PIF flag lock was not released"
pass "provider cfg is verified before import and never re-published after failure"

# Overlapping set calls for different flags must all survive. The slow import
# widens the window in which an unlocked writer would lose an update. One of the
# writers has a broken flock first on PATH: the lock must not depend on which
# tools a caller finds, or callers could hold different locks at once.
mkdir -p "$T/badflock"
printf '#!/bin/sh\necho "flock: applet not found" >&2\nexit 127\n' > "$T/badflock/flock"
chmod +x "$T/badflock/flock"
pf_concurrent() {   # $@ = flags set at once, each by its own writer
  for pf_fl; do sed -i "/^$pf_fl=/d" "$PIF_DIR/custom.pif.prop"; done
  rm -f "$SPECTER_DIR/omk_pif_import.sha256"
  printf '2\n' > "$STUB_DIR/import-delay"
  pf_pids=""
  pf_alt=0
  for pf_fl; do
    if [ "$pf_alt" = 1 ]; then
      PATH="$T/badflock:$PATH" sh "$ROOT/features/pif_flags.sh" set "$pf_fl" 1 >/dev/null 2>&1 &
    else
      sh "$ROOT/features/pif_flags.sh" set "$pf_fl" 1 >/dev/null 2>&1 &
    fi
    pf_pids="$pf_pids $!"
    pf_alt=$((1 - pf_alt))
  done
  for pf_p in $pf_pids; do wait "$pf_p" || fail "a concurrent PIF flag update failed"; done
  rm -f "$STUB_DIR/import-delay"
  for pf_fl; do
    grep -qx "$pf_fl=1" "$PIF_DIR/custom.pif.prop" || fail "concurrent update lost $pf_fl"
  done
  pf_lock_free || fail "PIF flag lock was not released after concurrent updates"
  pf_lock_tidy || fail "concurrent updates left old lock generations behind"
}
pf_concurrent spoofProps spoofVendingBuild
pf_concurrent spoofBuild spoofProps spoofVendingBuild
pass "concurrent PIF flag updates are serialized without lost changes"

# A killed writer leaves its generation behind with a dead pid: the next update
# takes the next generation at once instead of waiting.
printf '5\n' > "$STUB_DIR/import-delay"
rm -f "$SPECTER_DIR/omk_pif_import.sha256"
# The writer runs in its own process group, so the kill takes its OMK helper too.
rm -f "$T/pf-kill.pgid"
setsid sh -c 'echo $$ > "$1"; exec sh "$2" set spoofProps 0' _ "$T/pf-kill.pgid" "$ROOT/features/pif_flags.sh" >/dev/null 2>&1 &
sleep 1
pf_kill=$(cat "$T/pf-kill.pgid" 2>/dev/null) || fail "killed-writer test could not start the writer"
kill -s KILL -- "-$pf_kill" 2>/dev/null || fail "killed-writer test could not kill the writer group"
sleep 1
pf_lock_free && fail "killed-writer test: the writer did not hold the lock"
rm -f "$STUB_DIR/import-delay"
pf_t0=$(date +%s)
sh "$ROOT/features/pif_flags.sh" set spoofProps 1 >/dev/null 2>&1 || fail "update after a killed writer failed"
[ $(( $(date +%s) - pf_t0 )) -lt 5 ] || fail "a killed writer's lock made the next update wait"
grep -qx 'spoofProps=1' "$PIF_DIR/custom.pif.prop" || fail "update after a killed writer was not published"
pf_lock_free || fail "PIF flag lock was not released after superseding a killed writer"
pass "a killed writer never blocks later PIF flag updates"

# A generation left with a dead pid, or damaged to empty, is superseded.
sh -c 'exit 0' &
dead_pid=$!
wait "$dead_pid" || true
pf_seed() {   # $1 = content of a newest generation nobody holds
  rm -rf "$SPECTER_DIR/.lock"; mkdir -p "$SPECTER_DIR/.lock"
  printf '%s' "$1" > "$SPECTER_DIR/.lock/pif_flags.g.7"
}
pf_seed "$dead_pid"
sh "$ROOT/features/pif_flags.sh" set spoofProps 0 >/dev/null 2>&1 || fail "lock left by a dead writer blocked the update"
grep -qx 'spoofProps=0' "$PIF_DIR/custom.pif.prop" || fail "update after a dead writer's lock was not published"
[ -e "$SPECTER_DIR/.lock/pif_flags.g.8.done" ] || fail "the update did not take the next lock generation"
pf_lock_tidy || fail "the dead writer's lock generation was not cleaned up"
pf_seed ""
sh "$ROOT/features/pif_flags.sh" set spoofProps 1 >/dev/null 2>&1 || fail "an empty lock generation blocked the update"
grep -qx 'spoofProps=1' "$PIF_DIR/custom.pif.prop" || fail "update after an empty lock generation was not published"
pf_lock_free || fail "PIF flag lock was not released after superseding an empty generation"

# Several waiters that all find the same dead owner: each generation has exactly
# one winner, so every flag survives. Three writers cover a waiter that acts on
# an old view while the others have moved on.
for pf_round in 1 2 3 4 5; do
  pf_seed "$dead_pid"
  pf_concurrent spoofBuild spoofProps spoofVendingBuild
done
pass "a dead owner's PIF flag lock is superseded by exactly one waiter at a time"

# A held lock names its live owner for the whole update, and a live owner is
# waited for, never superseded.
printf '2\n' > "$STUB_DIR/import-delay"
rm -f "$SPECTER_DIR/omk_pif_import.sha256"
sh "$ROOT/features/pif_flags.sh" set spoofProps 0 >/dev/null 2>&1 &
pf_slow=$!
sleep 1
pf_g=$(ls "$SPECTER_DIR/.lock" | sed -n 's/^pif_flags\.g\.\([0-9][0-9]*\)$/\1/p' | sort -n | tail -n 1)
[ "$(cat "$SPECTER_DIR/.lock/pif_flags.g.$pf_g" 2>/dev/null)" = "$pf_slow" ] || { kill "$pf_slow" 2>/dev/null; fail "a live PIF flag lock does not carry its owner pid"; }
wait "$pf_slow" || fail "PIF flag update under a held lock failed"
rm -f "$STUB_DIR/import-delay"
sleep 30 &
pf_live=$!
pf_seed "$pf_live"
sh "$ROOT/features/pif_flags.sh" set spoofProps 1 >/dev/null 2>&1 &
pf_wait=$!
sleep 2
grep -qx 'spoofProps=0' "$PIF_DIR/custom.pif.prop" || { kill "$pf_wait" "$pf_live" 2>/dev/null; fail "an update ran while a live owner held the lock"; }
kill "$pf_live" 2>/dev/null; wait "$pf_live" 2>/dev/null || true
wait "$pf_wait" || fail "the waiting update failed after the live owner went away"
grep -qx 'spoofProps=1' "$PIF_DIR/custom.pif.prop" || fail "the waiting update was not published"
pf_lock_free || fail "PIF flag lock was not released after waiting for a live owner"
pass "a held PIF flag lock always names its live owner and is waited for"

# A lock that can never be linked (full disk, no hard links) must end in an
# error after the usual wait. It must not spin: count the link attempts.
rm -rf "$SPECTER_DIR/.lock"
mkdir -p "$T/badln"
printf '#!/bin/sh\necho x >> "%s"\nexit 1\n' "$T/badln.calls" > "$T/badln/ln"
printf '#!/bin/sh\nexit 0\n' > "$T/badln/sleep"
chmod +x "$T/badln/ln" "$T/badln/sleep"
pf_out=$(PATH="$T/badln:$PATH" timeout 20 sh "$ROOT/features/pif_flags.sh" set spoofProps 0 2>/dev/null) && fail "an update ran without the lock"
[ "$pf_out" = err ] || fail "a lock that cannot be linked did not end in an error"
[ "$(wc -l < "$T/badln.calls")" -le 30 ] || fail "a lock that cannot be linked was retried without a pause"
grep -qx 'spoofProps=1' "$PIF_DIR/custom.pif.prop" || fail "a failed lock changed the prop"
pass "a PIF flag lock that cannot be linked fails cleanly"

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

# Run the real engine starter in an isolated module tree with stub daemons.
# A marker survives only while the daemon that consumes it is alive.
ES="$T/es"
mkdir -p "$ES/features" "$ES/krintegrity_backends/omk"
cp "$ROOT/features/engine_start.sh" "$ES/features/engine_start.sh"
ln -s "$ROOT/lib" "$ES/lib"
for d in daemon daemon-injector; do
  printf '#!/bin/sh\n[ "${ES_STUB_HOLD:-0}" = 1 ] && sleep 30\nexit 0\n' > "$ES/krintegrity_backends/omk/$d"
done
ES_HOME="$ES/features/../krintegrity_backends/omk"
es_markers() { : > "$OMK_RESTART_DIR/restart.keymint"; : > "$OMK_RESTART_DIR/restart.injector"; : > "$OMK_RESTART_DIR/restart.all"; }
run_engine() { sh "$ES/features/engine_start.sh" >/dev/null 2>&1; }
ES_STUB_HOLD=1 sh "$ES_HOME/daemon-injector" &
es_injector=$!
printf '%s' "$es_injector" > "$OMK_RESTART_DIR/injector-daemon.pid"
rm -f "$OMK_RESTART_DIR/keymint-daemon.pid"
es_markers
run_engine || { kill "$es_injector" 2>/dev/null; fail "engine starter failed with a live injector"; }
[ ! -e "$OMK_RESTART_DIR/restart.keymint" ] || { kill "$es_injector" 2>/dev/null; fail "stale keymint marker kept without a keymint daemon"; }
[ -f "$OMK_RESTART_DIR/restart.injector" ] || { kill "$es_injector" 2>/dev/null; fail "engine starter dropped a pending injector restart"; }
[ -f "$OMK_RESTART_DIR/restart.all" ] || { kill "$es_injector" 2>/dev/null; fail "engine starter dropped restart.all while a daemon was alive"; }
kill "$es_injector" 2>/dev/null || true
wait "$es_injector" 2>/dev/null || true
ES_STUB_HOLD=1 sh "$ES_HOME/daemon" &
es_keymint=$!
printf '%s' "$es_keymint" > "$OMK_RESTART_DIR/keymint-daemon.pid"
es_markers
run_engine || { kill "$es_keymint" 2>/dev/null; fail "engine starter failed with a live keymint daemon"; }
[ -f "$OMK_RESTART_DIR/restart.keymint" ] || { kill "$es_keymint" 2>/dev/null; fail "engine starter dropped a pending keymint restart"; }
kill "$es_keymint" 2>/dev/null || true
wait "$es_keymint" 2>/dev/null || true
es_markers
run_engine || fail "engine starter failed with no live daemon"
for m in restart.keymint restart.injector restart.all; do
  [ ! -e "$OMK_RESTART_DIR/$m" ] || fail "stale $m kept with no live daemon"
done
# The pidfile belongs to the daemon. A start that finds no live owner must not
# delete it: an overlapping start could otherwise remove the pid a daemon just
# wrote. The stub daemons here exit at once and never touch the pidfiles.
printf '999999' > "$OMK_RESTART_DIR/keymint-daemon.pid"
printf '999998' > "$OMK_RESTART_DIR/injector-daemon.pid"
run_engine || fail "engine starter failed with stale pidfiles"
sleep 1
[ "$(cat "$OMK_RESTART_DIR/keymint-daemon.pid" 2>/dev/null)" = 999999 ] || fail "engine starter deleted the keymint daemon pidfile"
[ "$(cat "$OMK_RESTART_DIR/injector-daemon.pid" 2>/dev/null)" = 999998 ] || fail "engine starter deleted the injector daemon pidfile"
rm -f "$OMK_RESTART_DIR/keymint-daemon.pid" "$OMK_RESTART_DIR/injector-daemon.pid"
pass "migration reload survives early boot and engine start keeps markers for live daemons"

# StrongBox mask: V2 seeded it on; V3 turns it off once, then config.toml follows the switch
# before zygote (the system_server helper reads it at specialization), not only on the rite.
sbm() { _toml_get_main_key "$OMK_CONFIG" mask_strongbox_feature; }
mkdir -p "$KRINT_HOME"
_toml_set_main_key "$OMK_CONFIG" mask_strongbox_feature true || fail "could not seed the mask"
printf 1 > "$CONFIG_DIR/val/toggle_mask_strongbox.val" 2>/dev/null || { mkdir -p "$CONFIG_DIR/val"; printf 1 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"; }
rm -f "$SPECTER_DIR/.sbmask_v3_off"
run_early
[ "$(sbm)" = false ] || fail "V3 left the V2 StrongBox mask on in config.toml ($(sbm))"
[ "$(cat "$CONFIG_DIR/val/toggle_mask_strongbox.val")" = 0 ] || fail "V3 did not turn the mask switch off"
[ -f "$SPECTER_DIR/.sbmask_v3_off" ] || fail "the one-time V3 reset is not recorded"
printf 1 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"
run_early
[ "$(sbm)" = true ] || fail "an explicit owner choice after V3 was not applied before zygote"
SBX="$KRINT_HOME/system/etc/permissions/krintegrity-strongbox-mask.xml"
grep -q '<unavailable-feature name="android.hardware.strongbox_keystore" />' "$SBX" 2>/dev/null ||
  fail "mask on did not ship the PackageManager unavailable-feature XML"
[ "$(cat "$CONFIG_DIR/val/toggle_mask_strongbox.val")" = 1 ] || fail "the one-time reset ran twice"
printf 0 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"
run_early
[ "$(sbm)" = false ] || fail "turning the mask off in the WebUI did not reach config.toml"
[ ! -e "$KRINT_HOME/system" ] || fail "mask off left a system/ tree for the root manager to mount"
grep -c '^mask_strongbox_feature' "$OMK_CONFIG" | grep -qx 1 || fail "mask_strongbox_feature duplicated in config.toml"
rm -f "$OMK_RESTART_DIR/restart.keymint"
# The bundled payload must not act on the mask in system_server (V2 colour regression).
# Its two inlined [main] key matches end in `mov w20, wzr` instead of `cset w20, eq`.
for off in 208900 209000; do
  b=$(od -An -tx1 -j "$off" -N4 "$ROOT/zygisk/arm64-v8a.so" | tr -d ' \n')
  [ "$b" = f4031f2a ] || fail "zygisk payload acts on mask_strongbox_feature again (offset $off: $b)"
done
pass "StrongBox mask off once in V3, then both halves follow the switch before zygote"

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
