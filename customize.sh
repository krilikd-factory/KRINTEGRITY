# shellcheck shell=sh
# shellcheck disable=SC2034
#
# KRINTEGRITY — unified installer
# Packaged by krilikd. Built on open-source upstreams (see CREDITS.md).
#
MODDIR="$MODPATH"

print_banner() {
  ui_print ""
  ui_print "  ╔═══════════════════════════════════════╗"
  ui_print "  ║        K R I N T E G R I T Y          ║"
  ui_print "  ║   play integrity · tee · root-hide    ║"
  ui_print "  ╚═══════════════════════════════════════╝"
  ui_print "          packaged by krilikd"
  ui_print ""
}

print_credits() {
  ui_print "  ── built on open source ──"
  ui_print "   · Specter            — dpejoh"
  ui_print "   · TrickyStoreOSS     — beakthoven"
  ui_print "   · TEESimulator       — JingMatrix & upstream"
  ui_print "   · PlayIntegrityFork  — osm0sis & chiteroman"
  ui_print "   full licenses: CREDITS.md / LICENSES/"
  ui_print ""
}

print_banner
print_credits

# --- Context checks ---
if [ "$BOOTMODE" != true ]; then
  abort "! Install from Magisk / KernelSU / APatch manager — recovery is not supported"
fi
ui_print "- Android SDK: $API   ARCH: $ARCH"
case "$ARCH" in
  arm64) ABI_DIR="arm64-v8a" ;;
  arm)   ABI_DIR="armeabi-v7a" ;;
  x64)   ABI_DIR="x86_64" ;;
  x86)   ABI_DIR="x86" ;;
  *)     abort "! Unsupported architecture: $ARCH" ;;
esac

# --- Specter control-plane setup ---
. "$MODPATH/lib/common.sh"

ui_print "- Detecting root solution..."
detect_root_solution
[ "$ROOT_TYPE" != "Unknown" ] && ui_print "  $ROOT_TYPE"

# Monolith: exactly one keystore engine is vendored-active; nothing to disable
# here (ksm_enforce_singleton is a no-op kept for historical call sites).
ksm_enforce_singleton >/dev/null 2>&1 || true

# --- Migrate from the standalone Specter control plane ------------------------
# KRINTEGRITY is the rebranded Specter and shares /data/adb/specter. A separate
# module with id "specter" would run a SECOND control plane over the very same
# data dir, daemons, locks and backends — they would race and corrupt state.
# Disable it so only KRINTEGRITY drives the stack. Do NOT schedule it for
# removal: its uninstall.sh does `rm -rf $CONFIG_DIR` and wipes the shared
# config we are inheriting. Neutralise that uninstall.sh too, so a later manual
# removal of the now-dead module cannot delete KRINTEGRITY's live settings.
for _legacy in specter; do
  [ "$_legacy" = krintegrity ] && continue           # never touch ourselves
  _lp="$MODULES_BASE/$_legacy"
  [ -f "$_lp/module.prop" ] || _lp="${MODULES_BASE}_update/$_legacy"
  [ -f "$_lp/module.prop" ] || continue
  [ "$_lp" = "$MODPATH" ] && continue
  # Only act if it looks like the Specter control plane (has its own pipeline).
  if [ -f "$_lp/action.sh" ] || [ -f "$_lp/service.sh" ]; then
    touch "$_lp/disable" 2>/dev/null || true
    if [ -f "$_lp/uninstall.sh" ]; then
      printf '#!/system/bin/sh\nexit 0\n' > "$_lp/uninstall.sh" 2>/dev/null || true
      chmod 0755 "$_lp/uninstall.sh" 2>/dev/null || true
    fi
    ui_print "- Legacy Specter module disabled — KRINTEGRITY takes over"
    ui_print "  (your settings are kept; remove the old module later if you like)"
  fi
done
unset _legacy _lp

# Move an existing store off the legacy /data/adb/specter name BEFORE we create
# the new data dir, so keybox/config/backup survive the upgrade and no "specter"
# folder is left behind in /data/adb.
. "$MODPATH/lib/migrate_data.sh" 2>/dev/null && migrate_data_dir 2>/dev/null || true

mkdir -p "$SPECTER_DIR" "$SPECTER_DIR/config" "$SPECTER_DIR/backup"
touch "$SPECTER_DIR/.first_boot_pending"
mkdir -p "$MODPATH/webroot/json"
echo "{\"MODDIR\": \"$MODPATH\", \"SPECTER_DIR\": \"$SPECTER_DIR\"}" > "$MODPATH/webroot/json/module_paths.json"
cp "$MODPATH/module.prop" "$MODPATH/module.prop.bak"
cp "$MODPATH/config/conflicts.txt" "$SPECTER_DIR/config/conflicts.txt" 2>/dev/null || true
install_inotifyd "$MODPATH"
[ -f "$MODPATH/deps/classes.dex" ] && set_perm "$MODPATH/deps/classes.dex" 0 0 0644

# ======================================================================
# Monolith layout — the whole stack runs from INSIDE this one module.
# Nothing is installed as a separate module in the manager anymore:
#   · PlayIntegrityFork -> our own zygisk/<abi>.so (shipped at the module
#       root) + a config stash at modules/playintegrityfork that carries NO
#       module.prop, so the manager never lists it. The prebuilt PIF library
#       hardcodes that path for pif.json/custom.pif.*/classes.dex.
#   · TrickyStoreOSS / TEESimulator -> vendored under krintegrity_backends/,
#       started by service.sh; exactly one engine runs (keystore_manager,
#       auto -> trickystore). Their SELinux rules are merged into this module's
#       sepolicy.rule.
#   · Tricky Addon -> dropped (KRINTEGRITY has its own WebUI).
# Attestation props are owned by lib/props.sh, so PIF's prop/boot scripts are
# not shipped. keybox / target / security_patch live in $TRICKY_DIR and the
# teesim data dir, independent of any module dir, and survive a rollback.
# ======================================================================
MODULES_DIR=/data/adb/modules
BK="$MODPATH/krintegrity_backends"
TRICKY_DIR=/data/adb/tricky_store

# --- Remove backend modules left by older KRINTEGRITY / standalone installs ---
# These are exactly the extra modules ("каша") the all-in-one gets rid of. Their
# DATA dirs ($TRICKY_DIR, $TEESIM_DIR, the PIF config) are left intact below.
for _old in tricky_store teesim TA_utl; do
  for _od in "$MODULES_DIR/$_old" "${MODULES_DIR}_update/$_old"; do
    if [ -d "$_od" ]; then
      rm -rf "$_od" 2>/dev/null && ui_print "- Removed old sibling module: $_old"
    fi
  done
done
unset _old _od

# ---- TrickyStoreOSS engine (vendored; runs from inside this module) ----------
TS_SRC="$BK/trickystore"
if [ -d "$TS_SRC" ]; then
  if [ -f "$TS_SRC/lib/$ABI_DIR/libinject.so" ]; then
    mv -f "$TS_SRC/lib/$ABI_DIR/libinject.so" "$TS_SRC/inject"
    chmod 0755 "$TS_SRC/inject"
  fi
  [ -f "$TS_SRC/daemon" ] && chmod 0755 "$TS_SRC/daemon"
  mkdir -p "$TRICKY_DIR"
  [ -f "$TRICKY_DIR/keybox.xml" ] || cp "$TS_SRC/keybox.xml" "$TRICKY_DIR/keybox.xml" 2>/dev/null || true
  [ -f "$TRICKY_DIR/target.txt" ] || cp "$TS_SRC/target.txt" "$TRICKY_DIR/target.txt" 2>/dev/null || true
  # Generate-mode (teeBroken): on an unlocked bootloader / Android 13+ RKP device
  # the engine must GENERATE the chain from the keybox, not leaf-patch the real
  # RKP chain — otherwise the true (unlocked) RootOfTrust leaks and DEVICE/STRONG
  # fail. Seed it here; service.sh (ksm_write_tee_status) keeps it in step with
  # the tee_broken config on every boot.
  [ -f "$TRICKY_DIR/tee_status" ] || printf 'teeBroken=true' > "$TRICKY_DIR/tee_status" 2>/dev/null || true
  ui_print "- TrickyStoreOSS engine vendored; data in $TRICKY_DIR (generate-mode on)"
fi

# ---- TEESimulator engine (vendored; alternative engine, selectable from WebUI) ---
# In-process reference-KeyMint-TA (jingmatrix/teesimulator), patched so
# getHardwareInfo reports a KeyMint version to keystore2 and CREATION_DATETIME
# is stamped at the keystore level like a real device. Its own keystore2
# interceptor (data in $TEESIM_DIR); mutually exclusive with trickystore.
TEESIM_SRC="$BK/teesim"
if [ -d "$TEESIM_SRC" ]; then
  # Keep only this device's ABI; the daemon looks in its own <abi>/.
  for _abi in arm64-v8a x86_64; do
    [ "$_abi" = "$ABI_DIR" ] || rm -rf "$TEESIM_SRC/$_abi"
  done
  if [ ! -d "$TEESIM_SRC/$ABI_DIR" ]; then
    ui_print "  ! TEESimulator has no $ABI_DIR build (64-bit only) — trickystore will be the engine"
    rm -rf "$TEESIM_SRC"
  else
    [ -f "$TEESIM_SRC/$ABI_DIR/inject" ]     && chmod 0755 "$TEESIM_SRC/$ABI_DIR/inject"
    [ -f "$TEESIM_SRC/$ABI_DIR/teesim-uds" ] && chmod 0755 "$TEESIM_SRC/$ABI_DIR/teesim-uds"
    for _s in stage.sh supervise.sh service.sh daemon late-load.sh hotinstall.sh uninstall.sh; do
      [ -f "$TEESIM_SRC/$_s" ] && chmod 0755 "$TEESIM_SRC/$_s"
    done
    # Seed the teesim data dir without clobbering an existing config/keybox.
    mkdir -p "$TEESIM_DIR"
    [ -f "$TEESIM_CONFIG" ] || cp "$TEESIM_SRC/config.default.json" "$TEESIM_CONFIG" 2>/dev/null || true
    [ -f "$TEESIM_KEYBOX" ] || cp "$TRICKY_DIR/keybox.xml" "$TEESIM_KEYBOX" 2>/dev/null || true
    ui_print "- TEESimulator engine vendored ($ABI_DIR); data in $TEESIM_DIR"
  fi
  unset _abi _s
fi

# ---- PlayIntegrityFork (zygisk .so hosted by THIS module) --------------------
# Our own zygisk/<abi>.so (shipped at the module root) is what loads. The stash
# below only holds the config + the autopif tooling features/pif.sh drives, and
# carries NO module.prop so the manager never shows it as a module. The user's
# fingerprint is preserved across this in-place reinstall; keybox/target/patch
# live outside the module dirs and survive on their own; the Specter control
# config lives in $SPECTER_DIR and is never wiped here.
PIF_DST="$MODULES_DIR/playintegrityfork"
PIF_STORE="$SPECTER_DIR/pif"                        # module-independent, persists
PIF_MIGRATE="/data/adb/.krintegrity_migrate/pif"   # drop written by the backup helper
PIF_HOLD="$SPECTER_DIR/backup/pif"
PIF_CFG_FILES="custom.pif.json custom.pif.prop custom.app_replace_list.txt pif.json autopif.json skipaddprop skipdelprop skipmatchdevice skippersistprop"

# 1) capture existing config BEFORE the stash is rebuilt.
#    priority (most current first): live stash/module > our store > migrate drop.
_pif_src=""
for _d in "$PIF_DST" "${PIF_DST}_update" "$PIF_STORE" "$PIF_MIGRATE"; do
  [ -d "$_d" ] || continue
  for _f in $PIF_CFG_FILES; do
    if [ -f "$_d/$_f" ]; then _pif_src="$_d"; break; fi
  done
  [ -n "$_pif_src" ] && break
done
if [ -n "$_pif_src" ]; then
  mkdir -p "$PIF_HOLD"
  for _f in $PIF_CFG_FILES; do
    [ -f "$_pif_src/$_f" ] && cp -af "$_pif_src/$_f" "$PIF_HOLD/$_f" 2>/dev/null
  done
  ui_print "- PIF config found — will be preserved"
fi

# 2) (re)build the invisible stash from the vendored PIF payload, minus the
#    module identity (module.prop), the zygisk lib (we host it ourselves) and
#    the prop/boot/installer scripts + PIF's own WebUI (all redundant here).
rm -rf "$PIF_DST"
mkdir -p "$PIF_DST"
cp -a "$BK/pif/." "$PIF_DST/"
rm -rf "$PIF_DST/module.prop" "$PIF_DST/zygisk" "$PIF_DST/post-fs-data.sh" \
       "$PIF_DST/service.sh" "$PIF_DST/action.sh" "$PIF_DST/customize.sh" \
       "$PIF_DST/webroot" "$PIF_DST/update-binary" "$PIF_DST/META-INF" \
       "$PIF_DST/uninstall.sh" "$PIF_DST/sepolicy.rule" 2>/dev/null || true
: > "$PIF_DST/.pif_stash"
rm -f "$PIF_DST/remove" "$PIF_DST/disable" 2>/dev/null || true

# 3) restore the captured config over the freshly staged default
if [ -d "$PIF_HOLD" ]; then
  _pif_restored=0
  for _f in $PIF_CFG_FILES; do
    if [ -f "$PIF_HOLD/$_f" ]; then
      cp -af "$PIF_HOLD/$_f" "$PIF_DST/$_f" 2>/dev/null && _pif_restored=1
    fi
  done
  [ "$_pif_restored" = 1 ] && ui_print "  PIF custom fingerprint restored"
fi

# 4) force spoofProvider=0 — KRINTEGRITY's engine owns keystore attestation, so
#    PIF must not install its own provider (spoofProvider=1 serves AOSP/software
#    attestation and overrides the engine's keybox chain → DEVICE/STRONG fail).
#    Fix the staged config in place; step 5 then persists the corrected copy.
for _pp in "$PIF_DST/custom.pif.prop" "$PIF_DST/pif.prop"; do
  [ -f "$_pp" ] || continue
  if grep -q '^spoofProvider=' "$_pp" 2>/dev/null; then
    sed -i 's/^spoofProvider=.*/spoofProvider=0/' "$_pp" 2>/dev/null || true
  else
    printf 'spoofProvider=0\n' >> "$_pp" 2>/dev/null || true
  fi
done
unset _pp

# 5) persist the active config where module churn cannot reach it
mkdir -p "$PIF_STORE"
for _f in $PIF_CFG_FILES; do
  [ -f "$PIF_DST/$_f" ] && cp -af "$PIF_DST/$_f" "$PIF_STORE/$_f" 2>/dev/null
done
set_perm_recursive "$PIF_DST" 0 0 0755 0644 2>/dev/null || true
unset _pif_src _pif_restored _d _f

ui_print ""
ui_print "- All-in-One stack installed (one module). Reboot to activate."
ui_print "  Control: open KRINTEGRITY WebUI (KSU/APatch) after reboot."
ui_print ""
set_perm_recursive "$MODPATH" 0 0 0755 0644

# The blanket 0644 above would strip the exec bit from the vendored engine
# binaries and launchers under the module tree — restore it for exactly those.
[ -f "$MODPATH/krintegrity_backends/trickystore/inject" ] && chmod 0755 "$MODPATH/krintegrity_backends/trickystore/inject"
[ -f "$MODPATH/krintegrity_backends/trickystore/daemon" ] && chmod 0755 "$MODPATH/krintegrity_backends/trickystore/daemon"
for _tb in "$MODPATH/krintegrity_backends/teesim/$ABI_DIR/inject" \
           "$MODPATH/krintegrity_backends/teesim/$ABI_DIR/teesim-uds"; do
  [ -f "$_tb" ] && chmod 0755 "$_tb"
done
for _ts in stage.sh supervise.sh service.sh daemon late-load.sh hotinstall.sh uninstall.sh; do
  [ -f "$MODPATH/krintegrity_backends/teesim/$_ts" ] && chmod 0755 "$MODPATH/krintegrity_backends/teesim/$_ts"
done
unset _tb _ts
return 0
