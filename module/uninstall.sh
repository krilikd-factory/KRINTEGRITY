#!/system/bin/sh
MODDIR=${0%/*}
. "$MODDIR/lib.sh"
# Если что-то вернуть нельзя, копии остаются на месте. Удаляются только свои файлы, по именам.
if sh "$MODDIR/krictl.sh" restore; then
  rm -f "${WD:?}/apps.txt" "${WD:?}/krintegrity.log" "${WD:?}/krintegrity.log.old"
  rmdir "${WD:?}/backup" "${WD:?}" 2>/dev/null
fi
exit 0
