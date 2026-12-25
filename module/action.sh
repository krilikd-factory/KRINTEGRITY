#!/system/bin/sh
sh "${0%/*}/krictl.sh" check
echo
echo "Настройка: su -c 'sh /data/adb/modules/krintegrity/krictl.sh'"
exit 0
