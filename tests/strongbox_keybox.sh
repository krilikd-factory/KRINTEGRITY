#!/bin/sh
# Headless StrongBox override management and WebUI telemetry regressions.
# Generated certificates are ephemeral fixtures and are never installed or shipped.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL strongbox_keybox: $*" >&2; exit 1; }
pass() { echo "PASS strongbox_keybox: $*"; }
command -v openssl >/dev/null 2>&1 || fail "openssl is required for ephemeral certificate fixtures"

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
export MODULE_ROOT="$T/module"
export SPECTER_KEYBOX_INFO="$T/keybox_info.json"
export KEYBOX_CATALOG_TTL=3600
export GOOGLE_REVOCATION_TTL=3600
mkdir -p "$CONFIG_DIR/val" "$OMK_DIR" "$OMK_HOME/libs/arm64-v8a" \
  "$MODULE_ROOT/webroot/json" "$SPECTER_DIR/cache" "$T/bin"
# Android executes these scripts with mksh. Mirror its supported substitution
# syntax on Debian/Ubuntu instead of letting host dash suppress WebUI refreshes.
ln -s "$(command -v bash)" "$T/bin/sh"
PATH="$T/bin:$PATH"
export PATH
printf omk > "$CONFIG_DIR/val/keystore_manager.val"
printf true > "$CONFIG_DIR/val/keybox_private.val"
printf 'PINNED-TEE-IDENTITY' > "$CONFIG_DIR/val/keybox_pin_serial.val"
printf '{"entries":{}}\n' > "$SPECTER_DIR/cache/google_revocation.json"

# These certificates exist only to exercise shell-side certificate parsing.
# TEE remains valid during the time-travel regression; StrongBox expires first.
openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
  -subj '/O=TEE/CN=TEE telemetry fixture' \
  -keyout "$T/tee-key.pem" -out "$T/tee-cert.pem" >/dev/null 2>&1
openssl req -x509 -newkey rsa:2048 -sha256 -days 2 -nodes \
  -subj '/O=StrongBox/CN=StrongBox telemetry fixture' \
  -keyout "$T/strongbox-key.pem" -out "$T/strongbox-cert.pem" >/dev/null 2>&1
cat > "$OMK_KEYBOX" <<EOF
<AndroidAttestation><CertificateChain><Certificate format="pem">
$(cat "$T/tee-cert.pem")
</Certificate></CertificateChain></AndroidAttestation>
EOF
cat > "$T/strongbox.xml" <<EOF
<!-- StrongBox test fixture; not a provisioning credential -->
<AndroidAttestation><CertificateChain><Certificate format="pem">
$(cat "$T/strongbox-cert.pem")
</Certificate></CertificateChain></AndroidAttestation>
EOF
cp "$OMK_KEYBOX" "$T/tee.xml"
tee_hash=$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')
pin_hash=$(sha256sum "$CONFIG_DIR/val/keybox_pin_serial.val" | awk '{print $1}')

# Native CLI stand-in: reject a TEE-labelled input, and otherwise emulate only
# the filesystem result of the already tested atomic native management calls.
cat > "$OMK_HOME/libs/arm64-v8a/keymint" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$CALL_LOG"
case "${1:-}" in
  --webui-install-strongbox-keybox-file)
    [ "$#" -eq 2 ] && [ -f "$2" ] || exit 2
    grep -q 'StrongBox test fixture' "$2" || exit 3
    cp "$2" "$OMK_DIR/keybox_strongbox.xml"
    ;;
  --webui-remove-strongbox-keybox)
    [ "$#" -eq 1 ] || exit 2
    rm -f "$OMK_DIR/keybox_strongbox.xml"
    ;;
  *) exit 2 ;;
esac
EOF
chmod +x "$OMK_HOME/libs/arm64-v8a/keymint"
export CALL_LOG="$T/native-calls.log"
: > "$CALL_LOG"

sh "$ROOT/features/strongbox_keybox.sh" import "$T/strongbox.xml" >/dev/null
[ -f "$OMK_DIR/keybox_strongbox.xml" ] || fail "successful import did not create the override"
grep -q -- '--webui-install-strongbox-keybox-file' "$CALL_LOG" || fail "import did not reach the native CLI"
[ "$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')" = "$tee_hash" ] || fail "import modified the TEE keybox"
[ "$(sha256sum "$CONFIG_DIR/val/keybox_pin_serial.val" | awk '{print $1}')" = "$pin_hash" ] || fail "import modified the TEE pin"
pass "dedicated import preserves the TEE keybox and pin"

python3 - "$SPECTER_KEYBOX_INFO" <<'PY' || fail "dedicated StrongBox telemetry is incomplete"
import json, sys
with open(sys.argv[1], encoding="utf-8") as stream:
    info = json.load(stream)
sb = info["strongbox_override"]
assert info["installed"] is True and info["cert_validity"] == "valid"
assert sb["installed"] is True and sb["cert_validity"] == "valid"
assert sb["level"] == "strongbox" and sb["expired"] is False, sb
assert sb["expires_at"] and sb["file_size"] > 0, sb
PY
pass "StrongBox validity, expiry and level are reported independently"

sb_hash=$(sha256sum "$OMK_DIR/keybox_strongbox.xml" | awk '{print $1}')
if sh "$ROOT/features/strongbox_keybox.sh" import "$T/tee.xml" >/dev/null 2>&1; then
  fail "TEE input was accepted as a dedicated StrongBox override"
fi
[ "$(sha256sum "$OMK_DIR/keybox_strongbox.xml" | awk '{print $1}')" = "$sb_hash" ] || fail "rejected import replaced the previous override"
[ "$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')" = "$tee_hash" ] || fail "rejected import modified TEE"
pass "native rejection preserves the previous StrongBox override"

calls_before=$(wc -l < "$CALL_LOG")
ln -s "$T/strongbox.xml" "$T/strongbox-link.xml"
if sh "$ROOT/features/strongbox_keybox.sh" import "$T/strongbox-link.xml" >/dev/null 2>&1; then
  fail "symlink import was accepted"
fi
if sh "$ROOT/features/strongbox_keybox.sh" import "$T/strongbox.xml" extra >/dev/null 2>&1; then
  fail "import accepted extra arguments"
fi
if sh "$ROOT/features/strongbox_keybox.sh" remove extra >/dev/null 2>&1; then
  fail "remove accepted extra arguments"
fi
[ "$(wc -l < "$CALL_LOG")" -eq "$calls_before" ] || fail "invalid arguments reached the native helper"
pass "symlinks and ambiguous arguments are rejected before native side effects"

first_mtime=$(stat -c %Y "$SPECTER_KEYBOX_INFO")
sleep 1
sh "$ROOT/features/keybox_info.sh" --if-needed >/dev/null
[ "$(stat -c %Y "$SPECTER_KEYBOX_INFO")" = "$first_mtime" ] || fail "fresh cache was needlessly rewritten"
sleep 1
touch "$OMK_DIR/keybox_strongbox.xml"
sh "$ROOT/features/keybox_info.sh" --if-needed >/dev/null
[ "$(stat -c %Y "$SPECTER_KEYBOX_INFO")" != "$first_mtime" ] || fail "StrongBox mtime did not invalidate the cache"
pass "cache freshness includes the dedicated StrongBox file"

# Advance only the clock used by certificate validation. TEE remains valid, while
# StrongBox expires without any file/mtime change; --if-needed must not reuse cache.
REAL_DATE=$(command -v date)
cat > "$T/bin/date" <<EOF
#!/bin/sh
if [ "\${1:-}" = "-u" ] && [ "\${2:-}" = "+%Y%m%d%H%M%S" ]; then
  exec "$REAL_DATE" -u -d '+3 days' +%Y%m%d%H%M%S
fi
exec "$REAL_DATE" "\$@"
EOF
chmod +x "$T/bin/date"
sleep 1
sh "$ROOT/features/keybox_info.sh" --if-needed >/dev/null
python3 - "$SPECTER_KEYBOX_INFO" <<'PY' || fail "expired StrongBox was reused from a fresh-mtime cache"
import json, sys
with open(sys.argv[1], encoding="utf-8") as stream:
    info = json.load(stream)
sb = info["strongbox_override"]
assert info["cert_validity"] == "valid", info["cert_validity"]
assert sb["installed"] is True and sb["cert_validity"] == "expired", sb
assert sb["expired"] is True, sb
PY
rm -f "$T/bin/date"
pass "StrongBox expiry invalidates cache even when file mtimes are unchanged"

sh "$ROOT/features/strongbox_keybox.sh" remove >/dev/null
[ ! -e "$OMK_DIR/keybox_strongbox.xml" ] || fail "remove left the override behind"
grep -q -- '--webui-remove-strongbox-keybox' "$CALL_LOG" || fail "remove did not reach the native CLI"
python3 - "$SPECTER_KEYBOX_INFO" <<'PY' || fail "override removal was not reflected in JSON"
import json, sys
with open(sys.argv[1], encoding="utf-8") as stream:
    info = json.load(stream)
sb = info["strongbox_override"]
assert info["installed"] is True and info["cert_validity"] == "valid"
assert sb == {"installed": False, "cert_validity": "unknown", "expires_at": None,
              "expired": False, "level": "unknown", "file_size": 0}
PY
[ "$(sha256sum "$OMK_KEYBOX" | awk '{print $1}')" = "$tee_hash" ] || fail "remove modified the TEE keybox"
[ "$(sha256sum "$CONFIG_DIR/val/keybox_pin_serial.val" | awk '{print $1}')" = "$pin_hash" ] || fail "remove modified the TEE pin"
pass "remove invalidates cached SB state without touching TEE"

echo "ALL STRONGBOX KEYBOX TESTS PASSED"
