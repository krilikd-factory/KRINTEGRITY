#!/bin/sh
# Проверка на макете: SH=mksh sh tests/run.sh
# Макет остаётся во временном каталоге, путь выводится в конце.
set -u
SH=${SH:-sh}; H=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d) || exit 1
F=$T/r; A=$F/data/adb; V=$A/specter/config/val; K=$H/module/krictl.sh; W=$A/krintegrity
TG=$A/tricky_store/target.txt; n=0; bad=0
ok() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: «$2» вместо «$3»"; bad=1; fi; }
k() { $SH "$K" "$@"; }
gp() { cat "$T/p/$1"; }
state() { (cd "$F" && sha256sum data/adb/tricky_store/target.txt data/adb/specter/config/val/*.val); }
D=$(printf '60a861e6%056d' 1); O=$(printf 'faa5ce92%056d' 2)
mkdir -p "$T/bin" "$T/p" "$A/modules/specter" "$W" "$A/tricky_store" "$V" "$F/proc" "$F/data/system_de/kzd"
printf 'androidboot.vbmeta.digest = "%s"\nandroidboot.vbmeta.size = "18368"\n' "$D" > "$F/proc/bootconfig"
printf '%s' "$O" > "$T/p/ro.boot.vbmeta.digest"; printf 65536 > "$T/p/ro.boot.vbmeta.size"
printf 1 > "$T/p/ro.boot.flash.locked"; printf green > "$T/p/ro.boot.verifiedbootstate"
printf locked > "$T/p/ro.boot.vbmeta.device_state"; printf 1 > "$T/p/sys.boot_completed"
printf '#!/bin/sh\ncat "%s/p/$1" 2>/dev/null\nexit 0\n' "$T" > "$T/bin/getprop"
printf '#!/bin/sh\n[ "$1" = -n ] || exit 1\nprintf %%s "$3" > "%s/p/$2"\n' "$T" > "$T/bin/resetprop"
chmod +x "$T/bin/getprop" "$T/bin/resetprop"
export PATH="$T/bin:$PATH" KI_ROOT="$F" KI_WAITS="0 0"
printf 1 > "$V/toggle_prop_handler.val"; printf 1 > "$V/toggle_auto_target.val"
printf 'com.google.android.gms\r\ncom.bank.app!\r\ncom.other.one\r\n' > "$TG"; chmod 640 "$TG"
printf '# c\ncom.google.android.gms\n' > "$W/apps.txt"
S0=$(state)

k check > "$T/o"; ok "check находит расхождения" "$?" 1
ok "check видит неверный size" "$(grep -c 'vbmeta.size не совпадает' "$T/o")" 1
ok "check ничего не меняет" "$(state)$(ls "$W")" "${S0}apps.txt"
k target >/dev/null; ok "target ждёт takeover" "$?" 1
k takeover >/dev/null; ok "takeover ждёт spoof_props" "$?" 1
echo spoof_props=1 > "$F/data/system_de/kzd/config.prop"

$SH "$H/module/service.sh"; i=0
while ! grep -q закончена "$W/krintegrity.log" 2>/dev/null && [ $i -lt 10 ]; do sleep 1; i=$((i+1)); done
ok "digest от загрузчика" "$(gp ro.boot.vbmeta.digest)" "$D"
ok "size от загрузчика" "$(gp ro.boot.vbmeta.size)" 18368
printf 77 > "$T/p/ro.boot.vbmeta.size"
printf 'androidboot.vbmeta.digest = "xyz"\nandroidboot.vbmeta.size = "0"\n' > "$F/proc/bootconfig"
$SH "$H/module/service.sh"; sleep 1
ok "негодные значения загрузчика не применяются" "$(gp ro.boot.vbmeta.size)$(gp ro.boot.vbmeta.digest)" "77$D"

k takeover >/dev/null
ok "takeover выключил три ключа" "$(cat "$V/toggle_prop_handler.val" "$V/toggle_boot_hash.val" "$V/toggle_auto_target.val")" 000
k apps add 'a;b' >/dev/null; ok "неверный пакет отклонён" "$?" 2
k apps add com.bank.app >/dev/null; k apps add com.tmp.x >/dev/null; k apps del com.tmp.x >/dev/null; k target >/dev/null
ok "target сокращён, режим сохранён" "$(tr '\n' ' ' < "$TG")" 'com.google.android.gms com.bank.app! '
ok "права target прежние" "$(stat -c %a "$TG")" 640
k target >/dev/null; k takeover >/dev/null; k restore >/dev/null; ok "restore прошёл" "$?" 0
ok "restore вернул исходное байт в байт" "$(state)" "$S0"

k takeover >/dev/null; k target >/dev/null; echo com.mine >> "$TG"; $SH "$H/module/uninstall.sh" >/dev/null
ok "чужая правка не затёрта" "$(grep -c com.mine "$TG")" 1
ok "копия при этом цела" "$(grep -c com.other.one "$W/backup/target.txt")" 1
cat "$W/backup/target.txt" > "$TG"; cat "$W/backup/target.txt.ours" >/dev/null
sha256sum "$TG" | cut -d' ' -f1 > "$W/backup/target.txt.ours"
$SH "$H/module/uninstall.sh" >/dev/null
ok "удаление убирает свой каталог" "$(ls -d "$W" 2>/dev/null)" ""
ok "после удаления всё как было" "$(state)" "$S0"
echo "проверок: $n, макет: $T"; exit $bad
