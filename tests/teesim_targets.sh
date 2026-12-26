#!/bin/sh
# Writes TEESimulator's config.json through the real target list code and checks what
# survives a write, and that an app stays in exactly one profile whoever else edits the file.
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

  # The caller read its list while the bank was still in default; it was moved before the write.
  config '"com.android.vending"' '"com.example.bank"'
  commit com.android.vending com.example.bank com.example.app
  [ "$(apps default)" = 'com.android.vending com.example.app ' ] || fail "$awk: default got an app of another profile: $(apps default)"
  [ "$(apps asb_gen)" = 'com.example.bank ' ] || fail "$awk: the other profile changed: $(apps asb_gen)"

  # A file that already has the app in both is put right by the next write, also when default comes last.
  cat > "$TEESIM_CONFIG" <<'JSON'
{ "version": 1, "profiles": {
  "asb_gen": { "mode": "generation", "apps": ["com.example.bank", "uid:10123"] },
  "default": { "mode": "patch", "apps": ["com.android.vending", "com.example.bank", "uid:10123", "com.example.app@10"] } } }
JSON
  commit com.android.vending com.example.bank
  [ "$(apps default)" = 'com.android.vending com.example.app@10 ' ] || fail "$awk: the app is still in two profiles: $(apps default)"
  [ "$(apps asb_gen)" = 'com.example.bank uid:10123 ' ] || fail "$awk: the other profile changed: $(apps asb_gen)"
}

# KernelSU runs boot scripts with BusyBox's awk, other callers bring the system's.
awk=awk; check
if command -v busybox >/dev/null 2>&1; then
  awk() { busybox awk "$@"; }
  awk="busybox awk"; check
fi

echo "PASS teesim targets: an app stays in the one profile that holds it, everything else survives a write"
