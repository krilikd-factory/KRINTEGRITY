# shellcheck shell=sh
# shellcheck disable=SC2034
#
# KRINTEGRITY — unified installer
# Packaged by krilikd. Built on open-source upstreams (see CREDITS.md).
#
MODDIR="$MODPATH"

print_banner() {
  ui_print ""
  ui_print "   ═══════════════════════════════════════════"
  ui_print "         ███████"
  ui_print "       ███     ███"
  ui_print "      ██         ██"
  ui_print "     ██   █████   ██ ████████████████"
  ui_print "     ██   ██ ██   ██ ████████████████"
  ui_print "     ██   █████   ██      ██  ██  ██"
  ui_print "      ██         ██"
  ui_print "       ███     ███"
  ui_print "         ███████"
  ui_print "            K R I N T E G R I T Y"
  ui_print "              · the master key ·"
  ui_print "   ═══════════════════════════════════════════"
  ui_print "    🔑  Play Integrity · TEE attestation · root-hide"
  ui_print "    ✦   KRILIKD  FACTORY   ·   packaged by krilikd"
  ui_print "   ═══════════════════════════════════════════"
  ui_print ""
}

print_credits() {
  ui_print "  ── built on open source ──"
  ui_print "   engines: KriKey/CMK · TEESimulator-RS · KriPIF"
  ui_print "   full attribution & licenses: CREDITS.md / LICENSES/"
  ui_print ""
}

# Device language. The flashing environment often lacks /system/bin in PATH, so a
# bare `getprop` silently fails (→ empty → English) even on a Russian device; call
# it by absolute path too, and try several locale props, before the English fallback.
_kri_getprop() {
  getprop "$1" 2>/dev/null || /system/bin/getprop "$1" 2>/dev/null \
    || /system_ext/bin/getprop "$1" 2>/dev/null || true
}
# getprop-independent fallback: some KSU/Magisk installer shells have NO working
# getprop at all (bare AND absolute both return empty), so a Russian device fell
# through to English. persist.sys.locale is the user's OWN language choice; read it
# straight from the serialized persistent-property store (Android 12+). Guarded: a
# missing file, no `strings`, or a junk parse just yields empty, so the caller still
# ends at English — this can only ADD a correct detection, never break one.
_kri_persist_prop() {
  _pp=/data/property/persistent_properties
  [ -f "$_pp" ] || return 1
  strings -a "$_pp" 2>/dev/null | awk -v k="$1" 'f{print;exit} $0==k{f=1}'
}
# The user's ACTUAL language lives in the framework settings provider, not in any
# prop: on this ROM persist.sys.locale is empty and ro.product.locale is the global
# default (en-IN) even on a Russian device. `settings get system system_locales`
# returns the real per-user locale list (confirmed "ru-ID" on the owner's device).
# The installer runs as root with the framework up (flashed from the root manager),
# so the provider is reachable; `cmd settings` is tried when the `settings` wrapper
# is absent. A "null"/empty result just falls through to the prop chain below.
_kri_settings_locale() {
  _sl=$(settings get system system_locales 2>/dev/null || true)
  if [ -z "$_sl" ] || [ "$_sl" = null ]; then
    _sl=$(cmd settings get system system_locales 2>/dev/null || true)
  fi
  case "$_sl" in null|Null|NULL|"") return 1 ;; esac
  printf '%s' "$_sl" | cut -d, -f1
}
_kri_lang() {
  _l=$(_kri_settings_locale)
  [ -z "$_l" ] && _l=$(_kri_getprop persist.sys.locale)
  [ -z "$_l" ] && _l=$(_kri_getprop ro.product.locale)
  [ -z "$_l" ] && _l=$(_kri_getprop persist.sys.language)
  [ -z "$_l" ] && _l=$(_kri_getprop ro.product.locale.language)
  [ -z "$_l" ] && _l=$(_kri_persist_prop persist.sys.locale)
  [ -z "$_l" ] && _l=en
  _l=$(printf '%s' "$_l" | cut -d- -f1 | cut -d_ -f1 | tr 'A-Z' 'a-z')
  case "$_l" in [a-z][a-z]) printf '%s' "$_l" ;; *) printf 'en' ;; esac
}

# Localized, masonic next-steps scroll shown after a successful install.
print_next_steps() {
  case "$(_kri_lang)" in
    ru) _T="Готово — All-in-One установлен (один модуль)"
        _S1="Перезагрузите устройство"
        _S2="Откройте WebUI KRINTEGRITY в рут-менеджере"
        _S3="Нажмите «Освятить устройство» → DEVICE / STRONG"
        _S4="Первое освящение: одна авто-перезагрузка (~5 c)"
        _M="Печать Великого Архитектора верна" ;;
    uk) _T="Готово — All-in-One встановлено (один модуль)"
        _S1="Перезавантажте пристрій"
        _S2="Відкрийте WebUI KRINTEGRITY у рут-менеджері"
        _S3="Натисніть «Освятити пристрій» → DEVICE / STRONG"
        _S4="Перше освячення: одне авто-перезавантаження (~5 с)"
        _M="Печатка Великого Архітектора правдива" ;;
    de) _T="Fertig — All-in-One installiert (ein Modul)"
        _S1="Starte dein Gerät neu"
        _S2="Öffne die KRINTEGRITY-WebUI im Root-Manager"
        _S3="Tippe „Gerät weihen“ → DEVICE / STRONG"
        _S4="Erste Weihe: ein kurzer Auto-Neustart (~5s)"
        _M="Das Siegel des Großen Baumeisters ist wahr" ;;
    es) _T="Listo — All-in-One instalado (un módulo)"
        _S1="Reinicia tu dispositivo"
        _S2="Abre la WebUI de KRINTEGRITY en tu gestor root"
        _S3="Pulsa «Consagrar dispositivo» → DEVICE / STRONG"
        _S4="La primera consagración hace un reinicio auto (~5s)"
        _M="El Sello del Gran Arquitecto es verdadero" ;;
    fr) _T="Terminé — All-in-One installé (un module)"
        _S1="Redémarre ton appareil"
        _S2="Ouvre la WebUI KRINTEGRITY dans ton gestionnaire root"
        _S3="Touche « Consacrer l'appareil » → DEVICE / STRONG"
        _S4="Première consécration : un redémarrage auto (~5s)"
        _M="Le Sceau du Grand Architecte est vrai" ;;
    pt) _T="Pronto — All-in-One instalado (um módulo)"
        _S1="Reinicie o seu dispositivo"
        _S2="Abra a WebUI do KRINTEGRITY no gestor root"
        _S3="Toque em «Consagrar dispositivo» → DEVICE / STRONG"
        _S4="A primeira consagração faz um reinício auto (~5s)"
        _M="O Selo do Grande Arquiteto é verdadeiro" ;;
    it) _T="Fatto — All-in-One installato (un modulo)"
        _S1="Riavvia il dispositivo"
        _S2="Apri la WebUI di KRINTEGRITY nel gestore root"
        _S3="Tocca «Consacra dispositivo» → DEVICE / STRONG"
        _S4="La prima consacrazione fa un riavvio auto (~5s)"
        _M="Il Sigillo del Grande Architetto è vero" ;;
    zh) _T="完成 — 一体化模块已安装（单一模块）"
        _S1="重启你的设备"
        _S2="在 root 管理器中打开 KRINTEGRITY WebUI"
        _S3="点击「祝圣设备」→ DEVICE / STRONG"
        _S4="首次祝圣会自动重启一次（约 5 秒）"
        _M="伟大建筑师之印为真" ;;
    tr) _T="Tamam — All-in-One kuruldu (tek modül)"
        _S1="Cihazını yeniden başlat"
        _S2="Root yöneticisinde KRINTEGRITY WebUI'yi aç"
        _S3="«Cihazı kutsa» → DEVICE / STRONG"
        _S4="İlk kutsama bir kez otomatik yeniden başlatır (~5s)"
        _M="Ulu Mimar'ın Mührü gerçektir" ;;
    *)  _T="Done — the All-in-One stack is installed (one module)"
        _S1="Reboot your device"
        _S2="Open the KRINTEGRITY WebUI in your root manager"
        _S3="Tap \"Consecrate device\" → DEVICE / STRONG"
        _S4="First consecration runs one quick auto-reboot (~5s)"
        _M="The Seal of the Great Architect is true" ;;
  esac
  ui_print ""
  ui_print "   ═══════════════════════════════════════════════"
  ui_print "    ✨  $_T"
  ui_print ""
  ui_print "    1️⃣   $_S1"
  ui_print "    2️⃣   $_S2"
  ui_print "    3️⃣   $_S3"
  ui_print "    ⚡  $_S4"
  ui_print "   ═══════════════════════════════════════════════"
  ui_print "          ◈  «$_M»  ◈"
  ui_print "   ═══════════════════════════════════════════════"
  ui_print ""
  unset _T _S1 _S2 _S3 _S4 _M _l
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

# --- Package check, before anything on the phone is changed ---
[ -f "$MODPATH/lib/verify_files.sh" ] || abort "! The package is damaged: lib/verify_files.sh is missing"
. "$MODPATH/lib/verify_files.sh"
_vf_rc=0; verify_module_files "$MODPATH" || _vf_rc=$?
case "$_vf_rc" in
  0) ui_print "- Package files verified" ;;
  1) ui_print "! Damaged files:$(printf '%s' "$VERIFY_BAD" | cut -c1-300)"
     abort "! The package is damaged, download it again. Nothing was changed" ;;
  *) ui_print "- Package has no file list, the check is skipped" ;;
esac
rm -f "$MODPATH/files.sha256"
unset _vf_rc VERIFY_BAD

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

# Fresh install vs update/re-install. All control-plane state lives in
# $SPECTER_DIR, which a module UPDATE never wipes (the manager does not run the
# old uninstall.sh on an update) and which migrate_data_dir just carried across
# from any legacy store. Arm the one-time first-boot flag ONLY on a genuinely
# fresh install: on an update the device is already consecrated, so re-arming it
# would make the rite redo first-run-only work. Prior-state signals: any one-time marker or a saved WebUI setting.
_kri_fresh=1
for _kri_m in .consecrated .gms_firstclear_done .hw_reboot_done config/val; do
  [ -e "$SPECTER_DIR/$_kri_m" ] && { _kri_fresh=0; break; }
done
unset _kri_m
if [ "$_kri_fresh" = "1" ]; then
  touch "$SPECTER_DIR/.first_boot_pending"
  ui_print "  - Свежая установка: первое «Освятить» проведёт первичную настройку."
else
  rm -f "$SPECTER_DIR/.first_boot_pending" 2>/dev/null || true
  ui_print "  - Обновление: состояние сохранено; «Освятить» не трогает данные Google."
fi
unset _kri_fresh
mkdir -p "$MODPATH/webroot/json"
echo "{\"MODDIR\": \"$MODPATH\", \"SPECTER_DIR\": \"$SPECTER_DIR\"}" > "$MODPATH/webroot/json/module_paths.json"
cp "$MODPATH/module.prop" "$MODPATH/module.prop.bak"
cp "$MODPATH/config/conflicts.txt" "$SPECTER_DIR/config/conflicts.txt" 2>/dev/null || true
install_inotifyd "$MODPATH"
[ -f "$MODPATH/deps/classes.dex" ] && set_perm "$MODPATH/deps/classes.dex" 0 0 0644

# ======================================================================
# Monolith layout (v3.0.0) — the whole stack runs from INSIDE this one module.
# Nothing is installed as a separate module in the manager anymore:
#   · KriKey/CMK (OMK) -> the default KeyMint engine, vendored under
#       krintegrity_backends/omk, started by service.sh (daemon + daemon-injector,
#       keystore2 ptrace injection). Its data lives in $OMK_DIR; config.toml is
#       generated on-device. SELinux rules merged into this module's sepolicy.rule.
#   · Unified OMK Zygisk -> zygisk/arm64-v8a.so plus libs/arm64-v8a/
#       libomk_engineer.so. One payload handles the imported PIF profile, Soter,
#       EngineerMode and the system_server StrongBox feature mask. The legacy
#       KriPIF stash carries only validated source profiles and autopif tooling,
#       without module.prop or a second Zygisk library.
#   · KriKey / KriKey / Tricky Addon -> dropped.
# Attestation props are owned by lib/props.sh, so PIF's prop/boot scripts are
# not shipped. keybox / injector / config live in $OMK_DIR, independent of the
# module dir, and survive a rollback.
# ======================================================================
MODULES_DIR=/data/adb/modules
BK="$MODPATH/krintegrity_backends"
TRICKY_DIR=/data/adb/tricky_store

# --- Fail BEFORE the destructive purge, never after ---------------------------
# This package carries a verified arm64 OMK engine AND its unified Zygisk /
# engineer bridge. Gate the complete payload before the destructive purge: an
# engine-only install would leave StrongBox masking and PIF silently inactive.
[ "$ABI_DIR" = "arm64-v8a" ] ||
  abort "! This KRINTEGRITY build supports arm64-v8a only (this device: $ABI_DIR)"
[ -f "$BK/omk/libs/$ABI_DIR/keymint" ] && [ -f "$BK/omk/libs/$ABI_DIR/inject" ] ||
  abort "! OMK engine payload missing for $ABI_DIR"
for _tee_payload in supervisor daemon classes.dex inject libTEESimulator.so libcertgen.so; do
  [ -f "$BK/tee/$_tee_payload" ] || abort "! TEESimulator-RS payload missing: $_tee_payload"
done
unset _tee_payload
[ -f "$MODPATH/zygisk/$ABI_DIR.so" ] && [ -f "$MODPATH/libs/$ABI_DIR/libomk_engineer.so" ] ||
  abort "! Unified OMK Zygisk/engineer payload missing for $ABI_DIR"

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

# ---- KriKey/CMK (OMK) — default vendored KeyMint engine -------------------
# KriKey's Rust KeyMint v300 replacement: it GENERATES the whole
# attestation chain from the keybox and injects a forged RootOfTrust
# (device_boot_locked=true, verified_boot_state=Verified) for both TEE and
# StrongBox — the only path that yields MEETS_DEVICE / STRONG on an unlocked /
# Android 13+ RKP device. Keystore injection is done by the two daemons; the
# unified Zygisk payload separately owns PIF and the PackageManager StrongBox
# feature mask, keeping those two surfaces consistent. The OMK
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
  # The former state-first path inherited these labels from OMK's hot-update
  # installer. Bundled binaries need the same label explicitly, especially
  # keymint: daemon-injector only used to label inject.
  chcon u:object_r:system_file:s0 \
    "$OMK_SRC/libs/$ABI_DIR/keymint" "$OMK_SRC/libs/$ABI_DIR/inject" 2>/dev/null || true
  # State dir for the daemons' restart protocol + hot-update symlink.
  mkdir -p "$OMK_RESTART_DIR"
  # omkdata must be a SYMLINK to $OMK_DIR. A legacy oh_my_keymint install could
  # leave it as a REAL directory — stale shadow data the daemons would resolve
  # instead of the engine data dir. Move the stale dir aside (never delete
  # blindly) and relink; a symlink with the right target is left alone.
  if [ -L "$OMK_RESTART_DIR/omkdata" ]; then
    _od_tgt=$(readlink "$OMK_RESTART_DIR/omkdata" 2>/dev/null)
    if [ "$_od_tgt" != "$OMK_DIR" ]; then
      rm -f "$OMK_RESTART_DIR/omkdata" 2>/dev/null || true
      ln -s "$OMK_DIR" "$OMK_RESTART_DIR/omkdata" 2>/dev/null || true
    fi
    unset _od_tgt
  elif [ -d "$OMK_RESTART_DIR/omkdata" ]; then
    if mv "$OMK_RESTART_DIR/omkdata" "$OMK_RESTART_DIR/omkdata.legacy" 2>/dev/null; then
      ui_print "- Legacy omkdata dir moved to omkdata.legacy; relinked to engine data"
    fi
    ln -s "$OMK_DIR" "$OMK_RESTART_DIR/omkdata" 2>/dev/null || true
  else
    ln -s "$OMK_DIR" "$OMK_RESTART_DIR/omkdata" 2>/dev/null || true
  fi
  rm -f "$OMK_RESTART_DIR/restart.keymint" "$OMK_RESTART_DIR/restart.injector" \
        "$OMK_RESTART_DIR/restart.all" 2>/dev/null || true
  # Keystore data dir; the bundled keybox/injector are seeded (and chowned to
  # keystore uid 1017) by post-fs-data.sh on every boot without clobbering a
  # keybox the user later imports.
  mkdir -p "$OMK_DIR" "$OMK_DIR/data" "$OMK_DIR/logs" 2>/dev/null || true
  # One-time cleanup: older KRINTEGRITY wrote its patch stamp INTO keymint's own
  # $OMK_DIR/data/security_patch_defaults.toml with a [trust] schema the engine
  # cannot parse, so keymint could not restore the security-patch props in place
  # and deleted them -> two empty-leaf holes in system_prop. The stamp now lives in
  # krintegrity_patch_stamp.toml; drop ONLY that stale [trust] file so keymint owns
  # security_patch_defaults.toml again (it records/removes it itself per cycle).
  _stale_spd="$OMK_DIR/data/security_patch_defaults.toml"
  if [ -f "$_stale_spd" ] && grep -q '^\[trust\]' "$_stale_spd" 2>/dev/null; then
    rm -f "$_stale_spd" && ui_print "- Cleared stale patch snapshot (handed back to engine)"
  fi
  unset _stale_spd
  ui_print "- KriKey engine vendored ($ABI_DIR); keystore data staged"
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

print_next_steps
set_perm_recursive "$MODPATH" 0 0 0755 0644

# The blanket 0644 above would strip exec bits from vendored engine binaries
# and launchers under the module tree — restore them for exactly those files.
for _ob in "$MODPATH/krintegrity_backends/omk/daemon" \
           "$MODPATH/krintegrity_backends/omk/daemon-injector" \
           "$MODPATH/krintegrity_backends/omk/libs/$ABI_DIR/keymint" \
           "$MODPATH/krintegrity_backends/omk/libs/$ABI_DIR/inject" \
           "$MODPATH/krintegrity_backends/tee/daemon" \
           "$MODPATH/krintegrity_backends/tee/supervisor" \
           "$MODPATH/krintegrity_backends/tee/inject"; do
  if [ -f "$_ob" ]; then
    chmod 0755 "$_ob"
    case "$_ob" in
      */keymint|*/inject|*/supervisor) chcon u:object_r:system_file:s0 "$_ob" 2>/dev/null || true ;;
    esac
  fi
done
unset _ob
return 0
