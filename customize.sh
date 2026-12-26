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
  ui_print "   · Tricky Addon       — KOWX712"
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

# Enforce a single keystore manager (disable competing tricky_store/teesim)
if command -v ksm_enforce_singleton >/dev/null 2>&1; then
  ksm_enforce_singleton | while IFS= read -r _ksm_id; do
    [ -n "$_ksm_id" ] && ui_print "  disabled $_ksm_id (keystore conflict)"
  done
fi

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

mkdir -p "$SPECTER_DIR" "$SPECTER_DIR/config" "$SPECTER_DIR/backup"
touch "$SPECTER_DIR/.first_boot_pending"
mkdir -p "$MODPATH/webroot/json"
echo "{\"MODDIR\": \"$MODPATH\", \"SPECTER_DIR\": \"$SPECTER_DIR\"}" > "$MODPATH/webroot/json/module_paths.json"
cp "$MODPATH/module.prop" "$MODPATH/module.prop.bak"
cp "$MODPATH/config/conflicts.txt" "$SPECTER_DIR/config/conflicts.txt" 2>/dev/null || true
install_inotifyd "$MODPATH"
[ -f "$MODPATH/deps/classes.dex" ] && set_perm "$MODPATH/deps/classes.dex" 0 0 0644

# ======================================================================
# Bundled backends -> /data/adb/modules (installed in place, no network)
# ======================================================================
MODULES_DIR=/data/adb/modules
BK="$MODPATH/krintegrity_backends"
TRICKY_DIR=/data/adb/tricky_store

# Prints to the manager's log and returns only a status: ui_print writes to stdout there, so a
# path returned through $( ) came back with the log line in front of it and no longer existed.
install_backend() {  # <src_subdir> <dest_id> <label>
  _src="$BK/$1"; _dst="$MODULES_DIR/$2"
  [ -d "$_src" ] || { ui_print "! backend $1 missing, skipped"; return 1; }
  ui_print "- Installing $3 -> modules/$2"
  rm -rf "$_dst"; mkdir -p "$_dst"
  cp -a "$_src/." "$_dst/"
  rm -f "$_dst/remove" "$_dst/disable"
  set_perm_recursive "$_dst" 0 0 0755 0644
  # Tells uninstall.sh which of these modules this one brought in.
  : > "$_dst/.krintegrity_owned"
  return 0
}

# ---- TrickyStoreOSS (keystore / TEE attestation daemon) ----
TS_DST="$MODULES_DIR/tricky_store"
if install_backend trickystore tricky_store "TrickyStoreOSS (beakthoven)"; then
  if [ -f "$TS_DST/lib/$ABI_DIR/libinject.so" ]; then
    mv -f "$TS_DST/lib/$ABI_DIR/libinject.so" "$TS_DST/inject"
    chmod 0755 "$TS_DST/inject"
  fi
  [ -f "$TS_DST/daemon" ] && chmod 0755 "$TS_DST/daemon"
  mkdir -p "$TRICKY_DIR"
  [ -f "$TRICKY_DIR/keybox.xml" ] || cp "$TS_DST/keybox.xml" "$TRICKY_DIR/keybox.xml" 2>/dev/null || true
  [ -f "$TRICKY_DIR/target.txt" ] || cp "$TS_DST/target.txt" "$TRICKY_DIR/target.txt" 2>/dev/null || true
  ui_print "  keybox + target scope staged in $TRICKY_DIR"
fi

# ---- TEESimulator (JingMatrix) — software-TEE keystore engine --------------
# New in-process reference-KeyMint-TA architecture (jingmatrix/teesimulator),
# patched so getHardwareInfo reports a KeyMint version to keystore2 and the
# CREATION_DATETIME tag is stamped at the KEYSTORE level like a real device.
# It is its OWN keystore2 interceptor (data in $TEESIM_DIR, config.json),
# mutually exclusive with tricky_store — only one may hook keystore2 at a time
# (resolved below by ksm_enforce_singleton; default auto prefers teesim).
TEESIM_DST="$MODULES_DIR/teesim"
if install_backend teesim teesim "TEESimulator (JingMatrix, patched)"; then
  # Keep only this device's ABI; the daemon looks in $MODDIR/<abi>/.
  for _abi in arm64-v8a x86_64; do
    [ "$_abi" = "$ABI_DIR" ] || rm -rf "$TEESIM_DST/$_abi"
  done
  if [ ! -d "$TEESIM_DST/$ABI_DIR" ]; then
    ui_print "  ! TEESimulator has no $ABI_DIR build (64-bit arm64/x86_64 only) — removing"
    rm -rf "$TEESIM_DST"
  else
    [ -f "$TEESIM_DST/$ABI_DIR/inject" ]     && chmod 0755 "$TEESIM_DST/$ABI_DIR/inject"
    [ -f "$TEESIM_DST/$ABI_DIR/teesim-uds" ] && chmod 0755 "$TEESIM_DST/$ABI_DIR/teesim-uds"
    for _s in stage.sh supervise.sh service.sh daemon late-load.sh hotinstall.sh uninstall.sh; do
      [ -f "$TEESIM_DST/$_s" ] && chmod 0755 "$TEESIM_DST/$_s"
    done
    # Seed the teesim data dir without clobbering an existing config/keybox.
    mkdir -p "$TEESIM_DIR"
    [ -f "$TEESIM_CONFIG" ] || cp "$TEESIM_DST/config.default.json" "$TEESIM_CONFIG" 2>/dev/null || true
    [ -f "$TEESIM_KEYBOX" ] || cp "$TRICKY_DIR/keybox.xml" "$TEESIM_KEYBOX" 2>/dev/null || true
    ui_print "  TEESimulator engine staged ($ABI_DIR); data in $TEESIM_DIR"
  fi
  unset _abi _s
fi

# One keystore hook at a time: now that both engines are staged and enabled,
# pick the active one (keystore_manager; auto -> teesim) and disable the other.
if command -v ksm_enforce_singleton >/dev/null 2>&1; then
  ksm_enforce_singleton | while IFS= read -r _ksm_id; do
    [ -n "$_ksm_id" ] && ui_print "  engine singleton: disabled $_ksm_id"
  done
fi

# ---- PlayIntegrityFork (fingerprint / basic+device verdict) ----
# True all-in-one: preserve the user's PIF fingerprint across this in-place
# reinstall so the standalone PIF module — and the other three — can be
# removed with nothing lost. keybox / target / security_patch already live
# outside the module dirs (in $TRICKY_DIR) and survive on their own; the
# Specter control config lives in $SPECTER_DIR and is never wiped here.
PIF_DST="$MODULES_DIR/playintegrityfork"
PIF_STORE="$SPECTER_DIR/pif"                        # module-independent, persists
PIF_MIGRATE="/data/adb/.krintegrity_migrate/pif"   # drop written by the backup helper
PIF_HOLD="$SPECTER_DIR/backup/pif"
PIF_CFG_FILES="custom.pif.json custom.pif.prop custom.app_replace_list.txt pif.json autopif.json skipaddprop skipdelprop skipmatchdevice skippersistprop"

# 1) capture existing config BEFORE the backend is wiped & reinstalled.
#    priority (most current first): live module dir > our store > migrate drop.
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

install_backend pif playintegrityfork "PlayIntegrityFork (osm0sis & chiteroman)" || true

# 2) restore the captured config over the freshly staged default
if [ -d "$PIF_HOLD" ] && [ -d "$PIF_DST" ]; then
  _pif_restored=0
  for _f in $PIF_CFG_FILES; do
    if [ -f "$PIF_HOLD/$_f" ]; then
      cp -af "$PIF_HOLD/$_f" "$PIF_DST/$_f" 2>/dev/null && _pif_restored=1
    fi
  done
  [ "$_pif_restored" = 1 ] && ui_print "  PIF custom fingerprint restored"
fi

# 3) persist the active config where module churn cannot reach it
if [ -d "$PIF_DST" ]; then
  mkdir -p "$PIF_STORE"
  for _f in $PIF_CFG_FILES; do
    [ -f "$PIF_DST/$_f" ] && cp -af "$PIF_DST/$_f" "$PIF_STORE/$_f" 2>/dev/null
  done
  set_perm_recursive "$PIF_DST" 0 0 0755 0644 2>/dev/null || true
fi
unset _pif_src _pif_restored _d _f

# ---- Tricky Addon (target.txt WebUI) ----
install_backend addon TA_utl "Tricky Addon (KOWX712)" || true

ui_print ""
ui_print "- Stack installed. Reboot to activate."
ui_print "  Control: open KRINTEGRITY WebUI (KSU/APatch) after reboot."
ui_print ""
set_perm_recursive "$MODPATH" 0 0 0755 0644
return 0
