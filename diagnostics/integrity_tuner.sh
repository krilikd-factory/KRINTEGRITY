#!/system/bin/sh
# integrity_tuner.sh — KRINTEGRITY on-device Play Integrity auto-tuner.
#
# Rotates KRINTEGRITY settings (Pixel fingerprint, security-patch date, keybox) and, after
# each change, drives the "Play Integrity API Checker" app (gr.nikolasspyr.integritycheck):
# taps Check, reads the real BASIC / DEVICE / STRONG verdict from the result icons, and
# records every combination so you can see which settings actually pass.
#
# IMPORTANT: KRINTEGRITY's own "verdict: STRONG" / strong_ready is only a LOCAL pre-check
# (keybox valid, not revoked, not expired). The ground truth is the checker app's verdict,
# produced by Google Play Services after a fresh attestation. This script trusts the app.
#
# WHERE TO RUN: on the phone itself, as root. Any of:
#   - Termux:            su -c 'sh /sdcard/integrity_tuner.sh'
#   - adb from a PC:     adb shell   then   su -c 'sh /sdcard/integrity_tuner.sh'
#   - KernelSU terminal: sh /sdcard/integrity_tuner.sh
# It re-execs itself through su if not already root.
#
# REQUIREMENTS: root; KRINTEGRITY installed; the checker app installed; the screen ON and
# UNLOCKED for the whole run (input taps need it). Needs network (the Integrity API is online).
# Uses only Android's own tools (uiautomator, input, am, pm, grep, sed) — no python, no PC.
#
# SAFETY: this only changes KRINTEGRITY settings you could change by hand in its WebUI, and
# runs the module's own feature scripts. It never touches anything outside the module's config,
# the TrickyStore files it already manages, and the checker app. It also sets the three developer
# animation scales to 0 for the run and restores them on exit, so the UI reads are reliable.
# Pixel 6a is always excluded
# (the user reports it is blocked). Engine switching (TrickyStore<->TEESim) needs a reboot and
# is intentionally NOT done here — set the engine once by hand, then run this.
#
# Results: /sdcard/krintegrity_tuner/results-<date>.csv  and  .../tuner.log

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
# constants (verified against KRINTEGRITY v2.2.0 source)
# ---------------------------------------------------------------------------------------------
MOD="/data/adb/modules/krintegrity"
CFG="$MOD/webroot/common/cfg.sh"
TS_SECPAT="/data/adb/tricky_store/security_patch.txt"
PKG="gr.nikolasspyr.integritycheck"
ACT="$PKG/.MainActivity"
# Dump target lives in /data/local/tmp (shell-owned, u:r:shell_data_file:s0): writing the UI dump
# to /sdcard from a root/su process goes through a different storage mount namespace, so
# `uiautomator dump` can report success yet leave an empty file (the classic "exit 0, empty file").
UIXML="/data/local/tmp/_ktuner_ui.$$.xml"
OUTDIR="/sdcard/krintegrity_tuner"

# Pixel fingerprint pool = KRINTEGRITY's own preferred list (lib/pif_preferred.sh), product ids
# of the form <codename>_beta. Pixel 6a (bluejay_beta) is deliberately omitted — it is blocked.
# Pixel 10/11 (first API >= 36) are omitted too: with a non-RKP keybox they tend to fail STRONG.
DEVICES_DEFAULT="oriole_beta raven_beta panther_beta cheetah_beta lynx_beta felix_beta tangorpro_beta shiba_beta husky_beta akita_beta tokay_beta caiman_beta komodo_beta comet_beta tegu_beta"
# Always-blocked product (never selected, even from a live list):
BLOCK_PRODUCTS="bluejay_beta"

# Security patches to try. device_default = TrickyStore's native "use the real build.prop patch".
PATCHES_DEFAULT="device_default 2026-12-05 2026-11-05"

# ---------------------------------------------------------------------------------------------
# options
# ---------------------------------------------------------------------------------------------
MAX_MIN=60          # stop after this many minutes
INTERVAL=20         # seconds to wait between checks (>=15 avoids TOO_MANY_REQUESTS)
SETTLE=9            # seconds to wait after gms restart before checking
POLL_MAX=75         # max seconds to wait for a verdict after tapping Check
DEVICES=""          # override device list (space-separated products); default = pool below
PATCHES=""          # override patch list; default = PATCHES_DEFAULT
KBDIR=""            # directory of keybox .xml files to try (each installed in turn)
KEEP_KEYBOX=1       # also test the currently-installed keybox ("keep")
LIVE_DEVICES=0      # fetch the live Pixel roster instead of the built-in pool
STOP_ON_STRONG=0    # stop at the first STRONG/Pass combination
USE_RITUAL=0        # apply via full action.sh instead of targeted feature scripts
DRYRUN=0
LIST_ONLY=0

usage() {
    cat <<EOF
integrity_tuner.sh — KRINTEGRITY Play Integrity auto-tuner (on-device, root)

Опции:
  --minutes N        лимит времени, мин (по умолчанию $MAX_MIN)
  --interval N       пауза между проверками, сек (по умолчанию $INTERVAL, не меньше 15)
  --settle N         ожидание после перезапуска GMS, сек (по умолчанию $SETTLE)
  --devices "a b"    свой список продуктов (напр. "panther_beta husky_beta"); иначе — пул модуля
  --live-devices     брать живой список Pixel (pif_devices.sh list), а не встроенный пул
  --patches "x y"    свой список патчей (device_default или даты YYYY-MM-DD)
  --keybox-dir DIR   каталог с .xml-кейбоксами — каждый ставится и проверяется по очереди
  --no-keep-keybox   не проверять текущий установленный кейбокс
  --stop-on-strong   остановиться на первой комбинации со STRONG=Pass
  --ritual           применять через полный action.sh (а не точечные feature-скрипты)
  --list             показать устройства/патчи/кейбоксы и выйти
  --dry-run          показать план комбинаций без применения и проверок
  -h, --help         эта справка

Pixel 6a (bluejay_beta) исключён всегда. Движок (TrickyStore/TEESim) не переключается
(требует ребут) — задай его заранее сам.

Примеры:
  su -c 'sh /sdcard/integrity_tuner.sh'
  su -c 'sh /sdcard/integrity_tuner.sh --keybox-dir /sdcard/keyboxes --minutes 90'
  su -c 'sh /sdcard/integrity_tuner.sh --devices "panther_beta husky_beta tokay_beta" --stop-on-strong'
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --minutes) MAX_MIN="$2"; shift 2 ;;
        --interval) INTERVAL="$2"; shift 2 ;;
        --settle) SETTLE="$2"; shift 2 ;;
        --devices) DEVICES="$2"; shift 2 ;;
        --live-devices) LIVE_DEVICES=1; shift ;;
        --patches) PATCHES="$2"; shift 2 ;;
        --keybox-dir) KBDIR="$2"; shift 2 ;;
        --no-keep-keybox) KEEP_KEYBOX=0; shift ;;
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
mkdir -p "$OUTDIR" 2>/dev/null
STAMP="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)"
LOG="$OUTDIR/tuner-$STAMP.log"
CSV="$OUTDIR/results-$STAMP.csv"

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
# preflight
# ---------------------------------------------------------------------------------------------
[ -d "$MOD" ] || die "KRINTEGRITY не найден в $MOD"
[ -f "$CFG" ] || die "Не найден $CFG (модуль повреждён?)"
command -v uiautomator >/dev/null 2>&1 || die "нет uiautomator (нужен Android UI dump)"
command -v am >/dev/null 2>&1 || die "нет am"
command -v input >/dev/null 2>&1 || die "нет input"

if ! pm path "$PKG" >/dev/null 2>&1; then
    log "[!] Приложение '$PKG' (Play Integrity API Checker) не установлено."
    log "    Поставь его из Play Store / APKMirror и запусти скрипт снова."
    [ "$LIST_ONLY" = 1 ] || [ "$DRYRUN" = 1 ] || die "нет приложения-чекера"
fi

# active keystore engine (info only)
ENGINE="$(grep -o '"id":"[^"]*"' "$MOD/webroot/json/keystore_manager.json" 2>/dev/null | head -n1 | sed 's/.*:"//;s/"//')"
[ -n "$ENGINE" ] || ENGINE="?"

# ---------------------------------------------------------------------------------------------
# shell-user helper + animation control (UI automation reliability)
# ---------------------------------------------------------------------------------------------
# Detect how to run a command as the shell user (uid 2000). Event injection (`input`) is the
# canonical shell capability, so routing taps through shell — exactly as `adb shell input` does —
# is more reliable than root on ROMs that gate INJECT_EVENTS. uiautomator itself is uid-agnostic
# (both root and shell pass the RETRIEVE_WINDOW_CONTENT gate), so the dump keeps running as root.
# $SH_PFX and $p are deliberately left UNQUOTED on use so they word-split into "su 2000 -c" + the
# single command string — do not quote them.
SH_PFX=""
for p in "su 2000 -c" "su shell -c" "su -u 2000 -c"; do
    [ "$($p 'id -u' 2>/dev/null)" = "2000" ] && { SH_PFX="$p"; break; }
done
as_shell() {  # run one literal command STRING as shell uid when possible, else root. $1 must be literal.
    if [ -n "$SH_PFX" ]; then $SH_PFX "$1"; else eval "$1"; fi
}

# Reduce the three developer animation scales so `uiautomator dump` can reach an idle state (a
# running spinner/animation makes it fail with "could not get idle state"). Saved and restored.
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
_anim_put() {  # $1=key $2=saved value (restore exactly; delete if it was unset/null)
    case "$2" in
        ""|null) settings delete global "$1" 2>/dev/null ;;
        *) settings put global "$1" "$2" 2>/dev/null ;;
    esac
}
anim_restore() {
    [ "$ANIM_SAVED" = 1 ] || return 0
    command -v settings >/dev/null 2>&1 || return 0
    _anim_put window_animation_scale "$OLD_W"
    _anim_put transition_animation_scale "$OLD_T"
    _anim_put animator_duration_scale "$OLD_A"
    ANIM_SAVED=0
}
cleanup() { anim_restore; rm -f "$UIXML" "${KBFILE:-/nonexistent}" 2>/dev/null; }
trap 'cleanup' EXIT INT TERM

# ---------------------------------------------------------------------------------------------
# build the dimensions
# ---------------------------------------------------------------------------------------------
# devices
if [ -n "$DEVICES" ]; then
    DEV_LIST="$DEVICES"
elif [ "$LIVE_DEVICES" = 1 ]; then
    log "[i] Запрашиваю живой список Pixel (pif_devices.sh list --fresh)…"
    sh "$MOD/features/pif_devices.sh" list --fresh >/dev/null 2>&1
    DEV_LIST="$(grep -o '"product":"[^"]*"' "$MOD/webroot/json/pif_devices.json" 2>/dev/null | sed 's/.*:"//;s/"//' | tr '\n' ' ')"
    [ -n "$DEV_LIST" ] || { log "[!] Живой список пуст — беру встроенный пул."; DEV_LIST="$DEVICES_DEFAULT"; }
else
    DEV_LIST="$DEVICES_DEFAULT"
fi
# filter blocked products (Pixel 6a etc.)
DEV_FILTERED=""
for d in $DEV_LIST; do
    blocked=0
    for b in $BLOCK_PRODUCTS; do [ "$d" = "$b" ] && blocked=1; done
    [ "$blocked" = 1 ] && { log "[i] Исключён $d ($(model_of "$d"))"; continue; }
    DEV_FILTERED="$DEV_FILTERED $d"
done
DEV_LIST="$DEV_FILTERED"
# prepend "keep" so the first pass measures the current fingerprint untouched
DEV_LIST="keep$DEV_LIST"

# patches
[ -n "$PATCHES" ] && PATCH_LIST="$PATCHES" || PATCH_LIST="$PATCHES_DEFAULT"

# keyboxes: "keep" (current) + each .xml in KBDIR
KB_LIST=""
[ "$KEEP_KEYBOX" = 1 ] && KB_LIST="keep"
if [ -n "$KBDIR" ]; then
    if [ -d "$KBDIR" ]; then
        for f in "$KBDIR"/*.xml; do
            [ -f "$f" ] && KB_LIST="$KB_LIST
$f"
        done
    else
        log "[!] Каталог кейбоксов не найден: $KBDIR"
    fi
fi
[ -n "$KB_LIST" ] || KB_LIST="keep"

# ---------------------------------------------------------------------------------------------
# --list / banner
# ---------------------------------------------------------------------------------------------
log "========================================================"
log " KRINTEGRITY integrity tuner"
log " движок: $ENGINE   лог: $LOG   csv: $CSV"
log "========================================================"
log "Отпечатки:"
for d in $DEV_LIST; do log "   - $d  ($(model_of "$d"))"; done
log "Патчи: $PATCH_LIST"
log "Кейбоксы:"
printf '%s\n' "$KB_LIST" | while IFS= read -r k; do [ -n "$k" ] && log "   - $k"; done

if [ "$LIST_ONLY" = 1 ]; then exit 0; fi

# ---------------------------------------------------------------------------------------------
# apply helpers
# ---------------------------------------------------------------------------------------------
apply_device() {
    # $1 = product or "keep"
    [ "$1" = "keep" ] && return 0
    sh "$MOD/features/pif_devices.sh" set "$1" >/dev/null 2>&1
}

apply_patch() {
    # $1 = "device_default" or YYYY-MM-DD
    case "$1" in
        keep) return 0 ;;
        device_default)
            # native TrickyStore token; security_patch.sh refuses it, so write the file directly.
            if [ -f "$TS_SECPAT" ] || [ "$ENGINE" = "trickystore" ]; then
                printf 'all=device_default\n' > "$TS_SECPAT" 2>/dev/null
            fi
            ;;
        *)
            sh "$MOD/features/security_patch.sh" --set "$1" >/dev/null 2>&1
            ;;
    esac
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

refresh_gms() {
    # the no-reboot way to drop the cached Play Integrity verdict
    sh "$MOD/features/gms.sh" >/dev/null 2>&1
}

local_strong() {
    sh "$MOD/features/keybox_info.sh" --fresh >/dev/null 2>&1
    grep -o '"strong_ready":[a-z]*' "$MOD/webroot/json/keybox_info.json" 2>/dev/null | head -n1 | sed 's/.*://'
}

# ---------------------------------------------------------------------------------------------
# UI automation of the checker app
# ---------------------------------------------------------------------------------------------
dump_ui() {
    # uiautomator dump fails when the foreground never goes idle ("could not get idle state") or
    # the active window is momentarily null during a transition ("null root node"). Retry, and
    # fall back to --windows (all interactive windows) for the null-root case. Gate on a real
    # <hierarchy> root, not just a non-empty file: on failure the command returns BEFORE writing,
    # so a stale/partial file must not count as success. Uncompressed first — --compressed prunes
    # "unimportant" nodes and can drop the very button/icon we need.
    i=0
    while [ $i -lt 4 ]; do
        rm -f "$UIXML" 2>/dev/null
        uiautomator dump "$UIXML" >/dev/null 2>&1
        grep -q '<hierarchy' "$UIXML" 2>/dev/null && return 0
        uiautomator dump --windows "$UIXML" >/dev/null 2>&1
        grep -q '<hierarchy' "$UIXML" 2>/dev/null && return 0
        i=$((i+1))
        [ $i -lt 4 ] && sleep 1
    done
    return 1
}

# node_center <id-fragment>  -> "cx cy" (from bounds of the first matching node)
node_center() {
    nid="$1"
    node="$(grep -o "<node[^>]*${nid}[^>]*>" "$UIXML" 2>/dev/null | head -n1)"
    [ -n "$node" ] || return 1
    coords="$(printf '%s' "$node" | sed -n 's/.*bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\].*/\1 \2 \3 \4/p')"
    # shellcheck disable=SC2086
    set -- $coords
    [ $# -eq 4 ] || return 1
    echo $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 ))
}

# icon_desc <id-fragment> -> content-desc (Pass|Fail|Unknown|"")
icon_desc() {
    grep -o "<node[^>]*${1}[^>]*>" "$UIXML" 2>/dev/null | head -n1 \
        | sed -n 's/.*content-desc="\([^"]*\)".*/\1/p'
}

dialog_present() {
    grep -q 'Integrity API Error\|Server API Request Error' "$UIXML" 2>/dev/null
}

dialog_code() {
    # pull a recognisable error-code token from the dialog body
    grep -o '[A-Z_]*_ERROR\|TOO_MANY_REQUESTS\|CANNOT_BIND_TO_SERVICE\|NETWORK_ERROR\|API_NOT_AVAILABLE\|APP_[A-Z_]*' "$UIXML" 2>/dev/null | head -n1
}

dismiss_dialog() {
    c="$(node_center 'android:id/button1')"
    # shellcheck disable=SC2086
    if [ -n "$c" ]; then as_shell "input tap $c" >/dev/null 2>&1; else as_shell "input keyevent 4" >/dev/null 2>&1; fi
    sleep 1
}

wake_unlock() {
    as_shell "input keyevent KEYCODE_WAKEUP" >/dev/null 2>&1
    command -v wm >/dev/null 2>&1 && wm dismiss-keyguard >/dev/null 2>&1
}

# pi_check -> prints "OK <basic> <device> <strong>" or "ERR <reason>"; return 0 on a read verdict
pi_check() {
    wake_unlock
    am start -W -n "$ACT" >/dev/null 2>&1 || monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
    sleep 3
    # clear any stale dialog from a previous run
    dump_ui && dialog_present && dismiss_dialog
    dump_ui || { echo "ERR ui_dump"; return 1; }
    cbtn="$(node_center 'check_btn')"
    if [ -z "$cbtn" ]; then sleep 2; dump_ui; cbtn="$(node_center 'check_btn')"; fi
    [ -n "$cbtn" ] || { echo "ERR no_check_btn"; return 1; }
    # shellcheck disable=SC2086
    as_shell "input tap $cbtn" >/dev/null 2>&1   # tapping resets all icons to content-desc="Unknown"
    t=0
    while [ $t -lt "$POLL_MAX" ]; do
        sleep 3; t=$((t+3))
        dump_ui || continue
        if dialog_present; then
            code="$(dialog_code)"
            dismiss_dialog
            echo "ERR ${code:-api_error}"
            return 2
        fi
        s="$(icon_desc 'strong_integrity_icon')"
        if [ -n "$s" ] && [ "$s" != "Unknown" ]; then
            b="$(icon_desc 'basic_integrity_icon')"
            d="$(icon_desc 'device_integrity_icon')"
            echo "OK ${b:-?} ${d:-?} ${s:-?}"
            return 0
        fi
    done
    echo "ERR timeout"
    return 3
}

# ---------------------------------------------------------------------------------------------
# main loop
# ---------------------------------------------------------------------------------------------
echo "ts,idx,device,model,patch,keybox,basic,device_verdict,strong,local_strong_ready,note" > "$CSV"

# Keybox list -> temp file so the innermost loop reads via redirection (NOT a pipe) and runs
# in THIS shell. A `... | while` would run in a subshell, losing IDX and the STOP flag.
KBFILE="$OUTDIR/.kblist"
printf '%s\n' "$KB_LIST" | grep -v '^[[:space:]]*$' > "$KBFILE"
KBN="$(grep -c . "$KBFILE" 2>/dev/null || echo 1)"
NDEV="$(echo $DEV_LIST | wc -w)"
NPAT="$(echo $PATCH_LIST | wc -w)"
NCOMBO=$(( NDEV * NPAT * KBN ))

log ""
log "[i] Комбинаций: ~$NCOMBO (отпечатки×патчи×кейбоксы). Лимит: $MAX_MIN мин., пауза ${INTERVAL}с."
log "[i] Телефон должен быть РАЗБЛОКИРОВАН и с интернетом всё время работы."
[ -n "$SH_PFX" ] && log "[i] input через shell-uid ($SH_PFX)" || log "[i] shell-uid недоступен — input под root"
if [ "$DRYRUN" != 1 ]; then
    anim_off
    [ "$ANIM_SAVED" = 1 ] && log "[i] Анимации временно отключены (восстановлю на выходе)."
fi

START="$(date +%s 2>/dev/null || echo 0)"
DEADLINE=$(( START + MAX_MIN * 60 ))
IDX=0
STOP=0

for dev in $DEV_LIST; do
    [ "$STOP" = 1 ] && break
    for patch in $PATCH_LIST; do
        [ "$STOP" = 1 ] && break
        while IFS= read -r kb; do
            [ -n "$kb" ] || continue
            now="$(date +%s 2>/dev/null || echo 0)"
            if [ "$DEADLINE" -gt 0 ] && [ "$now" -ge "$DEADLINE" ] 2>/dev/null; then
                log "[i] Достигнут лимит времени ($MAX_MIN мин) — останавливаюсь."
                STOP=1; break
            fi
            IDX=$((IDX+1))
            kbshort="$kb"; [ "$kb" != "keep" ] && kbshort="$(basename "$kb")"
            label="#$IDX  $(model_of "$dev") / патч=$patch / kb=$kbshort"
            log ""
            log ">>> $label"
            [ "$DRYRUN" = 1 ] && continue

            kb_ok=1
            apply_keybox "$kb" || kb_ok=0
            if [ "$kb_ok" = 0 ]; then
                printf '%s,%s,%s,%s,%s,%s,,,,,%s\n' "$(date +%H:%M:%S)" "$IDX" "$dev" "$(model_of "$dev")" "$patch" "$kbshort" "keybox_import_failed" >> "$CSV"
                continue
            fi
            apply_device "$dev"
            apply_patch "$patch"
            if [ "$USE_RITUAL" = 1 ]; then sh "$MOD/action.sh" >/dev/null 2>&1; else refresh_gms; fi
            lsr="$(local_strong)"
            log "    локальный strong_ready=${lsr:-?} ; жду ${SETTLE}с переаттестации…"
            sleep "$SETTLE"

            res="$(pi_check)"
            case "$res" in
                *TOO_MANY_REQUESTS*) log "    [!] TOO_MANY_REQUESTS — пауза 90с и повтор"; sleep 90; res="$(pi_check)" ;;
            esac

            verb=""; verd=""; vers=""; note=""
            case "$res" in
                OK\ *)
                    verb="$(echo "$res" | cut -d' ' -f2)"
                    verd="$(echo "$res" | cut -d' ' -f3)"
                    vers="$(echo "$res" | cut -d' ' -f4)"
                    log "    ВЕРДИКТ  basic=$verb  device=$verd  STRONG=$vers"
                    if [ "$vers" = "Pass" ]; then
                        log "    *** STRONG ПРОЙДЕН: $label ***"
                        [ "$STOP_ON_STRONG" = 1 ] && STOP=1
                    fi
                    ;;
                *) note="$(echo "$res" | cut -d' ' -f2-)"; log "    ОШИБКА проверки: ${note:-?}" ;;
            esac

            printf '%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n' \
                "$(date +%H:%M:%S)" "$IDX" "$dev" "$(model_of "$dev")" "$patch" "$kbshort" \
                "$verb" "$verd" "$vers" "${lsr:-}" "$note" >> "$CSV"

            [ "$STOP" = 1 ] && break
            log "    пауза ${INTERVAL}с…"
            sleep "$INTERVAL"
        done < "$KBFILE"
    done
done

# ---------------------------------------------------------------------------------------------
# summary
# ---------------------------------------------------------------------------------------------
log ""
log "========================================================"
log " ИТОГ"
log "========================================================"
TOTAL=$(( $(grep -c . "$CSV" 2>/dev/null || echo 1) - 1 ))
SP="$(tail -n +2 "$CSV" 2>/dev/null | cut -d, -f9 | grep -c '^Pass$')"
DP="$(tail -n +2 "$CSV" 2>/dev/null | cut -d, -f8 | grep -c '^Pass$')"
log "Проверено: $TOTAL   STRONG=Pass: $SP   DEVICE=Pass: $DP"
log "Полный отчёт (CSV): $CSV"
log ""
log "--- STRONG = Pass ---"
if [ "${SP:-0}" -gt 0 ] 2>/dev/null; then
    tail -n +2 "$CSV" | while IFS=, read -r ts idx dv md pt kb vb vd vs lsr nt; do
        [ "$vs" = "Pass" ] && echo "   $md  |  патч=$pt  |  kb=$kb"
    done
else
    log "   (ни одной — смотри DEVICE=Pass ниже и полный CSV)"
fi
log ""
log "--- DEVICE = Pass, но не STRONG ---"
tail -n +2 "$CSV" | while IFS=, read -r ts idx dv md pt kb vb vd vs lsr nt; do
    [ "$vd" = "Pass" ] && [ "$vs" != "Pass" ] && echo "   $md  |  патч=$pt  |  kb=$kb"
done

rm -f "$UIXML" "$KBFILE" 2>/dev/null
log ""
log "Готово."
exit 0
