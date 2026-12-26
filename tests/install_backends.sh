#!/bin/sh
# Runs the installer's backend section and the uninstaller's backend section in a scratch folder,
# with a ui_print that writes to stdout as the root managers' own does.
#   sh tests/install_backends.sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL install backends: $*" >&2; exit 1; }

mkdir -p "$T/adb/modules/krintegrity" "$T/specter" "$T/pkg"
cp -a "$ROOT/krintegrity_backends" "$T/pkg/"
{
  cat <<SH
ui_print() { echo "\$1"; }
set_perm_recursive() { find "\$1" -type d -exec chmod "\$4" {} +; find "\$1" -type f -exec chmod "\$5" {} +; }
MODPATH="$T/pkg"; ABI_DIR=arm64-v8a; SPECTER_DIR="$T/specter"
TEESIM_DIR="$T/adb/teesim"; TEESIM_CONFIG="\$TEESIM_DIR/config.json"; TEESIM_KEYBOX="\$TEESIM_DIR/keybox.xml"
SH
  sed -n '/^MODULES_DIR=/,/^install_backend addon /p' "$ROOT/customize.sh" | sed "s#/data/adb#$T/adb#g"
} > "$T/run.sh"
grep -q '^install_backend addon ' "$T/run.sh" || fail "the backend section of customize.sh was not found"
sh "$T/run.sh" > "$T/log" || fail "the section stopped: $(tail -3 "$T/log")"

M="$T/adb/modules"
for f in teesim/daemon teesim/supervise.sh teesim/arm64-v8a/inject tricky_store/daemon tricky_store/inject; do
  [ -x "$M/$f" ] || fail "$f is missing or cannot be started"
done
[ -d "$M/teesim/x86_64" ] && fail "the engine of another ABI was left"
for f in teesim/config.json tricky_store/target.txt; do
  [ -s "$T/adb/$f" ] || fail "$f was not seeded"
done
grep -q 'TEESimulator engine staged' "$T/log" || fail "the manager's log does not say the engine was staged"

# A second install keeps what the user has.
echo mine > "$T/adb/tricky_store/target.txt"
sh "$T/run.sh" > /dev/null
[ "$(cat "$T/adb/tricky_store/target.txt")" = mine ] || fail "a reinstall replaced the user's targets"

# Uninstall takes the copies this module installed, never one the user installed on their own.
cp -a "$M/TA_utl" "$M/.TA_utl"
rm -f "$M/TA_utl/.krintegrity_owned"
echo 'MODEL=Example' > "$M/playintegrityfork/custom.pif.prop"
{
  echo "log_i() { :; }; MODDIR='$M/krintegrity'; SPECTER_DIR='$T/specter'"
  sed -n '/^for _be in /,/^done$/p' "$ROOT/uninstall.sh"
} > "$T/un.sh"
sh -e "$T/un.sh"
for m in tricky_store teesim playintegrityfork .TA_utl; do
  [ -e "$M/$m/remove" ] || fail "$m stays enabled after KRINTEGRITY is removed"
done
[ -e "$M/TA_utl/remove" ] && fail "a module KRINTEGRITY did not install was removed"
[ -s "$T/adb/teesim/config.json" ] && [ -s "$T/adb/tricky_store/target.txt" ] || fail "the user's data went with the modules"
grep -qx 'MODEL=Example' "$T/specter/pif/custom.pif.prop" || fail "the current PIF profile went with the module"
list() { tr -s ' \\\n' ' ' | sed 's/^ //; s/ $//'; }
[ "$(sed -n 's/^PIF_CFG_FILES="\(.*\)"$/\1/p' "$ROOT/customize.sh" | list)" = \
  "$(sed -n '/for _f in custom/,/; do/p' "$ROOT/uninstall.sh" | sed 's/.*for _f in//; s/; do//' | list)" ] ||
  fail "install and uninstall keep different PIF files"
echo "PASS install backends: both engines can be started and are configured, a reinstall keeps the user's data, uninstall takes only its own backends"
