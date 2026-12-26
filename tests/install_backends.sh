#!/bin/sh
# Runs the monolith installer's backend section and the uninstaller's teardown in a scratch
# folder, with a ui_print that writes to stdout as the root managers' own does.
#   sh tests/install_backends.sh
#
# The stack is a TRUE MONOLITH: the keystore engines are vendored INSIDE this module
# (krintegrity_backends/), not installed as sibling modules, and PlayIntegrityFork lives in a
# stash at modules/playintegrityfork that carries NO module.prop (so the manager never lists it).
# What the installer must get right: the vendored engine binaries survive the blanket 0644 as
# runnable, only this device's ABI is kept, the engine data dirs are seeded outside any module,
# the PIF stash is invisible, and a reinstall keeps the user's data. What the uninstaller must get
# right: the stash and the engine data dirs are taken down, but the CURRENT Play Integrity profile
# (which the user may have changed through the WebUI since the last install) is kept for the next
# install — not the stale install-time snapshot.
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL install backends: $*" >&2; exit 1; }

mkdir -p "$T/adb/modules/krintegrity" "$T/specter" "$T/pkg"
cp -a "$ROOT/krintegrity_backends" "$T/pkg/"

# The backend section hardcodes MODULES_DIR / TRICKY_DIR under /data/adb; rewrite those to the
# scratch tree. The teesim / specter paths normally come from lib/constants.sh — set them here.
{
  cat <<SH
ui_print() { echo "\$1"; }
set_perm_recursive() { find "\$1" -type d -exec chmod "\$4" {} +; find "\$1" -type f -exec chmod "\$5" {} +; }
MODPATH="$T/pkg"; ABI_DIR=arm64-v8a; SPECTER_DIR="$T/specter"; MODULES_BASE="$T/adb/modules"
TEESIM_DIR="$T/adb/teesim"; TEESIM_CONFIG="\$TEESIM_DIR/config.json"; TEESIM_KEYBOX="\$TEESIM_DIR/keybox.xml"
SH
  sed -n '/^MODULES_DIR=\/data\/adb\/modules/,/^unset _tb _ts/p' "$ROOT/customize.sh" | sed "s#/data/adb#$T/adb#g"
} > "$T/run.sh"
grep -q '^BK=' "$T/run.sh" || fail "the backend section of customize.sh was not found"
sh "$T/run.sh" > "$T/log" || fail "the section stopped: $(tail -3 "$T/log")"

PKG="$T/pkg/krintegrity_backends"; M="$T/adb/modules"

# 1) The vendored engines live inside the module and must be runnable after the blanket 0644.
for f in trickystore/inject trickystore/daemon teesim/arm64-v8a/inject teesim/arm64-v8a/teesim-uds; do
  [ -x "$PKG/$f" ] || fail "vendored engine $f is missing or cannot be started"
done
# 2) Only this device's ABI build is kept.
[ -d "$PKG/teesim/x86_64" ] && fail "the engine of another ABI was left"
# 3) The engine data dirs are seeded OUTSIDE any module, so a module rollback cannot take them.
[ -s "$T/adb/teesim/config.json" ] || fail "teesim config.json was not seeded"
[ -s "$T/adb/tricky_store/target.txt" ] || fail "tricky_store target.txt was not seeded"
# 4) PlayIntegrityFork is an INVISIBLE stash: present, but with no module identity and no own lib.
[ -f "$M/playintegrityfork/.pif_stash" ] || fail "the PIF stash was not built"
[ -e "$M/playintegrityfork/module.prop" ] && fail "the PIF stash has a module.prop — the manager would list it"
[ -e "$M/playintegrityfork/zygisk" ] && fail "the PIF stash kept its own zygisk lib (this module hosts it)"
# 5) No engine is installed as a sibling module.
for s in tricky_store teesim; do
  [ -d "$M/$s" ] && fail "engine $s was installed as a separate module (the monolith ships none)"
done
grep -q 'TEESimulator engine vendored' "$T/log" || fail "the manager's log does not say the engine was vendored"

# 6) A second install keeps what the user has.
echo mine > "$T/adb/tricky_store/target.txt"
sh "$T/run.sh" > /dev/null
[ "$(cat "$T/adb/tricky_store/target.txt")" = mine ] || fail "a reinstall replaced the user's targets"

# --- Uninstall -----------------------------------------------------------------------------
# The vendored engines go with modules/krintegrity itself; the teardown takes the stash and the
# engine data dirs. Simulate a profile the user changed through the WebUI AFTER install: the live
# stash holds the new value while $SPECTER_DIR/pif still holds the stale install-time snapshot.
printf 'MODEL=NewPhone\n' > "$M/playintegrityfork/custom.pif.prop"
printf 'MODEL=OldPhone\n' > "$T/specter/pif/custom.pif.prop"
{
  echo "log_i() { :; }; MODULES_BASE='$M'; SPECTER_DIR='$T/specter'"
  echo "TRICKY_DIR='$T/adb/tricky_store'; TEESIM_DIR='$T/adb/teesim'"
  sed -n '/^# --- Monolith teardown/,/^log_i "UNINSTALL" "Monolith/p' "$ROOT/uninstall.sh"
} > "$T/un.sh"
sh "$T/un.sh"
[ -e "$M/playintegrityfork" ] && fail "the PIF stash stayed after uninstall"
[ -e "$T/adb/tricky_store" ] && fail "the tricky_store data dir stayed after uninstall"
[ -e "$T/adb/teesim" ] && fail "the teesim data dir stayed after uninstall"
[ "$(cat "$T/specter/pif/custom.pif.prop")" = MODEL=NewPhone ] ||
  fail "uninstall kept the install-time PIF profile, not the current one: $(cat "$T/specter/pif/custom.pif.prop")"

# 7) Install and uninstall must keep the SAME set of PIF files.
words() { tr ' \t\\\n' '\n\n\n\n' | sed '/^$/d' | sort -u | tr '\n' ' '; }
ins="$(grep -m1 '^PIF_CFG_FILES=' "$ROOT/customize.sh" | sed -e 's/^PIF_CFG_FILES=//' -e 's/"//g' | words)"
uns="$(sed -n '/for _f in custom\.pif\.json/,/; do/p' "$ROOT/uninstall.sh" | sed -e 's/.*for _f in //' -e 's/; do//' | words)"
[ -n "$ins" ] && [ "$ins" = "$uns" ] || fail "install ($ins) and uninstall ($uns) keep different PIF files"

echo "PASS install backends: engines vendored & runnable, PIF is an invisible stash, reinstall keeps user data, uninstall keeps the current PIF profile"
