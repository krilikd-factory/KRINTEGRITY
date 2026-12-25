. "$MODPATH/lib.sh"
mkdir -p "$WD" || abort "! Не создать $WD"
if [ ! -f "$APPS" ]; then
  printf '# Приложения, которым нужен Tricky Store. По одному в строке.\ncom.google.android.gms\ncom.google.android.gsf\ncom.android.vending\n' > "$APPS"
fi
[ -d "$ADB/modules/tricky_store" ] || ui_print "! Tricky Store не найден"
[ -d "$ADB/modules/playintegrityfork" ] || ui_print "! Play Integrity Fork не найден"
set_perm_recursive "$MODPATH" 0 0 0755 0644
ui_print "- После перезагрузки vbmeta будет как от загрузчика"
ui_print "- Настройки других модулей не изменены"
ui_print "- Кнопка действия покажет состояние"
