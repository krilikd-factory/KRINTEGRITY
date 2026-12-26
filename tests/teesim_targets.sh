#!/bin/sh
# Writes TEESimulator's config.json through the real target list code and checks what
# survives a write.
#   sh tests/teesim_targets.sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL teesim targets: $*" >&2; exit 1; }

MODULES_BASE="$T/modules"; TEESIM_CONFIG="$T/config.json"
. "$ROOT/lib/teesim.sh"

config() { # <apps of default> <apps of the other profile>
  cat > "$TEESIM_CONFIG" <<JSON
{ "version": 1, "profiles": {
  "default": { "keybox": "keybox.xml", "mode": "patch", "patchLevel": { "system": "no" }, "apps": [$1] },
  "asb_gen": { "keybox": "keybox.xml", "mode": "generation", "apps": [$2] } } }
JSON
}
apps() { _teesim_read_apps "$TEESIM_CONFIG" "$1" | tr '\n' ' '; }
commit() { printf '%s\n' "$@" > "$T/list"; _teesim_commit_apps "$TEESIM_CONFIG" "$T/list"; }

check() {
  # What the caller does not manage passes through: other profiles, and the settings of default.
  config '"com.android.vending"' '"com.example.bank"'
  commit com.example.app 'com.android.vending!'
  [ "$(apps default)" = 'com.android.vending com.example.app ' ] || fail "$awk: default is written wrong: $(apps default)"
  [ "$(apps asb_gen)" = 'com.example.bank ' ] || fail "$awk: the other profile changed: $(apps asb_gen)"
  grep -q '"mode": "generation"' "$TEESIM_CONFIG" || fail "$awk: the other profile lost its mode"
  grep -q '"system": "no"' "$TEESIM_CONFIG" || fail "$awk: default lost its patch level"
}

# KernelSU runs boot scripts with BusyBox's awk, other callers bring the system's.
awk=awk; check
if command -v busybox >/dev/null 2>&1; then
  awk() { busybox awk "$@"; }
  awk="busybox awk"; check
fi

echo "PASS teesim targets: other profiles and the settings of default survive a write of the target list"
