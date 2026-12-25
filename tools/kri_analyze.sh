#!/system/bin/sh
# kri_analyze.sh — разбор связки модулей целостности: что стоит, кто что меняет, где они спорят.
# Настройки не меняет, в сеть не ходит. Единственная запись — файл отчёта.
# keybox.xml: только размер, права и число записей. Имена приложений и адреса не выводятся.
# Запуск: su -c 'sh /sdcard/Download/kri_analyze.sh'
# KA_ROOT и KA_OUT нужны только для проверки на компьютере.
set -u
VER=3
R="${KA_ROOT:-}"
ADB=$R/data/adb
M=$ADB/modules
TS=$ADB/tricky_store
SPD=$ADB/specter
KZD=$R/data/system_de/kzd          # рабочий каталог KriZygisk
BR=$ADB/brene/config.sh
OUTDIR="${KA_OUT:-/sdcard/Download}"
OUT=$OUTDIR/kri_analyze_$(date +%Y%m%d_%H%M%S).txt
NL='
'
FIND=''
if [ -z "$R" ] && [ "$(id -u)" != 0 ]; then
  echo "Нужен root: su -c 'sh $0'" >&2; exit 1
fi

S() { printf '%s\n' "$*"; }
H() { printf '\n======== %s\n' "$*"; }
KV() { printf '%-34s %s\n' "$1" "${2:--}"; }
note() { FIND="$FIND  [$1] $2$NL"; }          # ! спор или ошибка, ? проверить, i к сведению
prop() { sed -n "s/^$2=//p" "$1" 2>/dev/null | head -n 1 | tr -d '\r'; }
alive() { [ -d "$M/$1" ] && [ ! -e "$M/$1/disable" ] && [ ! -e "$M/$1/remove" ]; }
state() {
  if [ -e "$M/$1/remove" ]; then echo удаляется
  elif [ -e "$M/$1/disable" ]; then echo выключен
  else echo включён; fi
}
meta() { stat -c '%s байт, права %a, владелец %u:%g, изменён %y' "$1" 2>/dev/null | sed 's/\.[0-9]*//'; }
run() { if command -v timeout >/dev/null 2>&1; then timeout 15 "$@"; else "$@"; fi; }
# Адреса, почта, длинные hex/base64-строки и значения «секретных» ключей.
redact() {
  sed -E -e 's/\r$//' \
    -e 's#[A-Za-z][A-Za-z0-9+.-]*://[^" ]+#<адрес скрыт>#g' \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z0-9.-]+/<почта скрыта>/g' \
    -e 's/^([^=:]*([Tt]oken|[Ss]ecret|[Pp]assw|custom_value|[Uu]rl|_path)[^=:]*[=:]).+/\1 <скрыто>/' \
    -e 's/[A-Za-z0-9+]{40,}={0,2}/<длинная строка скрыта>/g'
}
show() { # файл, сколько строк
  [ -f "$1" ] || return 0
  S "-- ${1#"$R"} ($(stat -c %s "$1" 2>/dev/null) байт)"
  head -n "$2" "$1" 2>/dev/null | redact | sed 's/^/    /'
  [ -z "$(tail -c 1 "$1" 2>/dev/null)" ] || echo
}
showtail() {
  [ -f "$1" ] || return 0
  S "-- ${1#"$R"}, последние $2 строк"
  tail -n "$2" "$1" 2>/dev/null | redact | sed 's/^/    /'
}
# Настоящее значение от загрузчика: resetprop меняет свойство, но не эти файлы ядра.
bootval() {
  _v=$(sed -n "s/^androidboot\.$1 *= *//p" "$R/proc/bootconfig" 2>/dev/null | head -n 1 | tr -d '"')
  [ -n "$_v" ] || _v=$(cat "$R/proc/cmdline" 2>/dev/null | tr ' ' '\n' | sed -n "s/^androidboot\.$1=//p" | head -n 1)
  printf '%s' "$_v"
}
day() { printf '%s' "$1" | tr -cd 0-9 | cut -c1-8; }

PROPS='ro\.boot\.flash\.locked|ro\.boot\.verifiedbootstate|ro\.boot\.vbmeta\.device_state|ro\.boot\.vbmeta\.digest|ro\.boot\.vbmeta\.size|ro\.boot\.vbmeta\.avb_version|ro\.boot\.veritymode|ro\.build\.tags|ro\.build\.type|ro\.build\.fingerprint|ro\.build\.version\.security_patch|ro\.debuggable|ro\.secure|ro\.adb\.secure|sys\.oem_unlock_allowed|ro\.product\.first_api_level'

report() {
S "Разбор связки целостности, версия скрипта $VER, $(date '+%Y-%m-%d %H:%M %Z')"

H "1. Телефон"
KV "модель" "$(getprop ro.product.manufacturer) $(getprop ro.product.model)"
KV "Android / API" "$(getprop ro.build.version.release) / $(getprop ro.build.version.sdk)"
KV "API первого выпуска" "$(getprop ro.product.first_api_level)"
KV "ядро" "$(uname -r)"
KV "SELinux" "$(getenforce 2>/dev/null)"
KV "fingerprint" "$(getprop ro.build.fingerprint)"
[ "$(getenforce 2>/dev/null)" = Permissive ] && note '!' "SELinux в режиме Permissive"

H "2. Root"
for x in "ksu:KernelSU" "ap:APatch" "magisk:Magisk"; do
  [ -d "$ADB/${x%%:*}" ] && KV "есть каталог" "${x#*:}"
done
[ -x "$ADB/ksu/bin/ksud" ] && KV "ksud" "$(run "$ADB/ksu/bin/ksud" -V 2>/dev/null | head -n 1)"
[ -x "$ADB/ksu/bin/ksu_susfs" ] && KV "SUSFS" "$(run "$ADB/ksu/bin/ksu_susfs" show version 2>/dev/null | head -n 1)"
for d in post-fs-data.d post-mount.d service.d boot-completed.d; do
  for f in "$ADB/$d"/*; do
    [ -f "$f" ] && KV "отдельный скрипт" "$d/${f##*/}"
  done
done

H "3. Модули"
zy=''; ks=''
for d in "$M"/*; do
  m=${d##*/}
  [ -d "$d" ] || continue
  if [ ! -f "$d/module.prop" ]; then printf '  %-24s %-9s %s\n' "$m" "$(state "$m")" "без module.prop, в менеджере не виден"; fi
  parts=''
  [ -d "$d/zygisk" ] && parts="$parts zygisk"
  [ -f "$d/system.prop" ] && parts="$parts system.prop"
  [ -d "$d/system" ] && parts="$parts system"
  for f in post-fs-data service boot-completed action; do [ -f "$d/$f.sh" ] && parts="$parts $f"; done
  [ -f "$d/module.prop" ] && printf '  %-24s %-9s %s | %s |%s\n' "$m" "$(state "$m")" "$(prop "$d/module.prop" version)" "$(prop "$d/module.prop" name)" "$parts"
  alive "$m" || continue
  case "$m" in
    zygisksu|rezygisk|krizygisk|yukizygisk|nyazygisk) zy="$zy $m" ;;
    tricky_store|teesim|oh_my_keymint) ks="$ks $m" ;;
  esac
done
KV "запуск Zygisk" "$zy"; KV "подмена аттестации" "$ks"
set -- $zy; [ $# -gt 1 ] && note '!' "включено несколько Zygisk:$zy"
set -- $ks; [ $# -gt 1 ] && note '!' "включено несколько модулей аттестации:$ks"

H "4. Загрузчик: от ядра и в свойствах"
printf '  %-28s %-14s %s\n' "параметр" "от ядра" "свойство"
for k in flash.locked verifiedbootstate vbmeta.device_state veritymode vbmeta.avb_version vbmeta.size; do
  printf '  %-28s %-14s %s\n' "$k" "$(bootval "$k")" "$(getprop "ro.boot.$k")"
done
a=$(bootval vbmeta.digest | cut -c1-8); b=$(getprop ro.boot.vbmeta.digest | cut -c1-8)
printf '  %-28s %-14s %s\n' "vbmeta.digest (начало)" "${a:--}" "${b:--}"
[ -z "$b" ] && note '?' "ro.boot.vbmeta.digest пуст"
for x in "specter/boot_hash:кэш Specter" "specter/config/val/custom_boot_hash.val:задан вручную в Specter" "boot_hash:файл Tricky Addon"; do
  f=$ADB/${x%%:*}
  [ -s "$f" ] && KV "  ${x#*:}" "$(head -c 8 "$f"), изменён $(stat -c %y "$f" 2>/dev/null | cut -c1-16)"
done
KV "  сборка прошивки" "$(getprop ro.build.date)"
if [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]; then
  if [ "$(head -c 8 "$SPD/boot_hash" 2>/dev/null)" = "$b" ]; then note '!' "vbmeta.digest: загрузчик дал $a, а Specter ставит из своего кэша $b"
  else note '!' "vbmeta.digest: загрузчик дал $a, а в свойстве $b"; fi
fi
a=$(bootval vbmeta.size); b=$(getprop ro.boot.vbmeta.size)
if [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]; then
  w=''; alive brene && [ "$(prop "$BR" config_spoof_system_properties)" = 1 ] && w=' (похоже на BRENE: он пишет размер раздела)'
  note '!' "vbmeta.size: загрузчик дал $a, а в свойстве $b$w"
fi
for k in ro.build.type ro.build.tags ro.debuggable ro.secure ro.adb.secure sys.oem_unlock_allowed; do KV "$k" "$(getprop "$k")"; done
KV "режим разработчика / adb" "$(settings get global development_settings_enabled 2>/dev/null) / $(settings get global adb_enabled 2>/dev/null)"
case "$(getprop ro.boot.flash.locked):$(getprop ro.boot.verifiedbootstate):$(getprop ro.boot.vbmeta.device_state)" in
  1:green:locked) ;;
  *) note '!' "свойства загрузчика не сходятся на locked / green" ;;
esac

H "5. Кто упоминает эти свойства"
S "  Поиск по скриптам и .prop включённых модулей. Упоминание ещё не значит, что модуль их меняет."
ALL=''
for d in "$M"/*; do
  m=${d##*/}; alive "$m" || continue
  got=$(find "$d" "$( [ "$m" = zygisksu ] || [ "$m" = krizygisk ] && [ -f "$KZD/spoof.prop" ] && echo "$KZD/spoof.prop" || echo "$d/module.prop")" \
      -type f \( -name '*.sh' -o -name '*.prop' \) ! -name '*.pif.prop' ! -name 'pif.prop' -size -512k 2>/dev/null |
    while IFS= read -r f; do grep -v '^[[:space:]]*#' "$f" 2>/dev/null | grep -oE "$PROPS"; done | sort -u)
  [ -n "$got" ] || continue
  for p in $got; do ALL="$ALL$p $m$NL"; done
done
for p in $(printf '%s' "$ALL" | cut -d' ' -f1 | sort -u); do
  who=$(printf '%s' "$ALL" | grep -F "$p " | sed 's/^[^ ]* //' | tr '\n' ' ')
  KV "$p" "$who"
done
kzp=$(prop "$KZD/config.prop" spoof_props); sph=$(cat "$SPD/config/val/toggle_prop_handler.val" 2>/dev/null)
KV "KriZygisk spoof_props" "$kzp"
if alive specter; then KV "Specter toggle_prop_handler" "${sph:-не задан (у Specter это включено)}"; fi
if alive specter && [ "${sph:-1}" != 0 ] && [ "$kzp" = 1 ] && { alive zygisksu || alive krizygisk; }; then
  note '!' "свойства загрузчика меняют сразу двое: KriZygisk (spoof_props=1) и Specter (toggle_prop_handler)"
fi
if [ -f "$BR" ]; then
  S "-- BRENE: включённые переключатели"
  sed -n 's/^\(config_[A-Za-z0-9_]*\)=1[[:space:]]*$/    \1/p' "$BR"
  [ -n "$(prop "$BR" config_spoof_verified_boot_hash | tr -d "\"'")" ] && S "    config_spoof_verified_boot_hash задан"
fi
if alive brene && alive specter && [ "$(cat "$SPD/config/val/conflict_brene.val" 2>/dev/null)" = priority_module ] && [ "${sph:-1}" != 0 ]; then
  note '!' "в Specter приоритет отдан BRENE, но свойства загрузчика Specter всё равно меняет: boot_state_props.sh этот выбор не проверяет"
fi
[ -e "$ADB/disable_prop_handler" ] && KV "флаг" "disable_prop_handler"
[ -e "$ADB/disable_vbmeta_digest_spoof" ] && KV "флаг" "disable_vbmeta_digest_spoof"

H "6. Даты патчей"
sysreal=$(prop "$R/system/build.prop" ro.build.version.security_patch)
now=$(getprop ro.build.version.security_patch); ven=$(getprop ro.vendor.build.security_patch)
KV "система: файл / свойство" "${sysreal:--} / ${now:--}"
KV "vendor" "$ven"
KV "boot (от ядра)" "$(bootval boot.security_patch)"
show "$TS/security_patch.txt" 30
[ -n "$sysreal" ] && [ "$sysreal" != "$now" ] && note 'i' "дата патча системы подменена: $sysreal -> $now"
tsd=$(sed -n '/^\[/q; s/^[[:space:]]*\(system\|all\)[[:space:]]*=[[:space:]]*//p' "$TS/security_patch.txt" 2>/dev/null | head -n 1)
[ -n "$tsd" ] || tsd=$(grep -E '^[0-9-]+[[:space:]]*$' "$TS/security_patch.txt" 2>/dev/null | head -n 1)
tsd=$(day "$tsd"); nd=$(day "$now")
if [ "${#tsd}" -ge 6 ] && [ "$(printf %s "$tsd" | cut -c1-6)" != "$(printf %s "$nd" | cut -c1-6)" ]; then
  note '?' "аттестация называет патч $tsd, а система $nd"
fi

H "7. Tricky Store"
if [ -d "$TS" ]; then
  KV "модуль" "$(prop "$M/tricky_store/module.prop" name) $(prop "$M/tricky_store/module.prop" version)"
  for f in "$TS"/* "$TS"/.[!.]*; do [ -f "$f" ] && KV "  ${f##*/}" "$(meta "$f")"; done
  if [ -f "$TS/keybox.xml" ]; then
    KV "записей Keybox / ключей" "$(grep -c '<Keybox ' "$TS/keybox.xml") / $(grep -c '<Key ' "$TS/keybox.xml")"
    case "$(stat -c %a "$TS/keybox.xml" 2>/dev/null)" in *[1-7]) note 'i' "права keybox.xml шире 600; сам каталог /data/adb обычно закрыт" ;; esac
  else S "  keybox.xml нет"; fi
  t=$TS/target.txt
  if [ -f "$t" ]; then
    KV "target: всего / авто / ? / !" "$(grep -cE '^[[:space:]]*[A-Za-z]' "$t") / $(grep -cE '^[[:space:]]*[A-Za-z][A-Za-z0-9._]*[[:space:]]*$' "$t") / $(grep -cE '^[[:space:]]*[A-Za-z].*\?[[:space:]]*$' "$t") / $(grep -cE '^[[:space:]]*[A-Za-z].*![[:space:]]*$' "$t")"
    for p in com.google.android.gms com.google.android.gsf com.android.vending; do
      l=$(tr -d '\r' < "$t" | grep -E "^[[:space:]]*$(printf %s "$p" | sed 's/\./\\./g')[?!]?[[:space:]]*\$" | head -n 1)
      KV "  $p" "${l:-нет в списке}"
      [ "$p" = com.google.android.gms ] && [ -z "$l" ] && note '!' "com.google.android.gms нет в target.txt"
    done
    grep -q "$(printf '\r')" "$t" && note '?' "target.txt с переводами строк Windows"
    dup=$(tr -d '\r?! ' < "$t" | grep -E '^[A-Za-z]' | sort | uniq -d | grep -c .)
    [ "$dup" -gt 0 ] && note '?' "в target.txt повторяются приложения: $dup"
  fi
  show "$TS/tee_status" 6
  grep -qE '^teeBroken=true' "$TS/tee_status" 2>/dev/null && note '?' "Tricky Store считает TEE сломанным (teeBroken=true)"
  c=$(grep -cE '^[[:space:]]*[A-Za-z]' "$t" 2>/dev/null); [ "${c:-0}" -gt 60 ] && note '?' "в target.txt $c приложений: подмена аттестации идёт почти всем"
  show "$TS/config.ini" 0; show "$TS/config.toml" 60
else S "  каталога нет"; fi

H "8. Плагин Tricky Store и другие, кто правит его файлы"
ed=''
for m in TA_utl TA_enhanced specter; do
  [ -d "$M/$m" ] || continue
  KV "$m" "$(prop "$M/$m/module.prop" version) $(state "$m")"
  for f in prop.sh prop.sh.bak service.sh; do [ -f "$M/$m/$f" ] && [ "$m" != specter ] && KV "  $f" "есть"; done
  alive "$m" && ed="$ed $m"
done
showtail "$ADB/Tricky-addon-enhanced/logs/conflict.log" 15
showtail "$ADB/Tricky-addon-enhanced/logs/daemon.log" 15
set -- $ed; [ $# -gt 1 ] && note '?' "файлы Tricky Store умеют править сразу:$ed; автоматика должна быть включена только у одного"

H "9. Specter"
if [ -d "$M/specter" ] || [ -d "$SPD" ]; then
  KV "версия" "$(prop "$M/specter/module.prop" version), $(state specter)"
  for f in "$SPD"/config/val/*.val; do
    [ -f "$f" ] || continue
    k=${f##*/}; k=${k%.val}
    printf '  %s\n' "$k=$(head -n 1 "$f" | cut -c1-120)" | redact
  done
  [ -f "$SPD/persist_backup.txt" ] && KV "persist-свойств с копией" "$(grep -c '^restore|' "$SPD/persist_backup.txt")"
  for f in "$SPD"/cache/*.json; do [ -f "$f" ] && KV "  кэш ${f##*/}" "$(meta "$f")"; done
  for l in boot boot_state_props keystore_info first_boot_setup scheduler; do showtail "$SPD/log/$l.log" 12; done
else S "  не установлен"; fi

H "10. Play Integrity Fork / Fix"
P=$M/playintegrityfork; [ -d "$P" ] || P=$M/playintegrityfix
if [ -d "$P" ]; then
  KV "модуль" "$(prop "$P/module.prop" name) $(prop "$P/module.prop" version), $(state "${P##*/}")"
  for f in scripts-only-mode skipaddprop skipdelprop skippersistprop skipmatchdevice; do [ -e "$P/$f" ] && KV "флаг" "$f"; done
  n=0; act=''
  for f in custom.pif.prop custom.pif.json pif.prop pif.json; do
    [ -f "$P/$f" ] || continue
    n=$((n+1)); [ -n "$act" ] || act=$P/$f
    show "$P/$f" 60
  done
  [ -f "$ADB/pif.json" ] && show "$ADB/pif.json" 60
  [ "$n" -gt 1 ] && note '?' "в папке PIF несколько профилей ($n)"
  [ "$n" = 0 ] && [ ! -f "$ADB/pif.json" ] && note '!' "у PIF нет профиля"
  pv() { # ключ из .prop или .json
    case "$act" in
      *.json) sed -n "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"\{0,1\}\([^\",]*\).*/\1/p" "$act" | head -n 1 ;;
      ?*) prop "$act" "$1" | sed 's/[[:space:]]*#.*//' ;;
    esac
  }
  KV "дата патча в профиле" "$(pv SECURITY_PATCH)$(pv '\*\.security_patch')"
  for k in spoofBuild spoofProps spoofProvider spoofSignature spoofVendingFinger spoofVendingSdk; do KV "$k" "$(pv "$k")"; done
  [ "$(pv spoofVendingSdk)" = 1 ] && note '!' "spoofVendingSdk=1: автор PIF Fork не советует держать это включённым"
  if alive "${P##*/}" && [ "$(pv spoofProvider)" = 1 ] && [ -n "$ks" ]; then
    note '?' "ключами занимаются и PIF (spoofProvider=1), и$ks"
  fi
  S "-- журнал PIF"
  run logcat -d 2>/dev/null | grep 'PIF/' | tail -n 15 | redact | sed 's/^/    /'
else S "  не установлен"; fi

H "11. KriZygisk"
for f in config.prop kernel_hiding.status launch.status modules.status safe-resetprop.status boot_guard.status monitor_mode; do
  [ -f "$KZD/$f" ] || continue
  S "-- $f"
  # Списки приложений в config.prop не выводятся.
  grep -vE '(com|org|ru|net|io)\.[a-z]' "$KZD/$f" | head -n 40 | redact | sed 's/^/    /'
done
[ -e "$ADB/krizygisk/safe_mode" ] && note '!' "KriZygisk в безопасном режиме"

H "12. Скрытие приложений"
for d in "$M"/*hma* "$M"/*hide_my_applist*; do [ -d "$d" ] && KV "${d##*/}" "$(prop "$d/module.prop" version), $(state "${d##*/}")"; done
for d in "$R"/data/misc/hide_my_applist*; do [ -d "$d" ] && KV "данные HMA" "есть"; done

H "13. Google: процессы и следы монтирования"
S "  Список читает root. SUSFS может прятать эти строки от самих приложений, отсюда это не видно."
for p in com.google.android.gms com.android.vending; do
  KV "$p" "$(run dumpsys package "$p" 2>/dev/null | sed -n 's/^ *versionName=//p' | head -n 1)"
done
for p in com.google.android.gms com.google.android.gms.unstable com.android.vending; do
  pid=$(pidof "$p" 2>/dev/null | cut -d' ' -f1)
  if [ -n "$pid" ]; then
    c=$(grep -cE '/adb/|KSU|APatch|magisk' "$R/proc/$pid/mountinfo" 2>/dev/null)
    KV "$p" "pid $pid, следов модулей в монтированиях: ${c:-?}"
    grep -E '/adb/|KSU|APatch|magisk' "$R/proc/$pid/mountinfo" 2>/dev/null | cut -d' ' -f4,5 | head -n 10 | redact | sed 's/^/    /'
    [ "${c:-0}" -gt 0 ] && note 'i' "$p: монтирований модулей $c (видно root; видит ли их приложение, отсюда не узнать)"
  else KV "$p" "не запущен"; fi
done

H "ИТОГ"
S "  [!] спор или ошибка   [?] проверить   [i] к сведению"
if [ -n "$FIND" ]; then printf '%s' "$FIND"; else S "  замечаний нет"; fi
S; S "--- конец ---"
}

mkdir -p "$OUTDIR" 2>/dev/null
report > "$OUT" 2>&1 || true
if ! grep -q -- '--- конец ---' "$OUT" 2>/dev/null; then echo "Отчёт не дописан: $OUT" >&2; exit 1; fi
sed -n '/^======== ИТОГ/,$p' "$OUT"
echo "Готово: $OUT"
