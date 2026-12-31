#!/usr/bin/env bash
# Build a standalone "open the checker and press Check" script from the tuner's own functions,
# so there is one copy of that code. It needs root and the checker app, not the module.
# Usage: scripts/make-check-script.sh [output.sh]
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/diagnostics/integrity_tuner.sh"
OUT="${1:-google_check_run.sh}"
FUNCS="view_nodes dump_views inject dump_ui bounds_center node_center find_check icon_desc norm_desc
dialog_present dialog_code dismiss_dialog wake_unlock save_dump ensure_foreground px_capture px_classify
pxv pi_read fg_pkg check_pi"
{
cat <<'H'
#!/system/bin/sh
# Открывает Play Integrity API Checker, нажимает Check и показывает три галочки.
# Настройки телефона и модуля не меняет. Запуск:  su -c 'sh /sdcard/Download/google_check_run.sh'
set -u
_self="$(readlink -f "$0" 2>/dev/null || echo "$0")"
if [ "$(id -u 2>/dev/null)" != 0 ]; then
    command -v su >/dev/null 2>&1 || { echo "Нужен root: su -c 'sh $_self'"; exit 1; }
    exec su -c "sh '$_self'"
fi
trap '' HUP    # the terminal goes to the background while the checker is open
PI_PKG="gr.nikolasspyr.integritycheck"
PI_ACT="$PI_PKG/.MainActivity"
_tmp="${KCHECK_TMP:-/data/local/tmp}"
OUTDIR="${KCHECK_OUT:-/data/adb/krintegrity/log/verdict}"
UIXML="$_tmp/_kcheck_ui.$$.xml"; UILINES="$_tmp/_kcheck_lines.$$"; PXRAW="$_tmp/_kcheck_px.$$.raw"
POLL_MAX=60; UI_VIEWS=0
mkdir -p "$OUTDIR" 2>/dev/null
STAMP="$(date +%Y%m%d-%H%M%S)"; LOG="$OUTDIR/check-$STAMP.log"
trap 'rm -f "$UIXML" "$UILINES" "$PXRAW"' EXIT
log() { echo "$*"; echo "$(date '+%H:%M:%S') $*" >> "$LOG" 2>/dev/null; }
SH_PFX=""
for p in "su 2000 -c" "su shell -c" "su -u 2000 -c"; do
    [ "$($p 'id -u' 2>/dev/null)" = "2000" ] && { SH_PFX="$p"; break; }
done
as_shell() { if [ -n "$SH_PFX" ]; then $SH_PFX "$1"; else eval "$1"; fi; }

H
for f in $FUNCS; do
  one="$(grep -E "^$f\(\) \{.*\}\$" "$SRC" || true)"
  body="${one:-$(sed -n "/^$f() {/,/^}/p" "$SRC")}"
  [ -n "$body" ] || { echo "! no function $f in $SRC" >&2; exit 1; }
  printf '%s\n\n' "$body"
done
cat <<'H'
pm path "$PI_PKG" >/dev/null 2>&1 || { echo "Не установлен Play Integrity API Checker"; exit 1; }
echo "Открываю Checker и нажимаю Check. Это до минуты: не гасите экран и ничего не нажимайте."
log "Android $(getprop ro.build.version.release 2>/dev/null), shell: ${SH_PFX:-нет, только root}"
am force-stop "$PI_PKG" >/dev/null 2>&1    # marks of an earlier check must not be read as new
r="$(check_pi | tail -n1)"
log "RESULT $r"
set -- $r
if [ "${1:-}" = OK ]; then
    echo "BASIC: $2   DEVICE: $3   STRONG: $4"
else
    echo "Не получилось: ${2:-нет ответа}. Лог и снимок экрана: $OUTDIR"
    exit 1
fi
H
} > "$OUT"
chmod 755 "$OUT"
sh -n "$OUT"
echo "Built: $OUT"
