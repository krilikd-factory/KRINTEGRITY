#!/system/bin/sh
MODDIR=${0%/*}
. "$MODDIR/lib.sh"
(
  until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
  # BRENE пишет свой vbmeta.size и после загрузки, поэтому проверка повторяется.
  for t in ${KI_WAITS:-3 15 45}; do sleep "$t"; fix_vbmeta; done
  log "загрузка: проверка закончена"
) &
