#!/bin/sh
# setup_info.json must name the Zygisk implementation that is installed: KriZygisk has its own
# id, zygisksu is shared. Without any the entry is absent and the file is still written.
#   sh tests/stack_reader.sh      (needs mksh, as on the phone)
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL stack reader: $*" >&2; exit 1; }
M="$T/adb/modules"
mkdir -p "$M" "$T/m"; cp -R "$ROOT/lib" "$ROOT/features" "$T/m/"

zygisk() { # -> "name version state" of the zygisk entry, empty without one
  MODULES_BASE="$M" SPECTER_DIR="$T/spec" SPECTER_SETUP_INFO="$T/out.json" SPECTER_KEYBOX_INFO="$T/none" \
    mksh "$T/m/features/setup_info_shell.sh" >/dev/null 2>"$T/err" || fail "setup_info: $(cat "$T/err")"
  python3 - "$T/out.json" <<'PY'
import json, sys
for m in json.load(open(sys.argv[1], encoding="utf-8"))["modules"]:
    if m["id"] == "zygisk":
        print(m["name"], m["version"], m["rows"][0]["value"])
PY
}
mod() { mkdir -p "$M/$1"; printf 'id=%s\nname=%s\nversion=%s\n' "$1" "$2" "$3" > "$M/$1/module.prop"; }

[ "$(zygisk)" = "" ] || fail "an entry without Zygisk: $(zygisk)"
mod zygisksu "NeoZygisk" 2.0
[ "$(zygisk)" = "NeoZygisk 2.0 Enabled" ] || fail "shared id: $(zygisk)"
mod krizygisk "-KZ" V5
[ "$(zygisk)" = "KriZygisk V5 Enabled" ] || fail "KriZygisk: $(zygisk)"
: > "$M/krizygisk/disable"
[ "$(zygisk)" = "KriZygisk V5 Disabled" ] || fail "KriZygisk off: $(zygisk)"

for s in mksh "busybox sh" sh; do
  KS_ADB="$T/adb" KS_SYS="$T/sys" $s "$ROOT/lib/krilikd_stack.sh" | grep -qx 'krizygisk.state=disabled' || fail "reader under $s"
done
echo "PASS stack reader: KriZygisk, the shared id and no Zygisk at all are named correctly"
