#!/usr/bin/env bash
# Build a standalone "open the checker and press Check" script from the tuner's own functions,
# so there is one copy of that code. It needs root and the checker app, not the module.
# Usage: scripts/make-check-script.sh [output.sh]
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/diagnostics/integrity_tuner.sh"
OUT="${1:-google_check_run.sh}"
FUNCS="limit leave_app_group find_shell_uid as_shell view_nodes dump_views checker_on_top dump_layout inject dump_ui bounds_center node_center spic spic_read spic_error find_check icon_desc norm_desc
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
PI_PKG="gr.nikolasspyr.integritycheck"
PI_ACT="$PI_PKG/.MainActivity"
_tmp="${KCHECK_TMP:-/data/local/tmp}"
OUTDIR="${KCHECK_OUT:-/data/adb/krintegrity/log/verdict}"
# The work runs apart from the terminal: Android freezes a terminal in the background, and the
# checker sends it there. This part only shows the log and may be frozen without harm.
if [ "${1:-}" != --worker ]; then
    mkdir -p "$OUTDIR"; LOG="$OUTDIR/check-$(date +%Y%m%d-%H%M%S).log"; : > "$LOG"
    echo "Версия 2. Открываю Checker и нажимаю Check. До двух минут не гасите экран и ничего не нажимайте,"
    echo "потом вернитесь сюда."
    setsid sh "$_self" --worker "$LOG" </dev/null >/dev/null 2>&1 &
    _n=0; while [ "$_n" -lt 150 ] && ! grep -q ' RESULT ' "$LOG"; do sleep 1; _n=$((_n+1)); done
    cat "$LOG"
    set -- $(sed -n 's/.* RESULT //p' "$LOG" | tail -n1)
    [ "${1:-}" = OK ] && { echo "BASIC: $2   DEVICE: $3   STRONG: $4"; exit 0; }
    echo "Не получилось: ${2:-нет ответа}. Пришлите снимок этого экрана."; exit 1
fi
LOG="$2"
UIXML="$_tmp/_kcheck_ui.$$.xml"; UILINES="$_tmp/_kcheck_lines.$$"; PXRAW="$_tmp/_kcheck_px.$$.raw"
POLL_MAX=60; UI_VIEWS=0
STAMP="$(date +%Y%m%d-%H%M%S)"
trap 'rm -f "$UIXML" "$UILINES" "$UILINES.in" "$PXRAW"' EXIT
log() { echo "$*"; echo "$(date '+%H:%M:%S') $*" >> "$LOG" 2>/dev/null; }
H
for f in $FUNCS; do
  one="$(grep -E "^$f\(\) \{.*\}\$" "$SRC" || true)"
  body="${one:-$(sed -n "/^$f() {/,/^}/p" "$SRC")}"
  [ -n "$body" ] || { echo "! no function $f in $SRC" >&2; exit 1; }
  printf '%s\n\n' "$body"
done
cat <<'H'
log "старт, группа: $(tr '\n' ' ' < /proc/$$/cgroup 2>/dev/null)"
leave_app_group && log "группа приложения покинута" || log "[!] остался в группе приложения"
pm path "$PI_PKG" >/dev/null 2>&1 || { log "RESULT ERR no_app"; exit 1; }
find_shell_uid
log "Android $(getprop ro.build.version.release 2>/dev/null), shell: ${SH_PFX:-нет, только root}"
limit 10 am force-stop "$PI_PKG" >/dev/null 2>&1    # marks of an earlier check must not be read as new
r="$(check_pi | tail -n1)"
log "RESULT ${r:-ERR no_answer}"
H
} > "$OUT"
chmod 755 "$OUT"
sh -n "$OUT"
echo "Built: $OUT"
