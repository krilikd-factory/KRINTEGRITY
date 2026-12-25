# Общие функции KRINTEGRITY. KI_ROOT нужен только тестам на компьютере.
R="${KI_ROOT:-}"
ADB=$R/data/adb
WD=$ADB/krintegrity
BK=$WD/backup
APPS=$WD/apps.txt
TARGET=$ADB/tricky_store/target.txt
SPV=$ADB/specter/config/val
LOG=$WD/krintegrity.log
umask 077
PATH=$PATH:/data/adb/ksu/bin:/data/adb/ap/bin:/data/adb/magisk

say() { printf '%s\n' "$*"; }
log() {
  mkdir -p "$WD" 2>/dev/null
  [ "$(stat -c %s "$LOG" 2>/dev/null || echo 0)" -gt 65536 ] && mv -f "$LOG" "$LOG.old"
  printf '%s %s\n' "$(date '+%m-%d %H:%M:%S')" "$*" >> "$LOG"
}
alive() { [ -d "$ADB/modules/$1" ] && [ ! -e "$ADB/modules/$1/disable" ] && [ ! -e "$ADB/modules/$1/remove" ]; }

rp() {
  if command -v resetprop >/dev/null 2>&1; then resetprop "$@"
  elif command -v magisk >/dev/null 2>&1; then magisk resetprop "$@"
  else return 1; fi
}

# Значение от загрузчика. resetprop эти файлы ядра не меняет.
bootval() {
  _v=$(sed -n "s/^androidboot\.$1 *= *//p" "$R/proc/bootconfig" 2>/dev/null | head -n 1 | tr -d '" ')
  [ -n "$_v" ] || _v=$(cat "$R/proc/cmdline" 2>/dev/null | tr ' ' '\n' | sed -n "s/^androidboot\.$1=//p" | head -n 1)
  printf '%s' "$_v"
}
# Пусто, если значение загрузчика не похоже на настоящее: тогда свойство не трогаем.
boot_digest() {
  _d=$(bootval vbmeta.digest | tr 'A-F' 'a-f')
  case "$_d" in *[!0-9a-f]*|'') return 0 ;; esac
  case "$_d" in *[!0]*) ;; *) return 0 ;; esac
  case "${#_d}" in 64|128) printf '%s' "$_d" ;; esac
}
boot_size() {
  _d=$(bootval vbmeta.size)
  case "$_d" in ''|0*|*[!0-9]*) return 0 ;; esac
  printf '%s' "$_d"
}
# Только существующее свойство и только если оно отличается; результат перечитывается.
fix_prop() {
  [ -n "$2" ] || return 1
  _c=$(getprop "$1"); [ -n "$_c" ] || return 1
  [ "$_c" = "$2" ] && return 1
  rp -n "$1" "$2" >/dev/null 2>&1
  if [ "$(getprop "$1")" = "$2" ]; then log "$1: возвращено значение загрузчика"; return 0; fi
  log "$1: записать не удалось"; return 1
}
fix_vbmeta() {
  fix_prop ro.boot.vbmeta.digest "$(boot_digest)"
  fix_prop ro.boot.vbmeta.size "$(boot_size)"
  return 0
}

sum() { sha256sum "$1" 2>/dev/null | cut -d' ' -f1; }
# Копия делается один раз, до первой правки. .absent = файла раньше не было.
backup() { # файл, имя
  mkdir -p "$BK" || return 1
  if [ -e "$BK/$2" ] || [ -e "$BK/$2.absent" ]; then return 0; fi
  if [ -f "$1" ]; then cp -p "$1" "$BK/$2.tmp" && mv "$BK/$2.tmp" "$BK/$2"; else : > "$BK/$2.absent"; fi
}
# Пишет в тот же файл: владелец, права и метка SELinux остаются прежними.
put() { # файл, имя, файл с новым содержимым
  backup "$1" "$2" || { say "не удалось сделать копию: $1"; return 1; }
  cat "$3" > "$1"
  [ "$(sum "$1")" = "$(sum "$3")" ] || { say "не удалось записать: $1"; return 1; }
  sum "$1" > "$BK/$2.ours"
}
# Возвращает файл, только если после нас его никто не менял.
unput() { # файл, имя
  _f=${1:?}; _b=${BK:?}/${2:?}
  if [ ! -e "$_b" ] && [ ! -e "$_b.absent" ]; then return 0; fi
  if [ -f "$_b.ours" ] && [ -f "$_f" ] && [ "$(sum "$_f")" != "$(cat "$_b.ours")" ]; then
    say "изменён после нас, не трогаю: ${_f#"$R"} (копия: ${_b#"$R"})"; return 1
  fi
  if [ -e "$_b.absent" ]; then
    rm -f "${SPV:?}/${2:?}"          # без копии бывают только ключи Specter
  elif [ -d "${_f%/*}" ]; then
    cat "$_b" > "$_f"
    [ "$(sum "$_f")" = "$(sum "$_b")" ] || { say "не удалось вернуть: $_f"; return 1; }
  fi
  rm -f "${BK:?}/${2:?}" "${BK:?}/${2:?}.absent" "${BK:?}/${2:?}.ours"
  say "возвращено: ${_f#"$R"}"
}
valid_pkg() {
  case "$1" in ''|*[!A-Za-z0-9._]*|.*|*.|*..*) return 1 ;; *.*) return 0 ;; esac
  return 1
}
