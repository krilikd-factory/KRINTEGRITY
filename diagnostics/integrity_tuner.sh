#!/system/bin/sh
# integrity_tuner.sh — KRINTEGRITY on-device attestation sweep-solver.
#
# Rotates KRINTEGRITY settings and, after each change, reads the REAL verdict from checker
# apps, recording every combination so you see what actually passes. Two checkers are driven:
#   * Play Integrity  — gr.nikolasspyr.integritycheck  -> BASIC / DEVICE / STRONG
#   * Key Attestation — io.github.vvb2060.keyattestation -> bootloader state + root-cert type +
#                       security level (TEE/StrongBox) + optional device-ID attestation
#
# SWEEP DIMENSIONS
#   engine   : teesim <-> trickystore          (REBOOT between engines — see --solve)
#   tee      : trickystore generate-mode (teeBroken on/off). DEFAULT on — the lever that
#              REPLACES the real RKP chain with the keybox (MEETS_DEVICE / STRONG on unlocked).
#              Add --sweep-tee to also try off; --tee on|off to pin. (no reboot; trickystore only)
#   provider : PIF spoofProvider (0/1). DEFAULT 0 — keep PIF out of the keystore path so the
#              engine's chain wins. Add --sweep-provider to also try 1; --provider 0|1 to pin. (no reboot)
#   keybox   : current + each .xml in --keybox-dir   (no reboot; applied live + GMS refresh)
#   pif      : Pixel fingerprint pool / live roster   (no reboot)
#   patch    : security_patch date / device_default   (no reboot)
#
# The DEFAULT combo (teeBroken on + spoofProvider 0 + current keybox/pif/patch) is tried FIRST —
# it is the proven-good setup, so a healthy device usually goes green on combo #1.
#
# MODES
#   plain  (default)  : sweeps tee x provider x keybox x pif x patch on the CURRENT engine. No reboots.
#   --solve           : ALSO sweeps engines. Reboot-persistent: it applies a combo, and when it
#                       must change engine it reboots, you type the decryption password, and it
#                       RESUMES BY ITSELF after boot (a boot hook re-launches it). It keeps going
#                       until Play Integrity shows 3 green checks (BASIC+DEVICE+STRONG = Pass),
#                       or every combination is exhausted. A boot-watchdog auto-reverts the engine
#                       if an engine switch ever fails to boot, so you are never stuck in a loop.
#   --check-keyboxes  : tests EACH keybox for a Google SERVER-SIDE block on the current engine, no
#                       reboots. Per keybox: import -> fresh re-attestation -> ONE live PI check ->
#                       verdict. Flags a keybox that is LOCALLY good ("STRONG-ready", not on the
#                       public revocation list) yet Google returns DEVICE=Fail: that is a server-side
#                       block (Google rejects it live though it is absent from the published CRL).
#                       Answers "which of my keyboxes does Google actually accept right now".
#
# IMPORTANT: KRINTEGRITY's own "verdict: STRONG" / strong_ready is only a LOCAL pre-check
# (keybox valid, not revoked, not expired). The ground truth is the checker app's verdict,
# produced by Google Play Services / Keystore after a fresh attestation. This script trusts
# the apps, never the local pre-check.
#
# HONEST LIMITS
#   * STRONG needs a valid HARDWARE keybox. If none of your keyboxes can produce STRONG on this
#     device, no combination will — the solver then reports the best it reached.
#   * Device-ID key attestation (CANNOT_ATTEST_IDS, internal Keystore -66) needs hardware keys
#     genuinely bound to THIS device's IDs. An injected/leaked keybox (KriKey/teesim) cannot
#     produce those, and ID attestation is often mutually exclusive with "PI STRONG via spoof".
#     The sweep records it truthfully per combo; it does not promise to make it pass.
#
# WHERE TO RUN: on the phone itself, as root (it re-execs through su if needed). Any of:
#   - KernelSU/Magisk terminal: sh /sdcard/integrity_tuner.sh --solve
#   - Termux:                   su -c 'sh /sdcard/integrity_tuner.sh --solve'
#   - adb from a PC:            adb shell   then   su -c 'sh /sdcard/integrity_tuner.sh --solve'
# Use an ABSOLUTE path in --solve (it copies itself to a durable spot so it can resume on boot).
#
# REQUIREMENTS: root; KRINTEGRITY installed; the Play Integrity checker installed (Key Attestation
# checker optional); network; the screen ON and UNLOCKED while it drives the UI. Uses only
# Android's own tools (uiautomator, input, am, pm, screencap, grep, sed, od, dd) — no python, no PC.
#
# SAFETY: it only changes KRINTEGRITY settings you could change by hand in its WebUI and runs the
# module's own feature scripts; in --solve it also switches the keystore engine (a supported,
# reboot-to-apply operation) and reboots. It never writes device serials/IMEI/accounts anywhere.
# To ABORT a --solve run completely:  sh /sdcard/integrity_tuner.sh --abort
#   (or:  rm -rf /data/adb/krintegrity_sweep
#         rm -f /data/adb/service.d/krintegrity_sweep_resume.sh \
#               /data/adb/post-fs-data.d/krintegrity_sweep_guard.sh )
#
# Results: /sdcard/krintegrity_tuner/results-<date>.csv  and  .../tuner-<date>.log
#          (durable solver state + logs: /data/adb/krintegrity_sweep/)

set -u

# ---------------------------------------------------------------------------------------------
# re-exec as root if needed
# ---------------------------------------------------------------------------------------------
if [ "$(id -u 2>/dev/null)" != "0" ]; then
    echo "[i] Требуется root — пробую su…" >&2
    if command -v su >/dev/null 2>&1; then
        exec su -c "sh $0 $*"
    fi
    echo "[x] Запусти как root:  su -c 'sh $0 <опции>'" >&2
    exit 1
fi

# ---------------------------------------------------------------------------------------------
# constants
# ---------------------------------------------------------------------------------------------
MOD="/data/adb/modules/krintegrity"
CFG="$MOD/webroot/common/cfg.sh"
# Data dir: v2.2.16+ uses /data/adb/krintegrity; older installs still have
# /data/adb/specter. Auto-detect so the tuner works before and after the upgrade.
SPECTER="/data/adb/krintegrity"; [ -d "$SPECTER" ] || { [ -d /data/adb/specter ] && SPECTER="/data/adb/specter"; }
KM_VAL="$SPECTER/config/val/keystore_manager.val"
TS_SECPAT="/data/adb/tricky_store/security_patch.txt"
TS_KEYBOX="/data/adb/tricky_store/keybox.xml"
TS_TEE_STATUS="/data/adb/tricky_store/tee_status"
# PIF prop config files (Fork .prop format) where spoofProvider lives. Discovered
# at runtime; empty if none present (set -u safe).
PIF_PROP_FILES="$(ls /data/adb/modules/playintegrityfork/custom.pif.prop /data/adb/modules/playintegrityfix/custom.pif.prop /data/adb/pif.prop 2>/dev/null)"

PI_PKG="gr.nikolasspyr.integritycheck"
PI_ACT="$PI_PKG/.MainActivity"
KA_PKG="io.github.vvb2060.keyattestation"
KA_ACT="$KA_PKG/.home.HomeActivity"   # best-effort; falls back to monkey launcher

# Dump/scratch under /data/local/tmp (shell-owned): writing a UI dump to /sdcard from a root/su
# process crosses a storage mount namespace, so `uiautomator dump` can report success yet leave an
# empty file (the classic "exit 0, empty file"). Keep the dump here, copy diagnostics to OUTDIR.
UIXML="/data/local/tmp/_ktuner_ui.$$.xml"
# NB: NOT named LINES. Android's /system/bin/sh is mksh, where LINES (and COLUMNS) are
# built-in INTEGER vars (terminal size). Assigning a path to one makes mksh evaluate the
# value as arithmetic -> "unexpected '/'" at startup. dash has no such special var, so a
# plain `sh -n` on a desktop will not catch it; verify on-device shells with `mksh -n`.
UILINES="/data/local/tmp/_ktuner_lines.$$"
PXRAW="/data/local/tmp/_ktuner_px.$$.raw"
OUTDIR="/sdcard/krintegrity_tuner"

# durable solver state (survives reboot AND app-data wipes); delete to abort
STATE="/data/adb/krintegrity_sweep"
TUNER_COPY="$STATE/tuner.sh"
SVC_D="/data/adb/service.d"
PFS_D="/data/adb/post-fs-data.d"
RESUMER="$SVC_D/krintegrity_sweep_resume.sh"
GUARD="$PFS_D/krintegrity_sweep_guard.sh"

# Pixel fingerprint pool = KRINTEGRITY's own preferred list, product ids <codename>_beta.
# Pixel 6a (bluejay_beta) deliberately omitted (blocked). Pixel 10/11 omitted: with a non-RKP
# keybox they tend to fail STRONG.
DEVICES_DEFAULT="oriole_beta raven_beta panther_beta cheetah_beta lynx_beta felix_beta tangorpro_beta shiba_beta husky_beta akita_beta tokay_beta caiman_beta komodo_beta comet_beta tegu_beta"
BLOCK_PRODUCTS="bluejay_beta"
PATCHES_DEFAULT="device_default 2026-12-05 2026-11-05"

# ---------------------------------------------------------------------------------------------
# options
# ---------------------------------------------------------------------------------------------
MAX_MIN=180         # solve budget (wall-clock, spans reboots); plain mode uses it too
INTERVAL=20         # seconds between checks (>=15 avoids TOO_MANY_REQUESTS)
SETTLE=9            # seconds after gms restart before checking
POLL_MAX=75         # max seconds to wait for a PI verdict after tapping Check
DEVICES=""          # override device list (space-separated products)
PATCHES=""          # override patch list
KBDIR=""            # directory of keybox .xml files to try
KEEP_KEYBOX=1
LIVE_DEVICES=0
ENGINES=""          # solve: override engine order (e.g. "trickystore teesim")
TEE_DEFAULT="on"    # trickystore generate-mode (teeBroken); known-good = on
PROV_DEFAULT="0"    # PIF spoofProvider; known-good = 0
SWEEP_TEE=0         # --sweep-tee: also try generate-mode OFF (teeBroken removed)
SWEEP_PROVIDER=0    # --sweep-provider: also try spoofProvider=1
TEE_PIN=""          # --tee on|off: pin generate-mode to one value
PROV_PIN=""         # --provider 0|1: pin spoofProvider to one value
KA_ON=-1            # -1=auto (on if app installed), 0=off, 1=force on
WANT_ID=0           # also require Key-Attestation device-ID attest to pass before stopping
STOP_ON_STRONG=0    # legacy: stop at first STRONG=Pass (3-green is the real solve target)
USE_RITUAL=0
DRYRUN=0
LIST_ONLY=0
MODE="plain"        # plain | solve | resume | abort

usage() {
    cat <<EOF
integrity_tuner.sh — KRINTEGRITY attestation sweep-solver (on-device, root)

Режимы:
  (без флага)        обычный прогон: keybox x pif x патч на ТЕКУЩЕМ движке, без ребутов
  --solve            полный решатель: + перебор движков (с ребутами), сам продолжает после
                     перезагрузки (ты вводишь пароль), пока не будет 3 зелёных в Play Integrity
  --abort            прервать --solve: снять boot-хуки, вернуть исходный движок, очистить статус
  --diag             однократная диагностика нажатия Check (что видит скрипт + тап) и выход
  --verdict          один живой вердикт Google (BASIC DEVICE STRONG) без изменений настроек
  --check-keyboxes   проверить КАЖДЫЙ keybox на СЕРВЕРНЫЙ блок Google (текущий движок, без ребутов):
                     импорт → свежая переаттестация → одна живая проверка Play Integrity → вердикт.
                     Ловит keybox, которые локально «годны/STRONG-ready», но Google отклоняет DEVICE.

Опции:
  --engines "a b"    порядок движков для --solve (напр. "trickystore teesim"); иначе — доступные
  --keybox-dir DIR   каталог с .xml-кейбоксами — каждый ставится и проверяется по очереди
  --no-keep-keybox   не проверять текущий установленный кейбокс
  --sweep-tee        также пробовать generate-mode ВЫКЛ (teeBroken; по умолчанию вкл)
  --sweep-provider   также пробовать spoofProvider=1 (по умолчанию 0)
  --tee on|off       зафиксировать generate-mode (teeBroken) на весь прогон
  --provider 0|1     зафиксировать spoofProvider на весь прогон
  --devices "a b"    свой список Pixel-продуктов; иначе — пул модуля
  --live-devices     брать живой список Pixel (pif_devices.sh list), а не встроенный пул
  --patches "x y"    свой список патчей (device_default или даты YYYY-MM-DD)
  --ka / --no-ka     включить/выключить проверку Key Attestation (по умолчанию — авто)
  --want-id-attest   останавливаться только когда И 3 зелёных PI, И прошла ID-аттестация ключа
  --minutes N        бюджет времени, мин (по умолчанию $MAX_MIN; в --solve учитывает ребуты)
  --interval N       пауза между проверками, сек (по умолчанию $INTERVAL, не меньше 15)
  --settle N         ожидание после перезапуска GMS, сек (по умолчанию $SETTLE)
  --stop-on-strong   остановиться на первом STRONG=Pass (не ждать все 3 зелёные)
  --ritual           применять через полный action.sh (а не точечные feature-скрипты)
  --list             показать движки/устройства/патчи/кейбоксы и выйти
  --dry-run          показать план комбинаций без применения и проверок
  -h, --help         эта справка

Pixel 6a (bluejay_beta) исключён всегда.

Примеры:
  su -c 'sh /sdcard/integrity_tuner.sh'
  su -c 'sh /sdcard/integrity_tuner.sh --solve --keybox-dir /sdcard/keyboxes'
  su -c 'sh /sdcard/integrity_tuner.sh --solve --engines "trickystore teesim" --want-id-attest'
  su -c 'sh /sdcard/integrity_tuner.sh --check-keyboxes --keybox-dir /sdcard/keyboxes'
  su -c 'sh /sdcard/integrity_tuner.sh --abort'
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --solve) MODE="solve"; shift ;;
        --resume) MODE="resume"; shift ;;
        --abort) MODE="abort"; shift ;;
        --diag) MODE="diag"; shift ;;
        --verdict) MODE="verdict"; shift ;;
        --check-keyboxes|--check-kb) MODE="checkkb"; shift ;;
        --engines) ENGINES="$2"; shift 2 ;;
        --minutes) MAX_MIN="$2"; shift 2 ;;
        --interval) INTERVAL="$2"; shift 2 ;;
        --settle) SETTLE="$2"; shift 2 ;;
        --devices) DEVICES="$2"; shift 2 ;;
        --live-devices) LIVE_DEVICES=1; shift ;;
        --patches) PATCHES="$2"; shift 2 ;;
        --keybox-dir) KBDIR="$2"; shift 2 ;;
        --no-keep-keybox) KEEP_KEYBOX=0; shift ;;
        --sweep-tee) SWEEP_TEE=1; shift ;;
        --sweep-provider) SWEEP_PROVIDER=1; shift ;;
        --tee) TEE_PIN="$2"; shift 2 ;;
        --provider) PROV_PIN="$2"; shift 2 ;;
        --ka) KA_ON=1; shift ;;
        --no-ka) KA_ON=0; shift ;;
        --want-id-attest) WANT_ID=1; shift ;;
        --stop-on-strong) STOP_ON_STRONG=1; shift ;;
        --ritual) USE_RITUAL=1; shift ;;
        --list) LIST_ONLY=1; shift ;;
        --dry-run) DRYRUN=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "[x] Неизвестная опция: $1" >&2; usage; exit 1 ;;
    esac
done

[ "$INTERVAL" -lt 15 ] 2>/dev/null && INTERVAL=15

# ---------------------------------------------------------------------------------------------
# logging / helpers
# ---------------------------------------------------------------------------------------------
# A single verdict leaves nothing on shared storage: apps can see /sdcard.
[ "$MODE" = verdict ] && OUTDIR="$SPECTER/log/verdict"
mkdir -p "$OUTDIR" 2>/dev/null
[ "$MODE" = verdict ] || mkdir -p "$STATE" 2>/dev/null
STAMP="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)"
LOG="$OUTDIR/tuner-$STAMP.log"

log() { echo "$*"; echo "$(date '+%H:%M:%S' 2>/dev/null) $*" >> "$LOG" 2>/dev/null; }
die() { echo "[x] $*" >&2; exit 1; }

model_of() {
    case "$1" in
        oriole_beta) echo "Pixel 6" ;;      raven_beta) echo "Pixel 6 Pro" ;;
        panther_beta) echo "Pixel 7" ;;     cheetah_beta) echo "Pixel 7 Pro" ;; lynx_beta) echo "Pixel 7a" ;;
        felix_beta) echo "Pixel Fold" ;;    tangorpro_beta) echo "Pixel Tablet" ;;
        shiba_beta) echo "Pixel 8" ;;       husky_beta) echo "Pixel 8 Pro" ;;  akita_beta) echo "Pixel 8a" ;;
        tokay_beta) echo "Pixel 9" ;;       caiman_beta) echo "Pixel 9 Pro" ;; komodo_beta) echo "Pixel 9 Pro XL" ;;
        comet_beta) echo "Pixel 9 Pro Fold" ;; tegu_beta) echo "Pixel 9a" ;;
        keep) echo "(текущий отпечаток)" ;;
        *) echo "$1" ;;
    esac
}

# ---------------------------------------------------------------------------------------------
# durable state file (key=value)
# ---------------------------------------------------------------------------------------------
st_get() { sed -n "s/^$1=//p" "$STATE/state" 2>/dev/null | head -n1; }
st_set() {
    mkdir -p "$STATE" 2>/dev/null; touch "$STATE/state" 2>/dev/null
    if grep -q "^$1=" "$STATE/state" 2>/dev/null; then
        sed -i "s|^$1=.*|$1=$2|" "$STATE/state" 2>/dev/null
    else
        echo "$1=$2" >> "$STATE/state"
    fi
}

# ---------------------------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------------------------
[ -d "$MOD" ] || die "KRINTEGRITY не найден в $MOD"
[ -f "$CFG" ] || die "Не найден $CFG (модуль повреждён?)"
command -v uiautomator >/dev/null 2>&1 || die "нет uiautomator (нужен Android UI dump)"
command -v am >/dev/null 2>&1 || die "нет am"
command -v input >/dev/null 2>&1 || die "нет input"

if [ "$KA_ON" = "-1" ]; then
    if pm path "$KA_PKG" >/dev/null 2>&1; then KA_ON=1; else KA_ON=0; fi
fi

# ---------------------------------------------------------------------------------------------
# shell-user helper + animation control (UI automation reliability)
# ---------------------------------------------------------------------------------------------
# Route event injection through the shell user (uid 2000) — exactly as `adb shell input` does —
# which is more reliable than root on ROMs (incl. ColorOS/OxygenOS) that gate INJECT_EVENTS.
# uiautomator itself is uid-agnostic, so the dump keeps running as root. $SH_PFX and $p are left
# UNQUOTED on use so they word-split into "su 2000 -c" + the single command string.
# Every outside command has a time limit: a uiautomator that waits for an idle screen, or a su that
# waits for an answer, would otherwise hold the check for minutes with the app open and nothing pressed.
limit() {  # <seconds> <command...>
    if command -v timeout >/dev/null 2>&1; then timeout "$@"; else shift; "$@"; fi
}
# A process started from an app (the manager's WebUI, a terminal) stays in that app's cgroup. The
# checker sends the app to the background, and the cached-app freezer then stops the whole group:
# the checker stays open and Check is never pressed. The root group is not frozen.
leave_app_group() {
    grep -qE 'uid_[0-9]+|/apps|/top-app|/foreground|frozen' /proc/$$/cgroup 2>/dev/null || return 0
    for _cg in /sys/fs/cgroup /acct /dev/freezer /dev/cpuset /dev/cpuctl /dev/memcg; do
        [ -w "$_cg/cgroup.procs" ] && echo $$ > "$_cg/cgroup.procs" 2>/dev/null
    done
    ! grep -qE 'uid_[0-9]+' /proc/$$/cgroup 2>/dev/null
}
find_shell_uid() {
    SH_PFX=""
    for p in "su 2000 -c" "su shell -c" "su -u 2000 -c"; do
        [ "$(limit 5 $p 'id -u' 2>/dev/null </dev/null)" = "2000" ] && { SH_PFX="$p"; break; }
    done
}
as_shell() {
    if [ -n "$SH_PFX" ]; then limit 12 $SH_PFX "$1" </dev/null; else limit 12 sh -c "$1" </dev/null; fi
}
[ "$MODE" = verdict ] && { leave_app_group || log "[!] процесс остался в группе приложения"; }
find_shell_uid

ANIM_SAVED=0; OLD_W=""; OLD_T=""; OLD_A=""
anim_off() {
    command -v settings >/dev/null 2>&1 || return 0
    OLD_W="$(settings get global window_animation_scale 2>/dev/null)"
    OLD_T="$(settings get global transition_animation_scale 2>/dev/null)"
    OLD_A="$(settings get global animator_duration_scale 2>/dev/null)"
    settings put global window_animation_scale 0 2>/dev/null
    settings put global transition_animation_scale 0 2>/dev/null
    settings put global animator_duration_scale 0 2>/dev/null
    ANIM_SAVED=1
}
_anim_put() { case "$2" in ""|null) settings delete global "$1" 2>/dev/null ;; *) settings put global "$1" "$2" 2>/dev/null ;; esac; }
anim_restore() {
    [ "$ANIM_SAVED" = 1 ] || return 0
    command -v settings >/dev/null 2>&1 || return 0
    _anim_put window_animation_scale "$OLD_W"
    _anim_put transition_animation_scale "$OLD_T"
    _anim_put animator_duration_scale "$OLD_A"
    ANIM_SAVED=0
}
cleanup() { anim_restore; rm -f "$UIXML" "$UILINES" "$UILINES.in" "$PXRAW" "${KBFILE:-/nonexistent}" 2>/dev/null; }
trap 'cleanup' EXIT INT TERM

# ---------------------------------------------------------------------------------------------
# engine helpers
# ---------------------------------------------------------------------------------------------
available_engines() { for e in teesim trickystore; do [ -d "$MOD/krintegrity_backends/$e" ] && echo "$e"; done; }

current_active_engine() {
    cur="$(grep -o '"id":"[^"]*"' "$MOD/webroot/json/keystore_manager.json" 2>/dev/null | head -n1 | sed 's/.*:"//;s/"//')"
    case "$cur" in teesim|trickystore) echo "$cur"; return ;; esac
    sel="$(sh "$CFG" get keystore_manager auto 2>/dev/null)"
    case "$sel" in teesim|trickystore) echo "$sel"; return ;; esac
    available_engines | head -n1
}

set_engine() {  # $1 engine — persist selection (applied at next boot)
    sh "$CFG" set keystore_manager "$1" >/dev/null 2>&1
    mkdir -p "$(dirname "$KM_VAL")" 2>/dev/null
    printf '%s' "$1" > "$KM_VAL" 2>/dev/null
}

# ---------------------------------------------------------------------------------------------
# apply helpers (reboot-free dimensions)
# ---------------------------------------------------------------------------------------------
apply_device() { [ "$1" = "keep" ] && return 0; sh "$MOD/features/pif_devices.sh" set "$1" >/dev/null 2>&1; }

apply_patch() {
    case "$1" in
        keep) return 0 ;;
        device_default)
            if [ -f "$TS_SECPAT" ] || [ "$(current_active_engine)" = "trickystore" ]; then
                printf 'all=device_default\n' > "$TS_SECPAT" 2>/dev/null
            fi
            ;;
        *) sh "$MOD/features/security_patch.sh" --set "$1" >/dev/null 2>&1 ;;
    esac
}

apply_tee() {  # $1: on|off|na — KriKey generate-mode (teeBroken). na = leave as-is.
    case "$1" in
        off) rm -f "$TS_TEE_STATUS" 2>/dev/null ;;
        on)  printf 'teeBroken=true' > "$TS_TEE_STATUS" 2>/dev/null; chmod 0644 "$TS_TEE_STATUS" 2>/dev/null ;;
        *)   : ;;
    esac
}

apply_provider() {  # $1: 0|1 — PIF spoofProvider across known .prop configs
    _ap_v="$1"; case "$_ap_v" in 0|1) ;; *) return 0 ;; esac
    for _ap_f in $PIF_PROP_FILES; do
        [ -f "$_ap_f" ] || continue
        if grep -q '^spoofProvider=' "$_ap_f" 2>/dev/null; then
            sed -i "s/^spoofProvider=.*/spoofProvider=$_ap_v/" "$_ap_f" 2>/dev/null
        else
            printf 'spoofProvider=%s\n' "$_ap_v" >> "$_ap_f" 2>/dev/null
        fi
    done
    unset _ap_v _ap_f
}

persist_combo_cfg() {  # $1 tee(on|off|na) $2 prov(0|1): make a combo survive reboot.
    # apply_tee/apply_provider only touch the live runtime files; on boot service.sh
    # re-asserts cfg tee_broken / pif_spoof_provider over them. So a winning (or restored)
    # combo must also be written to cfg, the same way set_engine persists the engine.
    _pcc_vdir="$SPECTER/config/val"; mkdir -p "$_pcc_vdir" 2>/dev/null
    case "$1" in
        on)  sh "$CFG" set tee_broken 1 >/dev/null 2>&1; printf '%s' 1 > "$_pcc_vdir/tee_broken.val" 2>/dev/null ;;
        off) sh "$CFG" set tee_broken 0 >/dev/null 2>&1; printf '%s' 0 > "$_pcc_vdir/tee_broken.val" 2>/dev/null ;;
        *)   : ;;  # na: engine without generate-mode — leave tee_broken cfg untouched
    esac
    case "$2" in
        0|1) sh "$CFG" set pif_spoof_provider "$2" >/dev/null 2>&1; printf '%s' "$2" > "$_pcc_vdir/pif_spoof_provider.val" 2>/dev/null ;;
    esac
    unset _pcc_vdir
}

apply_keybox() {
    # $1 = "keep" or a path to an .xml. keybox_import.sh DELETES its input, so pass a copy.
    [ "$1" = "keep" ] && return 0
    tmp="/data/local/tmp/ktuner_kb_$$.xml"
    cp "$1" "$tmp" 2>/dev/null || { log "    [!] не прочитать кейбокс $1"; return 1; }
    out="$(sh "$MOD/features/keybox_import.sh" "$tmp" 2>&1)"
    rm -f "$tmp" 2>/dev/null
    case "$out" in
        *ok*) return 0 ;;
        *) log "    [!] импорт кейбокса отклонён: $(printf '%s' "$out" | tr '\n' ' ' | cut -c1-120)"; return 1 ;;
    esac
}

# Force a GUARANTEED fresh Play Integrity re-attestation: gms.sh --refresh force-kills DroidGuard,
# force-stops GMS/Play and clears ONLY their caches (never `pm clear`, so the Google account / Wear
# pairing survive) and runs regardless of the module's automation toggles. Without --refresh the
# verdict is CACHED and every keybox would read the previous result — the whole point of the sweep.
refresh_gms() { sh "$MOD/features/gms.sh" --refresh >/dev/null 2>&1; }

local_strong() {
    sh "$MOD/features/keybox_info.sh" --fresh >/dev/null 2>&1
    grep -o '"strong_ready":[a-z]*' "$MOD/webroot/json/keybox_info.json" 2>/dev/null | head -n1 | sed 's/.*://'
}

# Compact LOCAL keybox status from the freshly written keybox_info.json (keybox_info.sh --fresh ran
# via local_strong): the module's own pre-check against Google's PUBLIC revocation list + cert
# validity + AOSP detection. One of: revoked | aosp | expired | softbanned | strong (hardware,
# valid, not on the public CRL) | valid | unknown.
kb_local_flags() {
    _klf_j="$MOD/webroot/json/keybox_info.json"
    [ -f "$_klf_j" ] || { echo unknown; return; }
    grep -Eq '"revoked"[[:space:]]*:[[:space:]]*true'      "$_klf_j" 2>/dev/null && { echo revoked;    return; }
    grep -Eq '"aosp"[[:space:]]*:[[:space:]]*true'         "$_klf_j" 2>/dev/null && { echo aosp;       return; }
    grep -Eq '"expired"[[:space:]]*:[[:space:]]*true'      "$_klf_j" 2>/dev/null && { echo expired;    return; }
    grep -Eq '"softbanned"[[:space:]]*:[[:space:]]*true'   "$_klf_j" 2>/dev/null && { echo softbanned; return; }
    grep -Eq '"strong_ready"[[:space:]]*:[[:space:]]*true' "$_klf_j" 2>/dev/null && { echo strong;     return; }
    echo valid
}

# classify_kb FLAGS BASIC DEVICE STRONG -> a one-word verdict for a keybox.
# The honest SERVER-BLOCK signal: a keybox that is LOCALLY good (hardware, valid, NOT on the public
# revocation list = "strong") yet Google returns DEVICE=Fail on a healthy environment (BASIC=Pass)
# is blocked SERVER-SIDE — Google's live check rejects it although it is absent from the published
# CRL. We only ever conclude this from a REAL live DEVICE=Fail (never from a missing "?" verdict).
classify_kb() {
    [ "$3" = Pass ] && { [ "$4" = Pass ] && echo "works-STRONG" || echo "works-DEVICE"; return; }
    [ "$3" != Fail ] && { echo "no-verdict"; return; }   # no live DEVICE result -> cannot judge
    case "$1" in
        revoked)    echo "dead:revoked-CRL" ;;
        aosp)       echo "dead:aosp-software" ;;
        expired)    echo "dead:expired" ;;
        softbanned) echo "soft-banned" ;;
        strong)     [ "$2" = Pass ] && echo "SERVER-BLOCKED" || echo "rejected-noBASIC" ;;
        valid)      echo "rejected" ;;
        *)          echo "unknown" ;;
    esac
}

# --- keybox safety net -------------------------------------------------------------------------
# A sweep calls apply_keybox for EVERY combo, overwriting the live keybox each time (the import
# happens before the verdict is read, so even a run that never reaches the checker still clobbers
# it). If the run does NOT reach 3 greens, we must put the user's original keybox back — otherwise
# a failed/aborted sweep silently costs them a working, possibly attestation-valid keybox. Snapshot
# at start; restore on abort / time-out / all-engines-exhausted. A successful run keeps its winner.
KB_BASELINE="$STATE/keybox_baseline.xml"
snapshot_keybox() {
    if [ -f "$TS_KEYBOX" ]; then
        mkdir -p "$STATE" 2>/dev/null
        if cp "$TS_KEYBOX" "$KB_BASELINE" 2>/dev/null; then
            log "[i] Текущий keybox сохранён: $KB_BASELINE (верну его, если 3 зелёных не выйдет)."
        else
            log "[!] Не удалось сохранить текущий keybox — продолжаю без страховки."
        fi
    else
        log "[i] Активного keybox нет ($TS_KEYBOX отсутствует) — страховка не нужна."
    fi
}
restore_keybox() {
    # Leave the device in a consistent, reboot-stable config even if we never hit
    # 3-green: the pinned combo if --tee/--provider were given, otherwise the known-good
    # default (generate-mode ON + PIF provider OFF). Written to cfg too, else the next
    # boot's enforcement would override the runtime files we just set.
    _rk_tee="${TEE_PIN:-$TEE_DEFAULT}"; _rk_prov="${PROV_PIN:-$PROV_DEFAULT}"
    apply_tee "$_rk_tee" 2>/dev/null; apply_provider "$_rk_prov" 2>/dev/null
    persist_combo_cfg "$_rk_tee" "$_rk_prov"
    unset _rk_tee _rk_prov
    [ -f "$KB_BASELINE" ] || return 1
    log "[i] 3 зелёных не достигнуто — возвращаю исходный keybox из $KB_BASELINE ..."
    if apply_keybox "$KB_BASELINE"; then
        refresh_gms
        log "[i] Исходный keybox восстановлен (копия цела: $KB_BASELINE)."
        return 0
    fi
    log "[!] Не удалось восстановить исходный keybox — файл цел: $KB_BASELINE (поставь вручную через WebUI)."
    return 1
}

# ---------------------------------------------------------------------------------------------
# UI automation primitives
# ---------------------------------------------------------------------------------------------
# Second source for the same screen: the app's own View tree from `dumpsys activity top`. It needs no
# accessibility service and no shell uid, so it works where uiautomator returns only system windows.
# Bounds there are relative to the parent, so they are summed down the tree; hidden branches are
# skipped. Written in the uiautomator node format; texts and content-desc are not in it.
UI_VIEWS=0   # source of the last dump: 0 uiautomator, 1 View tree, 2 known layout
view_nodes() {  # <package> on stdin: dumpsys activity top
    awk -v pkg="$1" '
        /^[ ]*ACTIVITY / { on = index($0, " " pkg "/") > 0; tree = 0; next }
        on && /mResumed=false/ { on = 0 }
        on && /View Hierarchy:/ { if (!done) { tree = 1; done = 1; match($0, /[^ ]/); base = RSTART; n = 0 } next }
        !tree { next }
        {
            if (!match($0, /[^ ]/) || RSTART <= base) { tree = 0; next }
            ind = RSTART
            while (n > 0 && lvl[n] >= ind) n--
            px = n ? X[n] : 0; py = n ? Y[n] : 0; vis = n ? V[n] : 1
            n++; lvl[n] = ind; X[n] = px; Y[n] = py; V[n] = vis
            if (!match($0, /[{][0-9a-f]+ [VIG]/)) next
            if (substr($0, RSTART + RLENGTH - 1, 1) != "V") V[n] = 0
            if (!match($0, / -?[0-9]+,-?[0-9]+--?[0-9]+,-?[0-9]+/)) next
            b = substr($0, RSTART + 1, RLENGTH - 1)
            match(b, /^-?[0-9]+,-?[0-9]+/)
            split(substr(b, 1, RLENGTH), p, ","); split(substr(b, RLENGTH + 2), q, ",")
            X[n] = px + p[1]; Y[n] = py + p[2]
            if (!V[n] || q[1] <= p[1] || q[2] <= p[2]) next
            if (!match($0, / app:id\/[A-Za-z0-9_]+/)) next
            id = substr($0, RSTART + 8, RLENGTH - 8)
            printf "<node resource-id=\"%s:id/%s\" package=\"%s\" bounds=\"[%d,%d][%d,%d]\" />\n", pkg, id, pkg, X[n], Y[n], px + q[1], py + q[2]
        }'
}
dump_views() {  # <package> -> $UIXML from the View tree, only if the package is on top
    { echo '<hierarchy>'; limit 10 dumpsys activity top 2>/dev/null | view_nodes "$1"; echo '</hierarchy>'; } > "$UIXML" 2>/dev/null
    grep -q "package=\"$1\"" "$UIXML" 2>/dev/null
}

# Last resort: the checker is in front but no tool can describe its screen. Its layout is fixed (three
# marks and the button, centred), measured on a 1272x2772 screen; the places are used only when the
# marks really are there by colour, so nothing is ever tapped blindly.
checker_on_top() {
    limit 8 dumpsys activity activities 2>/dev/null | grep -iE 'resumedactivity' | grep -q "$1" && return 0
    limit 8 dumpsys window 2>/dev/null | grep -iE 'mCurrentFocus|mFocusedApp' | grep -q "$1"
}
dump_layout() {  # <package>
    [ "$1" = "gr.nikolasspyr.integritycheck" ] && checker_on_top "$1" && px_capture || return 1
    _ln=0; _lx=$(( PX_W * 2266 / 10000 ))
    {
        echo '<hierarchy>'
        for _lm in basic:4462 device:5143 strong:5823; do
            _ly=$(( PX_H * ${_lm#*:} / 10000 ))
            echo "<node resource-id=\"$1:id/${_lm%%:*}_integrity_icon\" package=\"$1\" bounds=\"[$((_lx-20)),$((_ly-20))][$((_lx+20)),$((_ly+20))]\" />"
            for _o in "-14 0" "14 0"; do
                set -- "$1" $_o
                [ "$(px_classify $((_lx + $2)) $((_ly + $3)))" != unknown ] && { _ln=$((_ln+1)); break; }
            done
        done
        _lx=$(( PX_W / 2 )); _ly=$(( PX_H * 666 / 1000 ))
        echo "<node resource-id=\"$1:id/check_btn\" package=\"$1\" bounds=\"[$((_lx-20)),$((_ly-10))][$((_lx+20)),$((_ly+10))]\" />"
        echo '</hierarchy>'
    } > "$UIXML"
    [ "$_ln" = 3 ]
}

# Event injection. ColorOS refuses it to the shell uid until "Disable permission monitoring" is on in
# the developer options, and `input` then ends with a SecurityException: repeat it as root.
inject() {  # <input arguments>
    as_shell "input $1" > "$UILINES.in" 2>&1 && ! grep -qE 'Exception|not allowed|denied' "$UILINES.in" && return 0
    log "    [i] input $1: shell uid отклонён, повторяю под root" >&2
    limit 12 input $1 >/dev/null 2>&1
}

dump_ui() {
    # $1 (optional): keep retrying until the dump actually CONTAINS this package. On ColorOS the status
    # bar / smart-sidebar accessibility overlay can win the "active window" and the foreground app goes
    # missing from the dump (seen: only com.android.systemui + com.coloros.smartsidebar, 2 windows,
    # no gr.nikolasspyr.integritycheck even with foreground=OK). The cure is to run uiautomator as the
    # SHELL uid (uid 2000 — the adb identity whose UiAutomation sees every window); a dump taken as root
    # from the terminal's own context is degraded on this ROM and returns only system/overlay windows.
    # Uncompressed first (--compressed prunes nodes and can drop the button/icon), --windows as a
    # fallback, root uiautomator only if the shell one produced nothing. Gate on a real <hierarchy>.
    want="${1:-}"; i=0
    # The View tree answers at once; uiautomator first waits for an idle screen.
    if [ -n "$want" ]; then
        for _v in 1 2; do
            dump_views "$want" && grep -q "$want:id/check_btn" "$UIXML" && { UI_VIEWS=1; return 0; }
            [ "$UI_VIEWS" = 1 ] && sleep 1
        done
        [ "$UI_VIEWS" = 2 ] && { dump_layout "$want"; return; }
    fi
    while [ "$i" -lt 3 ]; do
        rm -f "$UIXML" 2>/dev/null
        as_shell "uiautomator dump $UIXML" >/dev/null 2>&1
        grep -q '<hierarchy' "$UIXML" 2>/dev/null || as_shell "uiautomator dump --windows $UIXML" >/dev/null 2>&1
        grep -q '<hierarchy' "$UIXML" 2>/dev/null || limit 12 uiautomator dump "$UIXML" >/dev/null 2>&1
        if grep -q '<hierarchy' "$UIXML" 2>/dev/null; then
            [ -z "$want" ] && return 0
            grep -q "package=\"$want\"" "$UIXML" 2>/dev/null && { UI_VIEWS=0; return 0; }
        fi
        [ -n "$want" ] && dump_layout "$want" && { UI_VIEWS=2; return 0; }
        i=$((i+1)); [ "$i" -lt 3 ] && sleep 1
    done
    # wanted package never surfaced -> fail (caller reports it); with no $want, any hierarchy is enough
    [ -n "$want" ] && return 1
    grep -q '<hierarchy' "$UIXML" 2>/dev/null
}

bounds_center() {  # $1 = a single <node ...> string -> "cx cy"
    printf '%s' "$1" | sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\].*/\1 \2 \3 \4/p' \
        | { read -r x1 y1 x2 y2; [ -n "${x2:-}" ] && echo $(( (x1+x2)/2 )) $(( (y1+y2)/2 )); }
}

node_center() {  # <id-or-attr fragment> -> "cx cy" from the first matching node
    node="$(grep -o "<node[^>]*${1}[^>]*>" "$UIXML" 2>/dev/null | head -n1)"
    [ -n "$node" ] || return 1
    bounds_center "$node"
}

# Second checker, SPIC (com.henrikherzig.playintegritychecker, open source). Its screen is drawn by
# Compose: no resource ids, so only the texts of a uiautomator dump are read. It shows the highest
# level reached, and each level includes the lower ones.
spic() { [ "${PI_PKG:-}" = com.henrikherzig.playintegritychecker ]; }
spic_read() {  # prints "B D S"
    case "$(grep -oE 'text="(NO_INTEGRITY|MEETS_(BASIC|DEVICE|STRONG)_INTEGRITY)"' "$UIXML" 2>/dev/null | head -n1)" in
        *STRONG*) echo "Pass Pass Pass" ;;
        *DEVICE*) echo "Pass Pass Fail" ;;
        *BASIC*) echo "Pass Fail Fail" ;;
        *NO_INTEGRITY*) echo "Fail Fail Fail" ;;
        *) echo "Unknown Unknown Unknown" ;;
    esac
}
spic_error() {  # Play Integrity error on the screen -> its name, as the first checker shows it
    case "$(grep -oE 'Integrity API error \(-[0-9]+\)' "$UIXML" 2>/dev/null | head -n1)" in
        "") return 1 ;;
        *"(-3)") echo NETWORK_ERROR ;;
        *"(-8)") echo TOO_MANY_REQUESTS ;;
        *) echo api_error ;;
    esac
}

# find the Check button: resource-id (1nikolas exposes gr...:id/check_btn), then localized text,
# then any clickable-with-text, then bottom-most clickable. No hardcoded coordinates.
find_check() {
    if spic; then
        node_center 'text="\(Make Play Integrity Request\|Play Integrity Anfrage\|Testar Play Integrity\|Play Integrity 認証をリクエスト\)"'
        return
    fi
    c="$(node_center 'check_btn')"; [ -n "$c" ] && { echo "$c"; return 0; }
    # split into per-node lines and DROP overlay windows (ColorOS smart-sidebar edge handle, system UI)
    # so a text/clickable fallback can never tap the sidebar strip (x~1255) instead of the app's button.
    tr '>' '\n' < "$UIXML" 2>/dev/null | grep -v 'com.coloros.smartsidebar' | grep -v 'com.android.systemui' > "$UILINES" 2>/dev/null
    node="$(grep -iE 'text="(check|проверить|проверка|prüfen|vérifier|verificar|comprobar|controlla|検査|チェック|확인|检查|检测)"' "$UILINES" 2>/dev/null | head -n1)"
    [ -z "$node" ] && node="$(grep 'clickable="true"' "$UILINES" 2>/dev/null | grep -E 'text="[^"]+"' | tail -n1)"
    [ -z "$node" ] && node="$(grep 'clickable="true"' "$UILINES" 2>/dev/null | tail -n1)"
    [ -n "$node" ] || return 1
    bounds_center "$node"
}

icon_desc() {  # <id fragment> -> content-desc of first matching node
    grep -o "<node[^>]*${1}[^>]*>" "$UIXML" 2>/dev/null | head -n1 | sed -n 's/.*content-desc="\([^"]*\)".*/\1/p'
}

norm_desc() {  # raw content-desc -> Pass|Fail|Unknown
    case "$(printf '%s' "$1" | tr 'A-Z' 'a-z')" in
        *pass*|*прой*|*успеш*) echo Pass ;;
        *fail*|*провал*) echo Fail ;;
        *) echo Unknown ;;
    esac
}

dialog_present() { grep -q 'Integrity API Error\|Server API Request Error' "$UIXML" 2>/dev/null; }
dialog_code() { grep -o '[A-Z_]*_ERROR\|TOO_MANY_REQUESTS\|CANNOT_BIND_TO_SERVICE\|NETWORK_ERROR\|API_NOT_AVAILABLE\|APP_[A-Z_]*' "$UIXML" 2>/dev/null | head -n1; }
dismiss_dialog() {
    c="$(node_center 'android:id/button1')"
    if [ -n "$c" ]; then inject "tap $c"; else inject "keyevent 4"; fi
    sleep 1
}
wake_unlock() {
    inject "keyevent KEYCODE_WAKEUP"
    command -v wm >/dev/null 2>&1 && wm dismiss-keyguard >/dev/null 2>&1
}

save_dump() {  # $1 tag -> copy the current dump + a screenshot to OUTDIR for diagnosis
    cp "$UIXML" "$OUTDIR/dump-$1-$STAMP.xml" 2>/dev/null
    screencap -p "$OUTDIR/shot-$1-$STAMP.png" 2>/dev/null
    log "    [i] для диагностики сохранён дамп: $OUTDIR/dump-$1-$STAMP.xml"
}

# bring a package to the foreground (launch + wait for its nodes). $3 = timeout seconds.
# NB: this tuner runs INSIDE a terminal app (Termux), which therefore holds the foreground.
# On Android 10+ — and strictly on ColorOS/OxygenOS 15 — a background->foreground activity
# start is SUPPRESSED while another app owns the foreground, so a bare `am start` drops the
# checker into the back stack and uiautomator keeps dumping the terminal (package="com.termux").
# Fix: press HOME first (no app then owns the foreground, so the start counts as a launcher
# launch), resolve the REAL launcher component (never trust a hardcoded .MainActivity), launch
# as the shell uid (the adb identity uiautomator expects) with NEW_TASK|REORDER_TO_FRONT, and
# verify with an authoritative focus query before falling back to the UI dump.
ensure_foreground() {
    _pkg="$1"; _act="$2"; tmo="${3:-20}"; e=0
    _r="$(limit 8 cmd package resolve-activity --brief -c android.intent.category.LAUNCHER "$_pkg" 2>/dev/null | tail -n1)"
    case "$_r" in "$_pkg/"*) _act="$_r" ;; esac
    while [ "$e" -lt "$tmo" ]; do
        wake_unlock
        inject "keyevent KEYCODE_HOME"   # drop the terminal from the foreground
        sleep 1
        as_shell "am start -n $_act -f 0x10020000" >/dev/null 2>&1 \
            || as_shell "monkey -p $_pkg -c android.intent.category.LAUNCHER 1" >/dev/null 2>&1 \
            || limit 12 am start -n "$_act" -f 0x10020000 >/dev/null 2>&1
        sleep 2; e=$((e+4))
        checker_on_top "$_pkg" && return 0
        dump_ui "$_pkg" && return 0
    done
    return 1
}

# ---------------------------------------------------------------------------------------------
# raw-pixel verdict fallback (screencap RAW; Android 13+ header is 16 bytes, NOT 12)
# ---------------------------------------------------------------------------------------------
PX_W=0; PX_H=0; PX_FMT=0; PX_HDR=16; PX_ROW=0
px_capture() {
    rm -f "$PXRAW" 2>/dev/null
    limit 10 screencap > "$PXRAW" 2>/dev/null || return 1
    _u32() { set -- $(dd if="$PXRAW" bs=1 skip="$1" count=4 2>/dev/null | od -An -tu1); echo $(( ${1:-0} + ${2:-0}*256 + ${3:-0}*65536 + ${4:-0}*16777216 )); }
    PX_W="$(_u32 0)"; PX_H="$(_u32 4)"; PX_FMT="$(_u32 8)"
    sz="$(wc -c < "$PXRAW" 2>/dev/null)"; sz="${sz:-0}"
    [ "${PX_W:-0}" -gt 0 ] 2>/dev/null && [ "${PX_H:-0}" -gt 0 ] 2>/dev/null || return 1
    if [ "$sz" -eq $(( 16 + PX_W*PX_H*4 )) ] 2>/dev/null; then PX_HDR=16; PX_ROW=$(( PX_W*4 ))
    elif [ "$sz" -eq $(( 12 + PX_W*PX_H*4 )) ] 2>/dev/null; then PX_HDR=12; PX_ROW=$(( PX_W*4 ))
    else PX_HDR=16; PX_ROW=$(( (sz-16) / PX_H )); fi
    return 0
}
px_classify() {  # $1 cx $2 cy -> pass|fail|unknown |wait
    off=$(( PX_HDR + $2*PX_ROW + $1*4 ))
    [ "$off" -ge 0 ] || { echo unknown; return; }
    set -- $(dd if="$PXRAW" bs=1 skip="$off" count=4 2>/dev/null | od -An -tu1)
    R="${1:-0}"; G="${2:-0}"; B="${3:-0}"
    [ "$PX_FMT" = 5 ] && { t="$R"; R="$B"; B="$t"; }
    if [ "$G" -gt $(( R + 30 )) ] && [ "$G" -gt $(( B + 10 )) ]; then echo pass
    elif [ "$R" -gt $(( G + 80 )) ] && [ "$R" -gt $(( B + 10 )) ]; then echo fail
    elif [ "$R" -gt 180 ] && [ "$G" -gt 150 ] && [ "$B" -lt 110 ]; then echo wait    # yellow "?" (255,216,25)
    else echo unknown; fi
}
pxv() {  # <icon id fragment> -> Pass|Fail|Unknown via pixel at the icon centre (needs px_capture)
    c="$(node_center "$1")"; [ -n "$c" ] || { echo Unknown; return; }
    # the centre can be the white check stroke: look around it too
    for _o in "0 0" "-14 0" "14 0" "0 -14" "0 14"; do
        set -- $c $_o; r="$(px_classify $(( $1 + $3 )) $(( $2 + $4 )))"
        case "$r" in pass) echo Pass; return ;; fail) echo Fail; return ;; esac
    done
    echo Unknown
}

pi_read() {  # read B D S from the current dump; pixel-fallback any Unknown. prints "B D S"
    spic && { spic_read; return; }
    b="$(norm_desc "$(icon_desc 'basic_integrity_icon')")"
    d="$(norm_desc "$(icon_desc 'device_integrity_icon')")"
    s="$(norm_desc "$(icon_desc 'strong_integrity_icon')")"
    if [ "$b" = Unknown ] || [ "$d" = Unknown ] || [ "$s" = Unknown ]; then
        if px_capture; then
            [ "$b" = Unknown ] && b="$(pxv 'basic_integrity_icon')"
            [ "$d" = Unknown ] && d="$(pxv 'device_integrity_icon')"
            [ "$s" = Unknown ] && s="$(pxv 'strong_integrity_icon')"
        fi
    fi
    # token fallback if the icons never resolved (a DIFFERENT checker that prints the verdict as
    # text/JSON). NOT for the 1nikolas app: there MEETS_*_INTEGRITY are permanent row LABELS in the
    # layout, present whatever the result — reading them as Pass would fabricate a green. For that
    # app, if icons+pixels both fail we honestly keep Unknown rather than guess.
    if [ "$b$d$s" = "UnknownUnknownUnknown" ] && [ "$PI_PKG" != "gr.nikolasspyr.integritycheck" ]; then
        grep -q 'MEETS_BASIC_INTEGRITY'  "$UIXML" 2>/dev/null && b=Pass
        grep -q 'MEETS_DEVICE_INTEGRITY' "$UIXML" 2>/dev/null && d=Pass
        grep -q 'MEETS_STRONG_INTEGRITY' "$UIXML" 2>/dev/null && s=Pass
    fi
    echo "$b $d $s"
}

# ---------------------------------------------------------------------------------------------
# checkers
# ---------------------------------------------------------------------------------------------
# current foreground package (best-effort) — so a "checker lost focus" message can name the culprit.
fg_pkg() {
    dumpsys activity activities 2>/dev/null \
        | grep -iE 'ResumedActivity' | grep -oE '[A-Za-z0-9_.]+/[A-Za-z0-9_.]+' | head -n1 | cut -d/ -f1
}

# check_pi -> "OK <basic> <device> <strong>" | "ERR <reason>"
check_pi() {
    # The checker must OWN the foreground when we dump it. Some launch contexts — notably running the
    # tuner from the KernelSU/Magisk MANAGER's own terminal — pull the manager back on top the instant
    # the checker appears, so a single ensure_foreground can "succeed" and then lose focus before the
    # dump, leaving every verdict as '?'. Re-foreground and re-dump a few times, and if it never sticks,
    # say WHY and how to fix it (run from Termux, don't touch the screen) instead of silently logging ?.
    _fg=0
    for _try in 1 2 3; do
        ensure_foreground "$PI_PKG" "$PI_ACT" 20 || continue
        dump_ui "$PI_PKG" && { _fg=1; break; }
    done
    if [ "$_fg" != 1 ]; then
        save_dump pi_nowin
        _top="$(fg_pkg)"
        case "$_top" in
            ""|"$PI_PKG") : ;;
            *) if [ "${_PI_FG_WARNED:-0}" != 1 ]; then
                   _PI_FG_WARNED=1
                   log "    [!] чекер не удержался на переднем плане (поверх него '$_top')."
                   log "    [!] запусти тюнер ИЗ Termux: su -c 'sh <абс.путь>/integrity_tuner.sh …',"
                   log "    [!] НЕ из терминала менеджера; держи экран разблокированным и не трогай его."
               fi ;;
        esac
        echo "ERR pi_nowin"; return 1
    fi
    dialog_present && dismiss_dialog
    c="$(find_check)"
    [ -z "$c" ] && { sleep 2; dump_ui "$PI_PKG"; c="$(find_check)"; }
    log "    [i] Check: ${c:-не найдена} (источник $UI_VIEWS)" >&2
    [ -n "$c" ] || { save_dump pi_nocheck; echo "ERR no_check_btn"; return 1; }
    inject "tap $c"    # tapping resets icons to content-desc="Unknown"
    t=0; _miss=0
    while [ "$t" -lt "$POLL_MAX" ]; do
        sleep 3; t=$((t+3))
        if ! dump_ui "$PI_PKG"; then
            # focus drifted mid-poll: nudge the checker back, then keep waiting for the verdict
            _miss=$((_miss+1)); [ "$_miss" -ge 2 ] && { ensure_foreground "$PI_PKG" "$PI_ACT" 10 >/dev/null 2>&1; _miss=0; }
            continue
        fi
        if dialog_present; then code="$(dialog_code)"; dismiss_dialog; echo "ERR ${code:-api_error}"; return 2; fi
        sraw="$(icon_desc 'strong_integrity_icon')"
        if [ -n "$sraw" ] && [ "$(norm_desc "$sraw")" != Unknown ]; then
            set -- $(pi_read); echo "OK ${1:-?} ${2:-?} ${3:-?}"; return 0
        fi
        if spic && code="$(spic_error)"; then echo "ERR $code"; return 2; fi
        if spic && [ "$t" = 30 ] && command -v wm >/dev/null 2>&1; then    # the result may be below the screen edge
            _sz="$(wm size 2>/dev/null | tail -n1 | grep -oE '[0-9]+x[0-9]+')"
            [ -n "$_sz" ] && inject "swipe $((${_sz%x*}/2)) $((${_sz#*x}*7/10)) $((${_sz%x*}/2)) $((${_sz#*x}*3/10)) 300"
        fi
        if [ "$UI_VIEWS" != 0 ] || spic; then    # no content-desc in the View tree: read the colours
            set -- $(pi_read)
            case "$*" in *Unknown*) ;; *) echo "OK $1 $2 $3"; return 0 ;; esac
        fi
        # still "?" after 15 s: the tap may have been swallowed; once more, straight as root
        if [ "$t" = 15 ]; then log "    [i] ответа нет, нажимаю ещё раз под root" >&2; limit 12 input tap $c >/dev/null 2>&1; fi
    done
    # desc never resolved — last attempt via pixel
    if px_capture; then
        set -- $(pi_read)
        case "$1$2$3" in *Pass*|*Fail*) echo "OK ${1:-?} ${2:-?} ${3:-?}"; return 0 ;; esac
    fi
    save_dump pi_timeout
    # an error dialog is a separate window, absent from the View tree
    if as_shell "uiautomator dump $UIXML" >/dev/null 2>&1; then
        if dialog_present; then code="$(dialog_code)"; dismiss_dialog; echo "ERR ${code:-api_error}"; return 2; fi
        set -- $(pi_read); case "$*" in *Unknown*) ;; *) echo "OK $1 $2 $3"; return 0 ;; esac
    fi
    echo "ERR timeout"; return 3
}

# tap a popup/overflow menu row by its visible text (best-effort; each tap re-attests)
ka_menu_tap() {
    inject "keyevent 82"    # KEYCODE_MENU opens the overflow
    sleep 1; dump_ui || return 1
    tr '>' '\n' < "$UIXML" > "$UILINES" 2>/dev/null
    node="$(grep -F "text=\"$1\"" "$UILINES" 2>/dev/null | head -n1)"
    [ -n "$node" ] || { inject "keyevent 4"; return 1; }
    c="$(bounds_center "$node")"; [ -n "$c" ] || return 1
    inject "tap $c"; sleep 3
    return 0
}

# check_ka -> "KA <boot> <root> <level> <id> <err>"
#   boot : locked|unlocked|unknown|na   root: google-hw|rkp|knox|oem|aosp-sw|untrusted|unknown|na
#   level: StrongBox|TEE|Software|none|na   id: pass|fail|na   err: ok|CANNOT_ATTEST_IDS|strongbox|attesterr
# Reads vvb2060 KeyAttestation (selectors grounded in its source @ 1.8.4): bootloader state +
# root-cert type + security level ALL depend on the installed keybox/engine — the signals the owner
# wants. Device-ID attestation (serial/IMEI) is requested only with --want-id-attest (needs
# Shizuku/Sui; best-effort menu taps). Failures are logged by the app (tag "KeyAttestation",
# "Do attestation error."); success is not logged, so PASS is confirmed from the UI dump.
check_ka() {
    [ "$KA_ON" = 1 ] || { echo "KA na na na na off"; return 0; }
    pm path "$KA_PKG" >/dev/null 2>&1 || { echo "KA na na na na noapp"; return 0; }
    am force-stop "$KA_PKG" >/dev/null 2>&1          # clean process -> re-attests on launch
    logcat -c >/dev/null 2>&1
    ensure_foreground "$KA_PKG" "$KA_ACT" 25 || { echo "KA na na none na fg"; return 1; }
    if [ "$WANT_ID" = 1 ]; then                      # the hard case: request device-ID attestation
        ka_menu_tap "Use Shizuku" && ka_menu_tap "Attest device serial"
    fi
    w=0                                              # wait for the auto-attestation to finish
    while [ "$w" -lt 30 ]; do
        sleep 2; w=$((w+2)); dump_ui || continue
        grep -q 'id/progress' "$UIXML" 2>/dev/null || break
    done
    dump_ui 2>/dev/null || true
    ui="$(cat "$UIXML" 2>/dev/null)"
    lc="$(logcat -d KeyAttestation:V '*:S' 2>/dev/null | tail -n 200)"
    blob="$ui
$lc"
    err="ok"; id="na"
    if printf '%s' "$blob" | grep -qiE 'CANNOT_ATTEST_IDS|internal Keystore code: -66|Unable to attest device ids|declared to have ID attestation'; then
        err="CANNOT_ATTEST_IDS"; id="fail"
    elif printf '%s' "$blob" | grep -qiE 'declared to have StrongBox support, but it is currently unavailable'; then
        err="strongbox"
    elif printf '%s' "$lc" | grep -qiE 'Do attestation error'; then
        err="attesterr"
    fi
    boot="unknown"
    if   printf '%s' "$ui" | grep -qiE 'Bootloader is locked'; then boot="locked"
    elif printf '%s' "$ui" | grep -qiE 'Bootloader is unlocked|Root of trust set by end user'; then boot="unlocked"; fi
    root="unknown"
    if   printf '%s' "$ui" | grep -qiE 'Google hardware attestation root'; then root="google-hw"
    elif printf '%s' "$ui" | grep -qiE 'Google remote key provisioning'; then root="rkp"
    elif printf '%s' "$ui" | grep -qiE 'Knox attestation root'; then root="knox"
    elif printf '%s' "$ui" | grep -qiE 'OEM root certificate'; then root="oem"
    elif printf '%s' "$ui" | grep -qiE 'AOSP software attestation root'; then root="aosp-sw"
    elif printf '%s' "$ui" | grep -qiE 'not trusted|Unknown root certificate'; then root="untrusted"; fi
    lvl="none"
    if   printf '%s' "$ui" | grep -qiE 'Security level: *StrongBox'; then lvl="StrongBox"
    elif printf '%s' "$ui" | grep -qiE 'Security level: *TrustedEnvironment'; then lvl="TEE"
    elif printf '%s' "$ui" | grep -qiE 'Security level: *Software'; then lvl="Software"; fi
    if [ "$id" = "na" ] && printf '%s' "$ui" | grep -qiE 'text="(serial|IMEI|MEID)"'; then id="pass"; fi
    echo "KA $boot $root $lvl $id $err"
}

# ---------------------------------------------------------------------------------------------
# build the sweep dimensions (tee x provider x keybox x pif x patch)
# ---------------------------------------------------------------------------------------------
build_dims() {
    if [ -n "$DEVICES" ]; then DEV_LIST="$DEVICES"
    elif [ "$LIVE_DEVICES" = 1 ]; then
        log "[i] Запрашиваю живой список Pixel (pif_devices.sh list --fresh)…"
        sh "$MOD/features/pif_devices.sh" list --fresh >/dev/null 2>&1
        DEV_LIST="$(grep -o '"product":"[^"]*"' "$MOD/webroot/json/pif_devices.json" 2>/dev/null | sed 's/.*:"//;s/"//' | tr '\n' ' ')"
        [ -n "$DEV_LIST" ] || { log "[!] Живой список пуст — беру встроенный пул."; DEV_LIST="$DEVICES_DEFAULT"; }
    else DEV_LIST="$DEVICES_DEFAULT"; fi
    DEV_FILTERED=""
    for d in $DEV_LIST; do
        blocked=0; for b in $BLOCK_PRODUCTS; do [ "$d" = "$b" ] && blocked=1; done
        [ "$blocked" = 1 ] && { log "[i] Исключён $d ($(model_of "$d"))"; continue; }
        DEV_FILTERED="$DEV_FILTERED $d"
    done
    DEV_LIST="keep$DEV_FILTERED"

    [ -n "$PATCHES" ] && PATCH_LIST="$PATCHES" || PATCH_LIST="$PATCHES_DEFAULT"

    KB_LIST=""
    [ "$KEEP_KEYBOX" = 1 ] && KB_LIST="keep"
    if [ -n "$KBDIR" ]; then
        if [ -d "$KBDIR" ]; then
            for f in "$KBDIR"/*.xml; do [ -f "$f" ] && KB_LIST="$KB_LIST
$f"; done
        else log "[!] Каталог кейбоксов не найден: $KBDIR"; fi
    fi
    [ -n "$KB_LIST" ] || KB_LIST="keep"

    # generate-mode (teeBroken) + spoofProvider dimensions. Known-good first
    # (teeBroken on, spoofProvider 0) so the very first combo is the proven setup.
    if   [ -n "$TEE_PIN" ];   then TEE_LIST="$TEE_PIN"
    elif [ "$SWEEP_TEE" = 1 ]; then TEE_LIST="on off"
    else TEE_LIST="$TEE_DEFAULT"; fi
    if   [ -n "$PROV_PIN" ];       then PROV_LIST="$PROV_PIN"
    elif [ "$SWEEP_PROVIDER" = 1 ]; then PROV_LIST="0 1"
    else PROV_LIST="$PROV_DEFAULT"; fi

    KBFILE="$OUTDIR/.kblist"
    printf '%s\n' "$KB_LIST" | grep -v '^[[:space:]]*$' > "$KBFILE"
}

is_green() {  # $1 basic $2 device $3 strong -> 0 if all Pass
    [ "$1" = Pass ] && [ "$2" = Pass ] && [ "$3" = Pass ]
}

# ---------------------------------------------------------------------------------------------
# inner sweep for ONE engine (reboot-free). Sets SOLVE_GREEN=1 and returns 0 on a stop-condition.
# Uses globals: CSV, DEV_LIST, PATCH_LIST, KBFILE, INTERVAL, SETTLE, DEADLINE, IDX, KA_ON, WANT_ID
# ---------------------------------------------------------------------------------------------
SOLVE_GREEN=0
inner_sweep() {
    eng="$1"; STOP=0
    # generate-mode (teeBroken) only affects trickystore; keep it neutral ("na")
    # for other engines so apply_tee does not touch their config.
    if [ "$eng" = "trickystore" ]; then TEE_EFF="$TEE_LIST"; else TEE_EFF="na"; fi
    for tee in $TEE_EFF; do
      [ "$STOP" = 1 ] && break
      for prov in $PROV_LIST; do
        [ "$STOP" = 1 ] && break
        for dev in $DEV_LIST; do
            [ "$STOP" = 1 ] && break
            for patch in $PATCH_LIST; do
                [ "$STOP" = 1 ] && break
                while IFS= read -r kb; do
                    [ -n "$kb" ] || continue
                    now="$(date +%s 2>/dev/null || echo 0)"
                    if [ "$DEADLINE" -gt 0 ] && [ "$now" -ge "$DEADLINE" ] 2>/dev/null; then
                        log "[i] Достигнут лимит времени — останавливаю прогон этого движка."; STOP=1; break
                    fi
                    IDX=$((IDX+1))
                    kbshort="$kb"; [ "$kb" != "keep" ] && kbshort="$(basename "$kb")"
                    cmeta="tee=$tee prov=$prov"
                    label="#$IDX  движок=$eng / $(model_of "$dev") / патч=$patch / kb=$kbshort / $cmeta"
                    log ""; log ">>> $label"
                    [ "$DRYRUN" = 1 ] && continue

                    kb_ok=1; apply_keybox "$kb" || kb_ok=0
                    if [ "$kb_ok" = 0 ]; then
                        printf '%s,%s,%s,%s,%s,%s,%s,,,,,,,,,,%s\n' "$(date +%H:%M:%S)" "$IDX" "$eng" "$dev" "$(model_of "$dev")" "$patch" "$kbshort" "$cmeta | keybox_import_failed" >> "$CSV"
                        continue
                    fi
                    apply_device "$dev"; apply_patch "$patch"
                    # Set generate-mode + provider AFTER device/patch (which rewrite the
                    # PIF prop) so this combo's values are the ones in effect.
                    apply_tee "$tee"; apply_provider "$prov"
                    if [ "$USE_RITUAL" = 1 ]; then sh "$MOD/action.sh" >/dev/null 2>&1; apply_tee "$tee"; apply_provider "$prov"; else refresh_gms; fi
                    lsr="$(local_strong)"; kbf="$(kb_local_flags)"
                    log "    локальный strong_ready=${lsr:-?} (keybox: $kbf) ; жду ${SETTLE}с переаттестации…"
                    sleep "$SETTLE"

                    res="$(check_pi)"
                    case "$res" in *TOO_MANY_REQUESTS*) log "    [!] TOO_MANY_REQUESTS — пауза 90с и повтор"; sleep 90; res="$(check_pi)" ;; esac
                    verb="?"; verd="?"; vers="?"; note=""
                    case "$res" in
                        OK\ *)
                            verb="$(echo "$res" | cut -d' ' -f2)"; verd="$(echo "$res" | cut -d' ' -f3)"; vers="$(echo "$res" | cut -d' ' -f4)"
                            log "    PI  basic=$verb device=$verd STRONG=$vers"
                            ;;
                        *) note="$(echo "$res" | cut -d' ' -f2-)"; log "    PI ошибка: ${note:-?}" ;;
                    esac
                    kbcls="$(classify_kb "$kbf" "$verb" "$verd" "$vers")"
                    case "$kbcls" in SERVER-BLOCKED) log "    keybox $kbshort: СЕРВЕРНЫЙ БЛОК (локально годен, Google отклонил DEVICE)" ;; *) log "    keybox $kbshort: $kbcls" ;; esac

                    ka="$(check_ka)"
                    ka_boot="$(echo "$ka" | cut -d' ' -f2)"; ka_root="$(echo "$ka" | cut -d' ' -f3)"
                    ka_lvl="$(echo "$ka" | cut -d' ' -f4)"; ka_id="$(echo "$ka" | cut -d' ' -f5)"; ka_err="$(echo "$ka" | cut -d' ' -f6)"
                    [ "$KA_ON" = 1 ] && log "    KA  bootloader=$ka_boot  root=$ka_root  уровень=$ka_lvl  id-attest=$ka_id  (${ka_err})"

                    printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
                        "$(date +%H:%M:%S)" "$IDX" "$eng" "$dev" "$(model_of "$dev")" "$patch" "$kbshort" \
                        "$verb" "$verd" "$vers" "$ka_boot" "$ka_root" "$ka_lvl" "$ka_id" "$ka_err" "${lsr:-}" "$cmeta | kb:$kbcls${note:+ | $note}" >> "$CSV"

                    # stop conditions
                    if is_green "$verb" "$verd" "$vers"; then
                        if [ "$WANT_ID" = 1 ] && [ "$ka_id" != "pass" ]; then
                            log "    3 зелёных PI есть, но ID-аттестация ключа не прошла (нужно --want-id-attest=выполнено) — ищу дальше."
                        else
                            log "    *** 3 ЗЕЛЁНЫЕ ГАЛОЧКИ: $label ***"
                            persist_combo_cfg "$tee" "$prov"
                            SOLVE_GREEN=1; STOP=1; break
                        fi
                    elif [ "$STOP_ON_STRONG" = 1 ] && [ "$vers" = Pass ]; then
                        log "    *** STRONG=Pass (stop-on-strong): $label ***"
                        persist_combo_cfg "$tee" "$prov"; SOLVE_GREEN=1; STOP=1; break
                    fi

                    now="$(date +%s 2>/dev/null || echo 0)"
                    if [ "$DEADLINE" -gt 0 ] && [ "$now" -ge "$DEADLINE" ] 2>/dev/null; then STOP=1; break; fi
                    log "    пауза ${INTERVAL}с…"; sleep "$INTERVAL"
                done < "$KBFILE"
            done
        done
      done
    done
    [ "$SOLVE_GREEN" = 1 ] && return 0 || return 1
}

# ---------------------------------------------------------------------------------------------
# boot hooks (auto-installed for --solve; removed when the sweep ends)
# ---------------------------------------------------------------------------------------------
install_hooks() {
    mkdir -p "$SVC_D" "$PFS_D" 2>/dev/null
    cat > "$RESUMER" <<'RESUMER_EOF'
#!/system/bin/sh
# KRINTEGRITY sweep-solver boot resumer (auto-installed; removed when the sweep ends).
STATE=/data/adb/krintegrity_sweep
TUNER="$STATE/tuner.sh"
[ -f "$STATE/state" ] || exit 0
[ -f "$TUNER" ] || exit 0
st=$(sed -n 's/^status=//p' "$STATE/state" | head -n1)
case "$st" in booting|running) ;; *) exit 0 ;; esac
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != 1 ] && [ $i -lt 120 ]; do sleep 2; i=$((i+1)); done
( sh "$TUNER" --resume >> "$STATE/resume.log" 2>&1 & )
exit 0
RESUMER_EOF
    chmod 0755 "$RESUMER" 2>/dev/null
    cat > "$GUARD" <<'GUARD_EOF'
#!/system/bin/sh
# KRINTEGRITY sweep-solver boot watchdog: auto-revert the engine if a switch bootloops.
STATE=/data/adb/krintegrity_sweep
S="$STATE/state"
[ -f "$S" ] || exit 0
st=$(sed -n 's/^status=//p' "$S" | head -n1)
[ "$st" = booting ] || exit 0
pend=$(sed -n 's/^pending_engine=//p' "$S" | head -n1)
base=$(sed -n 's/^baseline_engine=//p' "$S" | head -n1)
att=$(sed -n 's/^boot_attempts=//p' "$S" | head -n1); att=${att:-0}; att=$((att+1))
if grep -q '^boot_attempts=' "$S"; then sed -i "s/^boot_attempts=.*/boot_attempts=$att/" "$S" 2>/dev/null; else echo "boot_attempts=$att" >> "$S"; fi
if [ "$att" -ge 3 ]; then
    [ -n "$base" ] && printf '%s' "$base" > /data/adb/krintegrity/config/val/keystore_manager.val 2>/dev/null
    echo "$(date 2>/dev/null) bootloop on '$pend' -> reverted engine to '$base' (attempt $att)" >> "$STATE/events.log" 2>/dev/null
    if grep -q '^status=' "$S"; then sed -i "s/^status=.*/status=aborted_bootloop/" "$S" 2>/dev/null; fi
    rm -f /data/adb/service.d/krintegrity_sweep_resume.sh /data/adb/post-fs-data.d/krintegrity_sweep_guard.sh 2>/dev/null
fi
exit 0
GUARD_EOF
    chmod 0755 "$GUARD" 2>/dev/null
}
remove_hooks() { rm -f "$RESUMER" "$GUARD" 2>/dev/null; }

do_reboot() { sync 2>/dev/null; log "[i] Перезагружаюсь… введи пароль — я продолжу сам."; svc power reboot 2>/dev/null || reboot 2>/dev/null; sleep 60; }

# ---------------------------------------------------------------------------------------------
# summary
# ---------------------------------------------------------------------------------------------
summary() {
    [ -f "$CSV" ] || return 0
    log ""; log "========================================================"; log " ИТОГ"; log "========================================================"
    TOTAL=$(( $(grep -c . "$CSV" 2>/dev/null || echo 1) - 1 ))
    SP="$(tail -n +2 "$CSV" 2>/dev/null | cut -d, -f10 | grep -c '^Pass$')"
    DP="$(tail -n +2 "$CSV" 2>/dev/null | cut -d, -f9 | grep -c '^Pass$')"
    log "Проверено: $TOTAL   STRONG=Pass: $SP   DEVICE=Pass: $DP"
    log "Полный отчёт (CSV): $CSV"
    log ""; log "--- 3 ЗЕЛЁНЫЕ (BASIC+DEVICE+STRONG = Pass) ---"
    tail -n +2 "$CSV" 2>/dev/null | while IFS=, read -r ts idx eng dv md pt kb vb vd vs kab kar kal kai kae lsr nt; do
        [ "$vb" = Pass ] && [ "$vd" = Pass ] && [ "$vs" = Pass ] && echo "   движок=$eng  |  $md  |  патч=$pt  |  kb=$kb  |  KA=$kab/$kar/$kal"
    done
    [ "${SP:-0}" -gt 0 ] 2>/dev/null || log "   (ни одной — смотри Key Attestation ниже и полный CSV)"
    log ""; log "--- Key Attestation: bootloader=locked + доверенный root ---"
    tail -n +2 "$CSV" 2>/dev/null | while IFS=, read -r ts idx eng dv md pt kb vb vd vs kab kar kal kai kae lsr nt; do
        [ "$kab" = locked ] && case "$kar" in google-hw|rkp|knox|oem) echo "   движок=$eng  |  $md  |  kb=$kb  |  root=$kar  |  уровень=$kal  |  id=$kai" ;; esac
    done
    log "   (bootloader=locked + google-hw/rkp root = нормальная аттестация ключа проходит — зависит от keybox)"
    log ""; log "--- Key Attestation: ID-аттестация ключа прошла (serial/IMEI) ---"
    tail -n +2 "$CSV" 2>/dev/null | while IFS=, read -r ts idx eng dv md pt kb vb vd vs kab kar kal kai kae lsr nt; do
        [ "$kai" = pass ] && echo "   движок=$eng  |  $md  |  kb=$kb  |  root=$kar  |  уровень=$kal"
    done
    log "   (пусто = строгая привязка device-ID (serial/IMEI) не прошла ни на одной комбинации — это"
    log "    самый трудный под-случай спуфа, см. задачу RKP-привязки; на bootloader/root он не влияет)"
    log ""; log "--- Keybox: серверный блок (локально STRONG-ready, но Google даёт DEVICE=Fail) ---"
    tail -n +2 "$CSV" 2>/dev/null | while IFS=, read -r ts idx eng dv md pt kb vb vd vs kab kar kal kai kae lsr nt; do
        [ "$lsr" = true ] && [ "$vd" = Fail ] && [ "$vb" = Pass ] && echo "   kb=$kb  |  движок=$eng  |  локально годен, Google отклонил DEVICE → СЕРВЕРНЫЙ БЛОК"
    done | sort -u | while IFS= read -r _l; do log "$_l"; done
    log "   (если здесь есть строки — эти keybox Google блокирует на своей стороне, хотя в публичном"
    log "    списке отзыва их нет; это упор в ИСТОЧНИК keybox, а не в настройки — нужен приватный)"
}

# Per-keybox roll-up for --check-keyboxes. $1 = roll file with lines "kbshort|class".
kb_summary() {
    _ks_f="$1"
    log ""; log "========================================================"
    log " ИТОГ: keybox и серверный блок"
    log "========================================================"
    [ -s "$_ks_f" ] || { log "   (не было .xml-кейбоксов для проверки — добавь --keybox-dir DIR)"; return 0; }
    _ks_work=0; _ks_block=0; _ks_dead=0; _ks_nov=0; _ks_basic_any=0
    while IFS='|' read -r _kb _cls; do
        [ -n "$_kb" ] || continue
        case "$_cls" in
            works-*)            _ks_work=$((_ks_work+1));  _ks_basic_any=1; log "   ✅ $_kb — $_cls (Google принимает)" ;;
            SERVER-BLOCKED)     _ks_block=$((_ks_block+1)); _ks_basic_any=1; log "   ⛔ $_kb — локально годен, Google отклонил DEVICE → СЕРВЕРНЫЙ БЛОК" ;;
            rejected)           _ks_block=$((_ks_block+1)); _ks_basic_any=1; log "   ⛔ $_kb — Google отклонил (локально не STRONG-ready)" ;;
            rejected-noBASIC)   _ks_nov=$((_ks_nov+1)); log "   ❓ $_kb — DEVICE=Fail, но и BASIC не прошёл (среда/кэш, не сам keybox)" ;;
            dead:*|soft-banned) _ks_dead=$((_ks_dead+1)); log "   ❌ $_kb — $_cls (мёртв локально ещё до Google)" ;;
            import-failed)      _ks_dead=$((_ks_dead+1)); log "   ❌ $_kb — импорт отклонён (битый или не keybox)" ;;
            no-verdict)         _ks_nov=$((_ks_nov+1)); log "   ❓ $_kb — вердикт не прочитан (чекер/движок/кэш)" ;;
            *)                  log "   ? $_kb — $_cls" ;;
        esac
    done < "$_ks_f"
    log ""
    if [ "$_ks_work" -gt 0 ]; then
        log "[=>] Есть рабочий keybox ($_ks_work шт.) — выбери его в WebUI (Keybox)."
    elif [ "$_ks_basic_any" = 0 ]; then
        log "[=>] Ни одного живого вердикта. Сначала: перезагрузи телефон, открой чекер вручную,"
        log "     проверь интернет и запускай из Termux (не из терминала менеджера). Затем повтори."
    elif [ "$_ks_block" -gt 0 ]; then
        log "[=>] Рабочих нет: keybox либо мертвы, либо заблокированы Google на стороне сервера."
        log "     Это упор в ИСТОЧНИК keybox — публичные (TAKR и т.п.) Google блокирует серверно,"
        log "     даже когда их нет в публичном списке отзыва. Нужен приватный аппаратный keybox."
    else
        log "[=>] Рабочего keybox нет — смотри статусы выше и CSV."
    fi
    unset _ks_f _ks_work _ks_block _ks_dead _ks_nov _ks_basic_any _kb _cls
}

# --check-keyboxes: test EACH keybox for a Google server-side block on the CURRENT engine, no
# reboots. Per keybox: import -> fresh re-attestation -> ONE live PI check -> classify. Restores the
# original keybox at the end. Answers "which of my keyboxes does Google actually accept right now".
check_keyboxes_mode() {
    [ -n "$CURENG" ] || CURENG="$(current_active_engine)"
    build_dims
    CSV="$OUTDIR/keybox-check-$STAMP.csv"
    echo "ts,keybox,local,basic,device_v,strong,verdict" > "$CSV"
    _ckroll="$OUTDIR/.kbroll-$STAMP"; : > "$_ckroll"
    log "========================================================"
    log " KRINTEGRITY — проверка keybox на СЕРВЕРНЫЙ блок"
    log " движок: $CURENG (текущий, без ребутов)   csv: $CSV"
    log "========================================================"
    log "[i] Для каждого keybox: импорт → свежая переаттестация (gms --refresh) → одна живая"
    log "    проверка Play Integrity → вердикт. Исходный keybox вернётся в конце."
    log "[i] Телефон РАЗБЛОКИРОВАН, с интернетом; чекер $PI_PKG установлен; лучше запускать из Termux."
    log "Кейбоксы:"; while IFS= read -r k; do [ -n "$k" ] && { [ "$k" = keep ] && log "   - текущий (установленный)" || log "   - $k"; }; done < "$KBFILE"
    [ "$LIST_ONLY" = 1 ] && exit 0
    [ -n "$SH_PFX" ] || log "[!] shell-uid недоступен — UI-проверка может не прочитать чекер."
    [ "$DRYRUN" != 1 ] && anim_off
    snapshot_keybox
    while IFS= read -r kb; do
        [ -n "$kb" ] || continue
        if [ "$kb" = "keep" ]; then kbshort="текущий"; else kbshort="$(basename "$kb")"; fi
        log ""; log ">>> keybox: $kbshort"
        [ "$DRYRUN" = 1 ] && continue
        if ! apply_keybox "$kb"; then
            printf '%s,%s,import-failed,,,,import-failed\n' "$(date +%H:%M:%S)" "$kbshort" >> "$CSV"
            printf '%s|import-failed\n' "$kbshort" >> "$_ckroll"
            continue
        fi
        lsr="$(local_strong)"; kbf="$(kb_local_flags)"
        log "    локально: $kbf (strong_ready=${lsr:-?})"
        refresh_gms; sleep "$SETTLE"
        res="$(check_pi)"
        case "$res" in *TOO_MANY_REQUESTS*) log "    [!] TOO_MANY_REQUESTS — пауза 90с и повтор"; sleep 90; res="$(check_pi)" ;; esac
        verb="?"; verd="?"; vers="?"
        case "$res" in
            OK\ *) verb="$(echo "$res"|cut -d' ' -f2)"; verd="$(echo "$res"|cut -d' ' -f3)"; vers="$(echo "$res"|cut -d' ' -f4)"
                   log "    PI  basic=$verb device=$verd STRONG=$vers" ;;
            *)     log "    PI ошибка: $(echo "$res"|cut -d' ' -f2-)" ;;
        esac
        cls="$(classify_kb "$kbf" "$verb" "$verd" "$vers")"
        log "    ВЕРДИКТ: $cls"
        printf '%s,%s,%s,%s,%s,%s,%s\n' "$(date +%H:%M:%S)" "$kbshort" "$kbf" "$verb" "$verd" "$vers" "$cls" >> "$CSV"
        printf '%s|%s\n' "$kbshort" "$cls" >> "$_ckroll"
        sleep "$INTERVAL"
    done < "$KBFILE"
    restore_keybox
    kb_summary "$_ckroll"
    rm -f "$_ckroll" 2>/dev/null
    log ""; log "Готово."
    exit 0
}

# ---------------------------------------------------------------------------------------------
# --abort
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "abort" ]; then
    base="$(st_get baseline_engine)"
    remove_hooks
    if [ -n "$base" ]; then set_engine "$base"; log "[i] Движок возвращён на '$base' (применится после перезагрузки)."; fi
    restore_keybox
    st_set status aborted
    log "[i] Решатель прерван. Состояние: $STATE/state. Для полной очистки: rm -rf $STATE"
    exit 0
fi

# ---------------------------------------------------------------------------------------------
# --verdict  (one live reading, no setting is touched)
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "verdict" ]; then
    rm -f "$OUTDIR"/dump-* "$OUTDIR"/shot-* "$OUTDIR"/tuner-* 2>/dev/null
    POLL_MAX=60; _v="ERR no_app"
    # Every checker has its own daily limit at Google: when one gives no answer, the other is asked.
    for PI_PKG in gr.nikolasspyr.integritycheck com.henrikherzig.playintegritychecker; do
        pm path "$PI_PKG" >/dev/null 2>&1 || continue
        PI_ACT="$PI_PKG/.MainActivity"; UI_VIEWS=0
        am force-stop "$PI_PKG" >/dev/null 2>&1    # marks of an earlier check must not be read as new
        _v="$(check_pi | tail -n1)"
        case "$_v" in OK*|*pi_nowin) break ;; esac
    done
    echo "VERDICT $_v"
    inject "keyevent KEYCODE_HOME"
    exit 0
fi

# ---------------------------------------------------------------------------------------------
# --diag  (single verbose pass: why won't it tap Check?)
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "diag" ]; then
    log "===== ДИАГНОСТИКА нажатия Check ====="
    log "[i] shell-uid prefix: ${SH_PFX:-<нет — input под root>}"
    for p in "su 2000 -c" "su shell -c" "su -u 2000 -c"; do
        log "    кандидат [$p] -> uid $($p 'id -u' 2>/dev/null || echo '-')"
    done
    log "[i] PI checker ($PI_PKG) установлен: $(pm path "$PI_PKG" >/dev/null 2>&1 && echo да || echo НЕТ)"
    log "[i] Вывожу $PI_PKG на передний план (до 30с)…"
    if ensure_foreground "$PI_PKG" "$PI_ACT" 30; then log "    foreground: OK"; else log "    foreground: FAIL (экран заблокирован / приложение не ставится поверх?)"; fi
    if dump_ui "$PI_PKG"; then
        log "    uiautomator dump: OK ($(wc -c < "$UIXML" 2>/dev/null) байт, <hierarchy>: $(grep -c '<hierarchy' "$UIXML" 2>/dev/null))"
    else
        log "    uiautomator dump: FAIL — иерархии нет (ColorOS мог заблокировать dump). Без дампа тапать некуда."
    fi
    log "    пакеты в дампе: $(grep -o 'package="[^"]*"' "$UIXML" 2>/dev/null | sort -u | head -n6 | tr '\n' ' ')"
    raw="$(grep -o '<node[^>]*check_btn[^>]*>' "$UIXML" 2>/dev/null | head -n1)"
    log "    узел check_btn по resource-id: ${raw:-<НЕ НАЙДЕН>}"
    c="$(find_check)"
    log "    find_check -> центр кнопки: ${c:-<ничего не нашёл>}"
    log "    кликабельные узлы в дампе (до 8):"
    tr '>' '\n' < "$UIXML" > "$UILINES" 2>/dev/null
    grep 'clickable="true"' "$UILINES" 2>/dev/null | head -n8 | while IFS= read -r ln; do
        rid="$(printf '%s' "$ln" | sed -n 's/.*\(resource-id="[^"]*"\).*/\1/p')"
        txt="$(printf '%s' "$ln" | sed -n 's/.*\(text="[^"]*"\).*/\1/p')"
        bn="$(printf '%s'  "$ln" | sed -n 's/.*\(bounds="[^"]*"\).*/\1/p')"
        log "        ${rid:-(без id)} ${txt} ${bn}"
    done
    if [ -n "$c" ]; then
        pre="$(icon_desc 'basic_integrity_icon'):$(dialog_present && echo dlg || echo nodlg)"
        log "[i] basic-иконка/диалог ДО тапа: $pre"
        log "[i] Тап через shell-uid [${SH_PFX:-root}] по ($c)…"
        out="$(as_shell "input tap $c" 2>&1)"; log "    код выхода: $?  ${out:+вывод: $out}"
        sleep 4; dump_ui "$PI_PKG" 2>/dev/null
        post="$(icon_desc 'basic_integrity_icon'):$(dialog_present && echo dlg || echo nodlg)"
        log "[i] basic-иконка/диалог ПОСЛЕ тапа: $post  (изменилось/появился диалог => тап СРАБОТАЛ)"
        log "[i] Контрольный тап под root…"
        out2="$(eval "input tap $c" 2>&1)"; log "    код выхода: $?  ${out2:+вывод: $out2}"
        sleep 4; dump_ui "$PI_PKG" 2>/dev/null
        log "[i] basic-иконка/диалог после root-тапа: $(icon_desc 'basic_integrity_icon'):$(dialog_present && echo dlg || echo nodlg)"
    else
        log "[!] Кнопка не найдена — тапать нечего. Смотри список кликабельных узлов выше и дамп."
    fi
    save_dump diag
    log ""
    log "[i] Готово. Пришли мне ВЕСЬ этот вывод и файлы:"
    log "    $OUTDIR/dump-diag-$STAMP.xml  и  $OUTDIR/shot-diag-$STAMP.png"
    exit 0
fi

# ---------------------------------------------------------------------------------------------
# preflight: PI checker must be installed to measure anything
# ---------------------------------------------------------------------------------------------
if ! pm path "$PI_PKG" >/dev/null 2>&1; then
    log "[!] Приложение '$PI_PKG' (Play Integrity API Checker) не установлено."
    log "    Поставь его (Play Store / APKMirror) и запусти снова."
    [ "$LIST_ONLY" = 1 ] || [ "$DRYRUN" = 1 ] || die "нет приложения-чекера"
fi

AVAIL="$(available_engines | tr '\n' ' ')"
CURENG="$(current_active_engine)"

# ---------------------------------------------------------------------------------------------
# --check-keyboxes  (test each keybox for a Google SERVER-SIDE block; current engine, no reboots)
# ---------------------------------------------------------------------------------------------
[ "$MODE" = "checkkb" ] && check_keyboxes_mode

# ---------------------------------------------------------------------------------------------
# RESUME (called by the boot hook after a reboot)
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "resume" ]; then
    [ -f "$STATE/state" ] || die "нет состояния для --resume"
    CSV="$(st_get csv)"; [ -n "$CSV" ] || CSV="$OUTDIR/results-resume.csv"
    DEADLINE="$(st_get deadline_epoch)"; DEADLINE="${DEADLINE:-0}"
    IDX="$(st_get idx)"; IDX="${IDX:-0}"
    # restore the sweep dimensions saved at SOLVE init, BEFORE build_dims reads them,
    # so every engine reached after a reboot honours the original --sweep-*/--tee/--provider.
    SWEEP_TEE="$(st_get sweep_tee)"; SWEEP_TEE="${SWEEP_TEE:-0}"
    SWEEP_PROVIDER="$(st_get sweep_provider)"; SWEEP_PROVIDER="${SWEEP_PROVIDER:-0}"
    TEE_PIN="$(st_get tee_pin)"
    PROV_PIN="$(st_get prov_pin)"
    log "[i] Возобновление после перезагрузки."
    anim_off
    build_dims
    # fall through to the shared solver loop (it waits for unlock right before it needs the UI)
fi

# ---------------------------------------------------------------------------------------------
# SOLVE init (first run)
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "solve" ]; then
    SELF="$(readlink -f "$0" 2>/dev/null || echo "$0")"
    [ -f "$SELF" ] || die "не удаётся найти себя ($0) — запусти с АБСОЛЮТНЫМ путём для --solve"
    cp "$SELF" "$TUNER_COPY" 2>/dev/null || die "не удалось скопировать скрипт в $TUNER_COPY (нужен для возобновления)"
    chmod 0755 "$TUNER_COPY" 2>/dev/null

    # engine order: --engines (filtered to available) else available with current first
    ENG_ORDER=""
    if [ -n "$ENGINES" ]; then
        for e in $ENGINES; do case " $AVAIL " in *" $e "*) ENG_ORDER="$ENG_ORDER $e" ;; *) log "[!] Движок '$e' недоступен — пропускаю." ;; esac; done
    else
        ENG_ORDER=" $CURENG"
        for e in $AVAIL; do [ "$e" != "$CURENG" ] && ENG_ORDER="$ENG_ORDER $e"; done
    fi
    ENG_ORDER="$(echo "$ENG_ORDER" | sed 's/^ *//;s/  */ /g')"
    [ -n "$ENG_ORDER" ] || die "нет доступных движков для перебора"

    CSV="$OUTDIR/results-$STAMP.csv"
    echo "ts,idx,engine,device,model,patch,keybox,basic,device_v,strong,ka_boot,ka_root,ka_level,ka_id,ka_err,local_strong_ready,note" > "$CSV"
    START="$(date +%s 2>/dev/null || echo 0)"
    DEADLINE=$(( START + MAX_MIN * 60 )); [ "$MAX_MIN" -le 0 ] 2>/dev/null && DEADLINE=0
    IDX=0

    : > "$STATE/state"
    st_set status running
    st_set engines "$ENG_ORDER"
    st_set baseline_engine "$CURENG"
    st_set pending_engine ""
    st_set boot_attempts 0
    st_set csv "$CSV"
    st_set deadline_epoch "$DEADLINE"
    st_set idx "$IDX"
    # sweep dimensions must survive the engine-switch reboots, else resume rebuilds
    # them from defaults and only the first engine honours --sweep-*/--tee/--provider.
    st_set sweep_tee "$SWEEP_TEE"
    st_set sweep_provider "$SWEEP_PROVIDER"
    st_set tee_pin "$TEE_PIN"
    st_set prov_pin "$PROV_PIN"

    snapshot_keybox
    install_hooks
    anim_off
    build_dims

    log "========================================================"
    log " KRINTEGRITY sweep-solver (--solve)"
    log " движки: $ENG_ORDER   (текущий: $CURENG)"
    log " KA-проверка: $([ "$KA_ON" = 1 ] && echo вкл || echo выкл)   цель: 3 зелёных PI$([ "$WANT_ID" = 1 ] && echo " + ID-attest")"
    log " csv: $CSV   state: $STATE"
    log "========================================================"
    log "Отпечатки:"; for d in $DEV_LIST; do log "   - $d ($(model_of "$d"))"; done
    log "Патчи: $PATCH_LIST"
    log "Кейбоксы:"; grep -c . "$KBFILE" >/dev/null 2>&1 && while IFS= read -r k; do [ -n "$k" ] && log "   - $k"; done < "$KBFILE"
    [ "$LIST_ONLY" = 1 ] && exit 0
    [ -n "$SH_PFX" ] && log "[i] input через shell-uid ($SH_PFX)" || log "[i] shell-uid недоступен — input под root"
fi

# ---------------------------------------------------------------------------------------------
# SOLVER LOOP (shared by solve + resume) — a state machine that survives reboots
# ---------------------------------------------------------------------------------------------
if [ "$MODE" = "solve" ] || [ "$MODE" = "resume" ]; then
    while :; do
        engq="$(st_get engines)"
        eng="$(echo "$engq" | cut -d' ' -f1)"
        [ -n "$eng" ] || { st_set status done; break; }
        now="$(date +%s 2>/dev/null || echo 0)"
        if [ "$DEADLINE" -gt 0 ] && [ "$now" -ge "$DEADLINE" ] 2>/dev/null; then
            log "[i] Исчерпан лимит времени — завершаю решатель."; st_set status done; break
        fi
        active="$(current_active_engine)"
        if [ "$active" != "$eng" ]; then
            # bound reboots per engine: an engine that boots fine but never becomes active must not loop
            tries="$(st_get "try_$eng")"; tries="${tries:-0}"
            if [ "$tries" -ge 2 ] 2>/dev/null; then
                log "[!] Движок '$eng' не активируется после перезагрузки (попыток: $tries) — пропускаю."
                rest="$(echo "$engq" | cut -d' ' -f2-)"; [ "$rest" = "$engq" ] && rest=""
                st_set engines "$rest"; continue
            fi
            st_set "try_$eng" "$((tries+1))"
            log "[i] Нужен движок '$eng' (сейчас '$active') — переключаю и перезагружаюсь."
            set_engine "$eng"
            st_set pending_engine "$eng"; st_set boot_attempts 0; st_set status booting; st_set idx "$IDX"
            install_hooks
            do_reboot
            exit 0   # the boot resumer re-launches us with --resume
        fi
        st_set status running; st_set pending_engine ""
        # wait for the screen to be unlocked — the checker cannot foreground over a secure keyguard
        if ! ensure_foreground "$PI_PKG" "$PI_ACT" 900; then
            log "[!] Экран не разблокирован — не могу проверять. Разблокируй и запусти снова: sh $TUNER_COPY --resume"
            exit 1
        fi
        log ""; log "===== Движок активен: $eng — перебираю keybox/pif/патч ====="
        SOLVE_GREEN=0
        inner_sweep "$eng"
        st_set idx "$IDX"
        if [ "$SOLVE_GREEN" = 1 ]; then
            st_set status done
            log ""; log "*** ГОТОВО: условие выполнено на движке '$eng'. Оставляю этот движок активным. ***"
            break
        fi
        # exhausted this engine -> pop it and continue (next one triggers a reboot at loop top)
        rest="$(echo "$engq" | cut -d' ' -f2-)"
        [ "$rest" = "$engq" ] && rest=""
        st_set engines "$rest"
        if [ -z "$rest" ]; then
            st_set status done
            log ""; log "[i] Все движки перебраны — 3 зелёных не достигнуто. Смотри CSV и ИТОГ ниже."
            # return to the baseline engine for a predictable daily state
            base="$(st_get baseline_engine)"
            [ -n "$base" ] && [ "$base" != "$(current_active_engine)" ] && { set_engine "$base"; log "[i] Движок возвращён на исходный '$base' (применится после перезагрузки)."; }
            break
        fi
    done
    remove_hooks
    if [ "$SOLVE_GREEN" = 1 ]; then
        log "[i] Рабочая комбинация найдена — оставляю её keybox активным."
    else
        restore_keybox
    fi
    summary
    log ""; log "Готово."
    exit 0
fi

# ---------------------------------------------------------------------------------------------
# PLAIN MODE (default) — current engine only, no reboots (backward compatible)
# ---------------------------------------------------------------------------------------------
build_dims
CSV="$OUTDIR/results-$STAMP.csv"
echo "ts,idx,engine,device,model,patch,keybox,basic,device_v,strong,ka_boot,ka_root,ka_level,ka_id,ka_err,local_strong_ready,note" > "$CSV"

log "========================================================"
log " KRINTEGRITY integrity tuner (обычный прогон, без ребутов)"
log " движок: $CURENG   лог: $LOG   csv: $CSV"
log " KA-проверка: $([ "$KA_ON" = 1 ] && echo вкл || echo выкл)"
log "========================================================"
log "Отпечатки:"; for d in $DEV_LIST; do log "   - $d ($(model_of "$d"))"; done
log "Патчи: $PATCH_LIST"
log "Генерация (teeBroken): $TEE_LIST   spoofProvider: $PROV_LIST"
log "Кейбоксы:"; while IFS= read -r k; do [ -n "$k" ] && log "   - $k"; done < "$KBFILE"
log "[i] Для полного решателя с перебором движков и ребутами: добавь --solve"
[ "$LIST_ONLY" = 1 ] && exit 0

NDEV="$(echo $DEV_LIST | wc -w)"; NPAT="$(echo $PATCH_LIST | wc -w)"; KBN="$(grep -c . "$KBFILE" 2>/dev/null || echo 1)"
NTEE=1; [ "$CURENG" = trickystore ] && NTEE="$(echo $TEE_LIST | wc -w)"; NPROV="$(echo $PROV_LIST | wc -w)"
log ""; log "[i] Комбинаций: ~$(( NTEE * NPROV * NDEV * NPAT * KBN )). Лимит: $MAX_MIN мин., пауза ${INTERVAL}с."
log "[i] Телефон должен быть РАЗБЛОКИРОВАН и с интернетом всё время работы."
[ -n "$SH_PFX" ] && log "[i] input через shell-uid ($SH_PFX)" || log "[i] shell-uid недоступен — input под root"
if [ "$DRYRUN" != 1 ]; then anim_off; [ "$ANIM_SAVED" = 1 ] && log "[i] Анимации временно отключены (восстановлю на выходе)."; fi

START="$(date +%s 2>/dev/null || echo 0)"; DEADLINE=$(( START + MAX_MIN * 60 )); [ "$MAX_MIN" -le 0 ] 2>/dev/null && DEADLINE=0
IDX=0; SOLVE_GREEN=0
snapshot_keybox
inner_sweep "$CURENG"
[ "$SOLVE_GREEN" = 1 ] || restore_keybox
summary
rm -f "$UIXML" "$UILINES" "$UILINES.in" "$PXRAW" "$KBFILE" 2>/dev/null
log ""; log "Готово."
exit 0
