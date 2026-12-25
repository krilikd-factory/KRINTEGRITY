#!/system/bin/sh
# Управление KRINTEGRITY. Меняет чужие настройки только по команде и всегда с копией.
MODDIR=${0%/*}
. "$MODDIR/lib.sh"
SPT='toggle_prop_handler toggle_boot_hash toggle_auto_target'

usage() {
  cat <<'U'
krictl.sh check            что в порядке, а что нет (ничего не меняет)
krictl.sh takeover         выключить в Specter свойства загрузчика, boot hash и автосписок
krictl.sh apps             свой список приложений
krictl.sh apps add ПАКЕТ   добавить приложение
krictl.sh apps del ПАКЕТ   убрать приложение
krictl.sh target           оставить в target.txt только свой список
krictl.sh restore          вернуть настройки, которые изменил модуль
U
}
row() { printf '%-5s %s\n' "$1" "$2"; }

check() {
  bad=0
  for k in digest size; do
    b=$(boot_$k); p=$(getprop ro.boot.vbmeta.$k)
    if [ -z "$b" ]; then row '[?]' "vbmeta.$k: загрузчик значения не дал"
    elif [ "$b" = "$p" ]; then row '[ok]' "vbmeta.$k совпадает с загрузчиком"
    else row '[!]' "vbmeta.$k не совпадает с загрузчиком"; bad=1; fi
  done
  s="$(getprop ro.boot.flash.locked):$(getprop ro.boot.verifiedbootstate):$(getprop ro.boot.vbmeta.device_state)"
  if [ "$s" = 1:green:locked ]; then row '[ok]' "свойства загрузчика согласованы"
  else row '[!]' "свойства загрузчика: $s"; bad=1; fi
  if alive specter; then
    for k in $SPT; do
      if [ "$(cat "$SPV/$k.val" 2>/dev/null)" = 0 ]; then row '[ok]' "Specter: $k выключен"
      else row '[!]' "Specter: $k включён (команда takeover)"; bad=1; fi
    done
  fi
  [ "$(sed -n 's/^spoof_props=//p' "$R/data/system_de/kzd/config.prop" 2>/dev/null)" = 1 ] ||
    row '[?]' "у KriZygisk не включён spoof_props"
  if [ -f "$TARGET" ]; then
    row '[i]' "в target.txt приложений: $(grep -cE '^[[:space:]]*[A-Za-z]' "$TARGET"), в своём списке: $(grep -cE '^[A-Za-z]' "$APPS" 2>/dev/null)"
  else row '[?]' "target.txt не найден"; fi
  grep -q '^teeBroken=true' "$ADB/tricky_store/tee_status" 2>/dev/null && row '[?]' "Tricky Store считает TEE сломанным"
  return $bad
}

takeover() {
  alive specter || { say "Specter не включён, менять нечего"; return 0; }
  # Без замены свойств загрузчика отключать их в Specter нельзя.
  if [ "$(sed -n 's/^spoof_props=//p' "$R/data/system_de/kzd/config.prop" 2>/dev/null)" != 1 ]; then
    say "сначала включи spoof_props в KriZygisk: иначе свойства загрузчика останутся без хозяина"; return 1
  fi
  mkdir -p "$SPV" "$WD" || return 1
  t=$WD/new.tmp; printf 0 > "$t"; rc=0
  for k in $SPT; do
    [ "$(cat "$SPV/$k.val" 2>/dev/null)" = 0 ] && continue
    if put "$SPV/$k.val" "$k.val" "$t"; then say "Specter: $k выключен"; log "Specter $k=0"; else rc=1; fi
  done
  rm -f "${WD:?}/new.tmp"
  say "Перезагрузи телефон, чтобы Specter это учёл."
  return $rc
}

apps() {
  case "${1:-list}" in
    list) grep -E '^[A-Za-z]' "$APPS" ;;
    add)
      valid_pkg "${2:-}" || { say "неверное имя пакета"; return 2; }
      grep -qxF "$2" "$APPS" 2>/dev/null || printf '%s\n' "$2" >> "$APPS"
      say "в списке: $2" ;;
    del)
      valid_pkg "${2:-}" || { say "неверное имя пакета"; return 2; }
      grep -vxF "$2" "$APPS" > "$WD/apps.tmp"
      cat "$WD/apps.tmp" > "$APPS"; rm -f "${WD:?}/apps.tmp"
      say "убрано: $2" ;;
    *) usage; return 2 ;;
  esac
}

target() {
  [ -f "$TARGET" ] || { say "target.txt не найден"; return 1; }
  grep -qxF com.google.android.gms "$APPS" 2>/dev/null || { say "в своём списке нет com.google.android.gms"; return 1; }
  if grep -qE '^[[:space:]]*\[' "$TARGET"; then say "в target.txt есть разделы [..], такой файл не меняю"; return 1; fi
  if alive specter && [ "$(cat "$SPV/toggle_auto_target.val" 2>/dev/null)" != 0 ]; then
    say "Specter снова добавит все приложения: сначала команда takeover"; return 1
  fi
  t=$WD/new.tmp; tr -d '\r' < "$TARGET" > "$WD/old.tmp"
  # Режим приложения (? или !) переносится из прежнего файла.
  grep -E '^[A-Za-z]' "$APPS" | while IFS= read -r p; do
    valid_pkg "$p" || continue
    m=''
    for x in '!' '?'; do grep -qxF "$p$x" "$WD/old.tmp" && m=$x; done
    printf '%s%s\n' "$p" "$m"
  done > "$t"
  a=$(grep -cE '^[[:space:]]*[A-Za-z]' "$TARGET"); b=$(grep -c . "$t"); rc=0
  if put "$TARGET" target.txt "$t"; then say "target.txt: было $a, стало $b"; log "target.txt $a -> $b"; else rc=1; fi
  rm -f "${WD:?}/new.tmp" "${WD:?}/old.tmp"
  return $rc
}

restore() {
  rc=0
  for k in $SPT; do unput "$SPV/$k.val" "$k.val" || rc=1; done
  unput "$TARGET" target.txt || rc=1
  log "откат, код $rc"
  say "Перезагрузи телефон, чтобы настройки применились."
  return $rc
}

if [ -z "$R" ] && [ "$(id -u)" != 0 ]; then say "нужен root"; exit 1; fi
case "${1:-}" in
  check) check ;;
  takeover) takeover ;;
  apps) shift; apps "$@" ;;
  target) target ;;
  restore) restore ;;
  *) usage; exit 2 ;;
esac
