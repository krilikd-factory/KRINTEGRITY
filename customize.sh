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
  ui_print "   engines: KriKey · KriPIF"
  ui_print "   full attribution & licenses: CREDITS.md / LICENSES/"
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
    ui_print "- Legacy control-plane module disabled — KRINTEGRITY takes over"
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
# Monolith layout (v3.0.0) — the whole stack runs from INSIDE this one module.
# Nothing is installed as a separate module in the manager anymore:
#   · KriKey (OMK) -> the single keystore engine, vendored under
#       krintegrity_backends/omk, started by service.sh (daemon + daemon-injector,
#       keystore2 ptrace injection). Its data lives in $OMK_DIR; config.toml is
#       generated on-device. SELinux rules merged into this module's sepolicy.rule.
#   · KriPIF -> our own zygisk/<abi>.so (shipped at the module root) +
#       a config stash at modules/playintegrityfork that carries NO module.prop,
#       so the manager never lists it. The prebuilt PIF library hardcodes that
#       path for pif.json/custom.pif.*/classes.dex. PIF keeps the zygisk slot
#       (fingerprint); OMK needs no zygisk for STRONG.
#   · KriKey / KriKey / Tricky Addon -> dropped.
# Attestation props are owned by lib/props.sh, so PIF's prop/boot scripts are
# not shipped. keybox / injector / config live in $OMK_DIR, independent of the
# module dir, and survive a rollback.
# ======================================================================
MODULES_DIR=/data/adb/modules
BK="$MODPATH/krintegrity_backends"
TRICKY_DIR=/data/adb/tricky_store

# --- Fail BEFORE the destructive purge, never after ---------------------------
# The OMK engine ships arm64-v8a / x86_64 builds only, and its verification used
# to run AFTER the purge below — so an unsupported ABI (armeabi-v7a / x86) or a
# missing payload would abort only once the user's old keystore/PIF modules were
# already deleted, leaving no engine and no fallback. Gate it up front instead.
case "$ABI_DIR" in
  arm64-v8a|x86_64) ;;
  *) abort "! OMK ships arm64-v8a / x86_64 engine builds only (this device: $ABI_DIR)" ;;
esac
[ -f "$BK/omk/libs/$ABI_DIR/keymint" ] && [ -f "$BK/omk/libs/$ABI_DIR/inject" ] ||
  abort "! OMK engine payload missing for $ABI_DIR"

# --- Preserve an imported keybox across the purge ------------------------------
# The purge wipes $TEESIM_DIR (/data/adb/teesim), which may hold a keybox the user
# imported under a previous (TEESim-era) build. Migrate any pre-existing keybox
# into the KriKey engine path FIRST — only when OMK has none yet, so a newer one is
# never overwritten — and post-fs-data.sh's own "seed only if absent" guard keeps
# it. Without this the user's keybox is deleted and silently replaced by the
# bundled one, breaking DEVICE/STRONG until a manual re-import.
if [ ! -f "$OMK_KEYBOX" ]; then
  for _oldkb in "$TEESIM_KEYBOX" "$TARGET_FILE" "$BACKUP_FILE"; do
    [ -f "$_oldkb" ] || continue
    mkdir -p "$OMK_DIR" 2>/dev/null || true
    if cp "$_oldkb" "$OMK_KEYBOX" 2>/dev/null; then
      ui_print "- Imported keybox migrated to the KriKey engine"
      break
    fi
  done
  unset _oldkb
fi

# --- Purge conflicting modules and clean their foreign traces in /data/adb -----
# KRINTEGRITY is a true all-in-one. A second keystore/TEE/PIF module fighting over
# the same props, keybox or zygisk slot breaks attestation ("каши" из модулей их
# много). On install we remove every known conflicting module — exact ids PLUS a
# heuristic by id/display-name that catches renamed or unknown variants — and we
# wipe ONLY traces that are clearly foreign.
#
# NEVER touched, because KRINTEGRITY reuses them (wiping would destroy its own
# keybox/fingerprint/engine): $TRICKY_DIR (keybox.xml/target.txt/patch),
# /data/adb/pif.json + /data/adb/pif.prop (PIF config it inherits), $OMK_DIR and
# $OMK_RESTART_DIR (our vendored engine), $SPECTER_DIR (control config), the
# playintegrityfork stash, and the root managers (ksu/ap/magisk/zygisksu).

# The purge logic lives in lib/conflicts_purge.sh so it can be unit-tested
# headlessly (tests/monolith_smoke.sh). It needs MODULES_DIR (set above),
# TEESIM_DIR (from constants.sh via common.sh) and ui_print (installer builtin).
. "$MODPATH/lib/conflicts_purge.sh"
purge_conflicting_modules

# ---- KriKey (OMK) engine — the SINGLE vendored keystore engine ----------
# KriKey's Rust KeyMint v300 replacement: it GENERATES the whole
# attestation chain from the keybox and injects a forged RootOfTrust
# (device_boot_locked=true, verified_boot_state=Verified) for both TEE and
# StrongBox — the only path that yields MEETS_DEVICE / STRONG on an unlocked /
# Android 13+ RKP device. STRONG comes from the keystore2 ptrace injection done by
# the two daemons (daemon + daemon-injector), NOT from a zygisk companion, so the
# single module zygisk/ slot stays with KriPIF (fingerprint). The OMK
# config.toml is generated on-device by the keymint daemon; the keybox + injector
# are seeded into $OMK_DIR (keystore uid 1017) by post-fs-data.sh.
OMK_SRC="$BK/omk"
if [ -d "$OMK_SRC" ]; then
  # Keep only this device's ABI binaries.
  for _abi in arm64-v8a x86_64; do
    [ "$_abi" = "$ABI_DIR" ] || rm -rf "$OMK_SRC/libs/$_abi"
  done
  if [ ! -f "$OMK_SRC/libs/$ABI_DIR/keymint" ] || [ ! -f "$OMK_SRC/libs/$ABI_DIR/inject" ]; then
    abort "! OMK has no $ABI_DIR engine build (arm64-v8a 64-bit only)"
  fi
  chmod 0755 "$OMK_SRC/daemon" "$OMK_SRC/daemon-injector" \
    "$OMK_SRC/libs/$ABI_DIR/keymint" "$OMK_SRC/libs/$ABI_DIR/inject" 2>/dev/null || true
  # State dir for the daemons' restart protocol + hot-update symlink.
  mkdir -p "$OMK_RESTART_DIR"
  [ -e "$OMK_RESTART_DIR/omkdata" ] || ln -s "$OMK_DIR" "$OMK_RESTART_DIR/omkdata" 2>/dev/null || true
  rm -f "$OMK_RESTART_DIR/restart.keymint" "$OMK_RESTART_DIR/restart.injector" \
        "$OMK_RESTART_DIR/restart.all" 2>/dev/null || true
  # Keystore data dir; the bundled keybox/injector are seeded (and chowned to
  # keystore uid 1017) by post-fs-data.sh on every boot without clobbering a
  # keybox the user later imports.
  mkdir -p "$OMK_DIR" "$OMK_DIR/data" "$OMK_DIR/logs" 2>/dev/null || true
  ui_print "- KriKey engine vendored ($ABI_DIR); data in $OMK_DIR"
else
  abort "! OMK engine payload missing from package"
fi

# ---- KriPIF (zygisk .so hosted by THIS module) --------------------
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
  ui_print "- KriPIF config found — will be preserved"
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
  [ "$_pif_restored" = 1 ] && ui_print "  KriPIF custom fingerprint restored"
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

# The blanket 0644 above would strip the exec bit from the vendored OMK engine
# binaries and launchers under the module tree — restore it for exactly those.
for _ob in "$MODPATH/krintegrity_backends/omk/daemon" \
           "$MODPATH/krintegrity_backends/omk/daemon-injector" \
           "$MODPATH/krintegrity_backends/omk/libs/$ABI_DIR/keymint" \
           "$MODPATH/krintegrity_backends/omk/libs/$ABI_DIR/inject"; do
  [ -f "$_ob" ] && chmod 0755 "$_ob"
done
unset _ob
return 0
