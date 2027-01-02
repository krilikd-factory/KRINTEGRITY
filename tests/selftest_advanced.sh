#!/bin/sh
# Advanced self-test regressions. All device/app/keybox data is synthetic.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL selftest_advanced: $*" >&2; exit 1; }

# The three duplicate labels are hidden without removing the IDs used by app.js.
python3 - "$ROOT" <<'PY' || exit 1
from html.parser import HTMLParser
from pathlib import Path
import sys
root = Path(sys.argv[1])
class Rows(HTMLParser):
    def __init__(self):
        super().__init__()
        self.hidden = set()
        self.ids = set()
        self.divs = []
    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if "id" in a:
            self.ids.add(a["id"])
        if tag == "div":
            self.divs.append("hidden" in a or (self.divs[-1] if self.divs else False))
        key = a.get("data-i18n")
        if key in {"ov_engine", "en_engine_name", "dv_engine"} and self.divs and self.divs[-1]:
            self.hidden.add(key)
    def handle_endtag(self, tag):
        if tag == "div":
            self.divs.pop()
p = Rows()
p.feed((root / "webroot/index.html").read_text())
assert p.hidden == {"ov_engine", "en_engine_name", "dv_engine"}, p.hidden
assert {"ov-engine", "en-engine-current", "dv-engine"} <= p.ids, p.ids
js = (root / "webroot/app.js").read_text()
checks = ["engine_mode", "rkp_boot", "rkp_brand", "rkp_levels", "keybox_stability", "soter_payload", "hma_visibility", "prop_compact"]
for check in checks:
    assert js.count("st_" + check + ":") == 2, check + ": RU/EN label missing"
assert js.count('st_na: "') == 2, "st_na: RU/EN label missing"
for field in ["requested=", "active=", "pending=", "running="]:
    assert field in js, field + ": diagnostics field missing"
PY

export FIXTURE_DIR="$T"
export FIXTURE_KEYBOX="$T/keybox.xml"
export SPECTER_DIR="$T/state"
export CONFIG_DIR="$SPECTER_DIR/config"
export MODULES_BASE="$T/modules"
export KRINT_HOME="$MODULES_BASE/krintegrity"
export HMAOSS_BASE="$T/hma"
export HMAOSS_APP_CONFIG="$T/hma-app-config.json"
export SELFTEST_ROOT="$T/fw"
export SPECTER_SELFTEST="$T/selftest.json"
export PATH="$T/bin:$PATH"
MODULE="$T/module"
REPORT="$SPECTER_SELFTEST"
RAW_SERIAL=001122aabbcc
PACKAGE_TOKEN=com.example.sensitive

mkdir -p "$MODULE/features" "$MODULE/webroot/json" "$MODULE/webroot/common" \
  "$CONFIG_DIR/val" "$SPECTER_DIR/cache" "$KRINT_HOME" "$HMAOSS_BASE" "$T/bin"
cp "$ROOT/features/selftest.sh" "$MODULE/features/"
cp "$ROOT/module.prop" "$MODULE/"
cp -R "$ROOT/lib" "$ROOT/zygisk" "$MODULE/"
for producer in keystore_info.sh keybox_info.sh; do
  printf '#!/bin/sh\nexit 0\n' > "$MODULE/features/$producer"
done
printf '#!/bin/sh\nexit 0\n' > "$MODULE/webroot/common/device-info.sh"

# Keep every path local and prevent live network/device probing. Function overrides
# are appended after the normal library, exactly where the on-device script sees them.
cat >> "$MODULE/lib/common.sh" <<'EOF'
detect_keystore_manager() {
  KSM=omk
  KSM_FORMAT=toml
  KSM_CONFIG="$FIXTURE_DIR/omk.toml"
  KSM_KEYBOX="$FIXTURE_KEYBOX"
}
check_network() { return 1; }
download() { return 1; }
getprop() {
  case "$1" in
    ro.product.manufacturer) cat "$FIXTURE_DIR/manufacturer" 2>/dev/null ;;
    ro.build.version.security_patch|ro.vendor.build.security_patch) printf '%s\n' 2026-01-01 ;;
    ro.boot.verifiedbootstate) printf '%s\n' green ;;
    ro.boot.vbmeta.device_state) printf '%s\n' locked ;;
    ro.boot.flash.locked) printf '%s\n' 1 ;;
    *) return 1 ;;
  esac
}
# BusyBox ash may prefer its own pidof applet over a PATH executable. A function
# keeps this synthetic process probe identical across all shells under test.
pidof() {
  [ -f "$FIXTURE_DIR/soter-running" ] || return 1
  printf '%s\n' 4242
}
EOF

cat > "$T/bin/pm" <<'EOF'
#!/bin/sh
if [ "$1" = path ]; then
  [ -f "$FIXTURE_DIR/hma-installed" ]
  exit
fi
if [ "$1" = list ] && [ "$2" = features ]; then cat "$FIXTURE_DIR/pm-features" 2>/dev/null; exit 0; fi
exit 1
EOF
cat > "$T/bin/pidof" <<'EOF'
#!/bin/sh
[ -f "$FIXTURE_DIR/soter-running" ] || exit 1
printf '%s\n' 4242
EOF
printf '#!/bin/sh\n[ "$*" = --help ] || exit 9\ncat "$FIXTURE_DIR/resetprop-help" >&2\n' > "$T/bin/resetprop"
chmod +x "$T/bin/pm" "$T/bin/pidof" "$T/bin/resetprop"

cat > "$T/omk.toml" <<'EOF'
[main]
mask_strongbox_feature = false
EOF
cat > "$MODULE/webroot/json/info.json" <<'EOF'
{"security_patch":"2026-01-01","pif_model":"Fixture Pixel"}
EOF

write_engine() { # requested active pending running
  cat > "$MODULE/webroot/json/keystore_manager.json" <<EOF
{"id":"$2","name":"KriKey/CMK","format":"toml","requested":"$1","pending":$3,"running":$4}
EOF
}

write_keybox() { # vb brand distinct pinned sb_installed sb_validity sb_level
  cat > "$MODULE/webroot/json/keybox_info.json" <<EOF
{
  "installed":true,
  "aosp":false,
  "source":"Fixture",
  "source_version":"1",
  "revoked":false,
  "expired":false,
  "cert_validity":"valid",
  "strong_ready":true,
  "serial":"$RAW_SERIAL",
  "pinned":$4,
  "file_path":"$FIXTURE_KEYBOX",
  "rkp_brand":"$2",
  "rkp_vb_state":"$1",
  "rkp_distinct_intermediates":$3,
  "strongbox_override":{"installed":$5,"cert_validity":"$6","level":"$7"}
}
EOF
}

expect() { # check-id status [detail substring]
  python3 - "$REPORT" "$1" "$2" "${3:-}" "$RAW_SERIAL" "$PACKAGE_TOKEN" <<'PY' || exit 1
import collections, hashlib, json, os, sys
path, check_id, status, needle, raw_serial, package_token = sys.argv[1:]
raw = open(path, encoding="utf-8").read()
data = json.loads(raw)
assert data["ok"] is True, "incomplete report"
checks = data["checks"]
assert len({c["id"] for c in checks}) == len(checks), "duplicate check id"
found = [c for c in checks if c["id"] == check_id]
assert len(found) == 1, check_id + ": missing"
assert found[0]["status"] == status, (check_id, found[0], status)
assert needle in found[0]["detail"], (check_id, found[0]["detail"], needle)
counts = collections.Counter(c["status"] for c in checks)
for state in ("pass", "warn", "fail"):
    assert data["summary"][state] == counts[state], (state, data["summary"], counts)
assert raw_serial not in raw, "raw serial leaked"
assert package_token not in raw, "package inventory leaked"
keybox_path = os.environ["FIXTURE_KEYBOX"]
if os.path.exists(keybox_path):
    fingerprint = hashlib.sha256(open(keybox_path, "rb").read()).hexdigest()
    assert fingerprint not in raw, "keybox fingerprint leaked"
PY
}

run_selftest() {
  if ! $TEST_SHELL "$MODULE/features/selftest.sh" > "$T/last.out" 2> "$T/last.err"; then
    cat "$T/last.out" "$T/last.err" >&2
    fail "$TEST_SHELL: self-test exited nonzero"
  fi
}

reset_base() {
  printf '%s\n' fixture-one > "$FIXTURE_KEYBOX"
  printf '%s\n' OnePlus > "$T/manufacturer"
  printf '%s\n' 0 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"
  rm -f "$T/hma-installed" "$T/soter-running" "$HMAOSS_APP_CONFIG" "$SPECTER_DIR/cache/selftest_keybox.fingerprint"
  rm -rf "$HMAOSS_BASE"
  mkdir -p "$HMAOSS_BASE"
  write_engine omk omk false true
  write_keybox green OnePlus true true false unknown unknown
}

run_matrix() {
  reset_base
  echo '   -c,--compact      compact property area' > "$T/resetprop-help"; run_selftest; expect prop_compact pass
  echo '  -c, --rebuild' > "$T/resetprop-help"; run_selftest; expect prop_compact pass
  echo '   -n      set properties' > "$T/resetprop-help"; run_selftest; expect prop_compact warn 31.0
  echo 0 > "$CONFIG_DIR/val/toggle_prop_heal.val"; run_selftest; expect prop_compact na
  rm -f "$CONFIG_DIR/val/toggle_prop_heal.val"; reset_base

  # First run records a local baseline; the second proves an unchanged pinned keybox.
  run_selftest
  expect engine_mode pass "one active backend"
  expect rkp_boot pass green
  expect rkp_brand pass matches
  expect rkp_levels pass separate
  expect keybox_stability warn baseline
  expect soter_payload warn unknown
  expect hma_visibility warn unknown
  run_selftest
  expect keybox_stability pass unchanged

  # A pending engine, orange/foreign RKP donor, shared intermediate and keybox rotation
  # must remain visible together. HMA and SOTER still cannot receive app-scoped passes.
  mkdir -p "$HMAOSS_BASE/hide_my_applist_fixture"
  # Exercise the real app-private config location contract, not only /data/misc.
  printf '{"scope":{"%s":{}}}\n' "$PACKAGE_TOKEN" > "$HMAOSS_APP_CONFIG"
  touch "$T/hma-installed" "$T/soter-running"
  printf '%s\n' fixture-two > "$FIXTURE_KEYBOX"
  write_engine tee omk true true
  write_keybox orange Google false true false unknown unknown
  run_selftest
  expect engine_mode warn "full reboot"
  expect rkp_boot fail orange
  expect rkp_brand fail "does not match"
  expect rkp_levels fail "share one intermediate"
  expect keybox_stability fail changed
  expect soter_payload warn "app-scoped"
  expect hma_visibility warn "app-scoped"

  # Missing RKP/liveness fields stay unknown; an unchanged but unpinned keybox only warns.
  rm -f "$T/hma-installed" "$T/soter-running"
  write_engine omk omk false null
  write_keybox "" "" null false false unknown unknown
  run_selftest
  expect engine_mode warn "not exposed"
  expect rkp_boot warn "not exposed"
  expect rkp_brand warn "not exposed"
  expect rkp_levels warn unknown
  expect keybox_stability warn "pin is off"
  expect hma_visibility warn unknown

  write_engine omk omk false false
  run_selftest
  expect engine_mode fail "not running"

  # A valid independent StrongBox keybox mitigates a shared main-chain intermediate.
  write_engine omk omk false true
  write_keybox green OnePlus false true true valid strongbox
  run_selftest
  expect rkp_levels pass "independent valid SB override"

  # Presence of an invalid or wrong-level override is not accepted as a mitigation.
  write_keybox green OnePlus false true true expired tee
  run_selftest
  expect rkp_levels fail "not confirmed"

  # The owner-enabled mask is reported separately from its post-reboot apply state.
  printf '%s\n' 1 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"
  write_keybox green OnePlus false true false unknown unknown
  run_selftest
  expect rkp_levels pass "owner-enabled StrongBox mask"

  # Installed HMA with no config and a missing OMK payload have explicit bounded states.
  printf '%s\n' 0 > "$CONFIG_DIR/val/toggle_mask_strongbox.val"
  touch "$T/hma-installed"
  rm -f "$HMAOSS_BASE/hide_my_applist_fixture/config.json" "$HMAOSS_APP_CONFIG"
  mv "$MODULE/zygisk/arm64-v8a.so" "$T/payload.hold"
  run_selftest
  expect hma_visibility warn "config is missing"
  expect soter_payload fail "payload is missing"
  mv "$T/payload.hold" "$MODULE/zygisk/arm64-v8a.so"

  # StrongBox mask off: the feature has to be in PackageManager when the firmware
  # declares it. A phone that never had StrongBox gets a neutral "na" line.
  sb_dir="$SELFTEST_ROOT/vendor/etc/permissions"
  rm -rf "$SELFTEST_ROOT"; rm -f "$T/pm-features"; mkdir -p "$sb_dir"
  run_selftest
  expect sb_mask warn "could not be read"
  printf '%s\n' feature:android.hardware.nfc > "$T/pm-features"
  run_selftest
  expect sb_mask na "does not declare"
  echo '<permissions><feature name="android.hardware.strongbox_keystore" version="300" /></permissions>' > "$sb_dir/strongbox.xml"
  run_selftest
  expect sb_mask warn "full reboot"
  echo '<permissions><unavailable-feature name="android.hardware.strongbox_keystore" /></permissions>' > "$sb_dir/zz-hide.xml"
  run_selftest
  expect sb_mask warn "hidden by /vendor/etc/permissions/zz-hide.xml"
  printf '%s\n' feature:android.hardware.strongbox_keystore=300 > "$T/pm-features"
  run_selftest
  expect sb_mask pass "pm=1"

  # No readable active file means no stability claim and no fingerprint cache rewrite.
  mv "$FIXTURE_KEYBOX" "$T/keybox.hold"
  run_selftest
  expect keybox_stability warn unavailable
  mv "$T/keybox.hold" "$FIXTURE_KEYBOX"
}

n=0
for TEST_SHELL in sh dash mksh "busybox ash"; do
  command -v "${TEST_SHELL%% *}" >/dev/null 2>&1 || {
    [ -z "${CI:-}" ] || { [ "$TEST_SHELL" = sh ] || [ "$TEST_SHELL" = dash ] || fail "$TEST_SHELL is missing in CI"; }
    echo "SKIP selftest_advanced: $TEST_SHELL is unavailable"
    continue
  }
  export TEST_SHELL
  run_matrix
  n=$((n + 1))
  echo "PASS selftest_advanced: $TEST_SHELL"
done
[ "$n" -gt 0 ] || fail "no shell available"
echo "selftest_advanced: OK ($n shells)"
