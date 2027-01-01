#!/bin/sh
# KRINTEGRITY monolith smoke test — headless, no device, no network.
# Run from anywhere: sh tests/monolith_smoke.sh
# Checks the single vendored engine payload, the module manifest, and the
# install-time conflict-purge logic (lib/conflicts_purge.sh) against a fixture.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
fail=0
pass() { echo "  ✓ $1"; }
die()  { echo "  ✗ $1"; fail=1; }

echo "== KriKey (OMK) engine payload =="
test -x krintegrity_backends/omk/daemon            && pass "daemon executable"          || die "daemon missing/non-executable"
test -x krintegrity_backends/omk/daemon-injector   && pass "daemon-injector executable" || die "daemon-injector missing/non-executable"
test -f krintegrity_backends/omk/libs/arm64-v8a/keymint && pass "keymint (arm64) present" || die "keymint (arm64) missing"
test -f krintegrity_backends/omk/libs/arm64-v8a/inject  && pass "inject (arm64) present"  || die "inject (arm64) missing"
test -f zygisk/arm64-v8a.so && pass "unified OMK Zygisk present" || die "unified OMK Zygisk missing"
test -f libs/arm64-v8a/libomk_engineer.so && pass "engineer bridge present" || die "engineer bridge missing"
test ! -e krintegrity_backends/omk/libs/arm64-v8a/libomk_engineer.so \
  && pass "obsolete duplicate engineer bridge absent" \
  || die "obsolete duplicate engineer bridge remains"
grep -aq 'StrongBox direct feature-map mask enabled for system_server' zygisk/arm64-v8a.so \
  && pass "direct system_server feature-map path embedded" \
  || die "direct system_server feature-map path missing"
grep -aq 'StrongBox feature map updated without ART hooks' zygisk/arm64-v8a.so \
  && pass "ART-hook-free StrongBox confirmation embedded" \
  || die "ART-hook-free StrongBox confirmation missing"
! grep -aq 'StrongBox feature mask deferred on Android 17+' zygisk/arm64-v8a.so \
  && pass "obsolete Android 17 deferral removed" \
  || die "obsolete Android 17 deferral remains"
grep -aq -- '--webui-install-strongbox-keybox-file' krintegrity_backends/omk/libs/arm64-v8a/keymint \
  && grep -aq -- '--webui-remove-strongbox-keybox' krintegrity_backends/omk/libs/arm64-v8a/keymint \
  && pass "dedicated StrongBox keybox commands embedded" \
  || die "dedicated StrongBox keybox commands missing"
grep -aq 'dedicated StrongBox keybox requires an issuer chain' krintegrity_backends/omk/libs/arm64-v8a/keymint \
  && pass "self-signed StrongBox rejection embedded" \
  || die "self-signed StrongBox rejection missing"
test ! -e zygisk/armeabi-v7a.so && pass "unverified 32-bit Zygisk absent" || die "stale 32-bit Zygisk remains"

echo "== TEESimulator-RS alternative engine =="
for f in supervisor daemon classes.dex inject libTEESimulator.so libcertgen.so; do
  test -f "krintegrity_backends/tee/$f" && pass "TEE payload $f" || die "TEE payload missing: $f"
done
for f in LICENSE NOTICE SOURCE.md corresponding-source.patch upstream-module.prop sepolicy.rule; do
  test -f "krintegrity_backends/tee/$f" && pass "TEE attribution $f" || die "TEE attribution missing: $f"
done
grep -q '6d241e56d6e8146cd67ed4ac3dadc9c632969549' krintegrity_backends/tee/SOURCE.md \
  && pass "exact corresponding-source revision recorded" || die "corresponding-source revision missing"
test ! -e krintegrity_backends/tee/keybox.xml \
  && test ! -e krintegrity_backends/tee/target.txt \
  && pass "upstream demo keybox/target list not bundled" || die "upstream demo configuration was bundled"

echo "== module.prop sanity =="
mid=$(sed -n 's/^id=//p' module.prop | head -1)
[ "$mid" = "krintegrity" ] && pass "id=krintegrity" || die "id != krintegrity ($mid)"
vc=$(sed -n 's/^versionCode=//p' module.prop | head -1)
case "$vc" in ''|*[!0-9]*) die "versionCode not an integer ($vc)" ;; *) pass "versionCode integer ($vc)" ;; esac

echo "== conflict purge (lib/conflicts_purge.sh) =="
. "$ROOT/lib/conflicts_purge.sh"
ui_print() { :; }   # installer builtin stub

work=$(mktemp -d)
MODULES_DIR="$work/modules"
TEESIM_DIR="$work/data/teesim"
mkdir -p "$MODULES_DIR" "${MODULES_DIR}_update" "$TEESIM_DIR" "$work/data/tricky_store"
echo keep > "$work/data/tricky_store/keybox.xml"
mk() { mkdir -p "$MODULES_DIR/$1"; printf 'id=%s\nname=%s\n' "$1" "$2" > "$MODULES_DIR/$1/module.prop"; }
mk krintegrity "KRINTEGRITY"                       # owned — keep
mkdir -p "$MODULES_DIR/playintegrityfork"          # our stash — NO module.prop — keep
mk tricky_store "Tricky Store"                      # exact id
mk oh_my_keymint "Oh My Keymint"                    # exact id
mk somekeystore "My CustomMyKeymint rebuild"       # heuristic by display name
mk krizygisk "KriZygisk"                            # owner's own stack — keep
mk random_app "Just a normal module"               # unrelated — keep
mk tricky_launcher "Super Store"                    # cross-field decoy — MUST keep
mkdir -p "${MODULES_DIR}_update/tricky_store"       # staged OTA of a conflict

purge_conflicting_modules

for gone in tricky_store oh_my_keymint somekeystore; do
  [ ! -d "$MODULES_DIR/$gone" ] && pass "removed $gone" || die "did NOT remove $gone"
done
[ ! -d "${MODULES_DIR}_update/tricky_store" ] && pass "removed staged _update/tricky_store" || die "left staged _update/tricky_store"
[ ! -d "$TEESIM_DIR" ] && pass "cleaned foreign teesim trace" || die "left teesim trace"
for keep in krintegrity playintegrityfork krizygisk random_app tricky_launcher; do
  [ -d "$MODULES_DIR/$keep" ] && pass "kept $keep" || die "wrongly removed $keep"
done
[ -f "$work/data/tricky_store/keybox.xml" ] && pass "protected reused tricky_store data" || die "wiped reused tricky_store data"
rm -rf "$work"

echo
if [ "$fail" -eq 0 ]; then echo "ALL SMOKE TESTS PASSED"; exit 0; else echo "SMOKE TESTS FAILED"; exit 1; fi
