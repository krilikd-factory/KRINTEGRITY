#!/data/data/com.termux/files/usr/bin/bash
# KRINTEGRITY — бэкап конфигов перед миграцией с отдельных модулей.
# Termux + root (KernelSU).  Запуск:  bash krintegrity-backup.sh
set -eu

command -v su >/dev/null 2>&1 || { echo "✗ su не найден — нужен root (KernelSU)"; exit 1; }

TS=$(date +%Y%m%d-%H%M%S)
DEST=/sdcard/KRINTEGRITY-backup
ARCHIVE="$DEST/krintegrity-backup-$TS.tar.gz"
WORK="$(mktemp "${TMPDIR:-/data/local/tmp}/kbk.XXXXXX.sh")"

# привилегированная часть выполняется под root (читает /data/adb/*)
cat > "$WORK" <<'WORKER'
#!/system/bin/sh
set -eu
DEST="$1"; ARCHIVE="$2"
STAGE="$(mktemp -d /data/local/tmp/kbk.XXXXXX)"

copy() {
  if [ -e "$1" ]; then cp -a "$1" "$STAGE/"; echo "  + $1"; else echo "  - нет:  $1"; fi
}

# 1. keystore: keybox.xml, target.txt, security_patch.txt и пр.
copy /data/adb/tricky_store
# 2. пульт Specter/KRINTEGRITY (конфиг, тумблеры)
copy /data/adb/krintegrity
# 3. Play Integrity Fork — твой кастомный отпечаток и исключения
mkdir -p "$STAGE/pif"
for f in custom.pif.json custom.pif.prop custom.app_replace_list.txt \
         skipaddprop skipdelprop skipmatchdevice skippersistprop uninstall.sh; do
  s="/data/adb/modules/playintegrityfork/$f"
  if [ -e "$s" ]; then cp -a "$s" "$STAGE/pif/"; echo "  + pif/$f"; fi
done

# 4. манифест: что стоит сейчас + контрольные суммы (для отката)
{
  echo "# KRINTEGRITY backup — $(date)"
  echo
  echo "## Установленные модули (id | name | version):"
  for m in /data/adb/modules/*/module.prop; do
    [ -f "$m" ] || continue
    printf "  %s | %s | %s\n" \
      "$(sed -n 's/^id=//p' "$m")" \
      "$(sed -n 's/^name=//p' "$m")" \
      "$(sed -n 's/^version=//p' "$m")"
  done
  echo
  echo "## sha256:"
  for f in keybox.xml target.txt security_patch.txt; do
    if [ -f "/data/adb/tricky_store/$f" ]; then sha256sum "/data/adb/tricky_store/$f"; fi
  done
} > "$STAGE/MANIFEST.txt"
echo "  + MANIFEST.txt"

# restore-anchor на /data (переживает удаление всех модулей) — KRINTEGRITY
# подхватит отсюда отпечаток PIF, даже если удалить все 4 модуля до прошивки.
MIG=/data/adb/.krintegrity_migrate
rm -rf "$MIG"; mkdir -p "$MIG/pif"
for f in custom.pif.json custom.pif.prop custom.app_replace_list.txt pif.json autopif.json \
         skipaddprop skipdelprop skipmatchdevice skippersistprop; do
  s="/data/adb/modules/playintegrityfork/$f"
  if [ -e "$s" ]; then cp -af "$s" "$MIG/pif/"; echo "  + anchor pif/$f"; fi
done
chmod -R 0700 "$MIG" 2>/dev/null || true

mkdir -p "$DEST"
tar -czf "$ARCHIVE" -C "$STAGE" .
chmod 0644 "$ARCHIVE" 2>/dev/null || true
rm -rf "$STAGE"
WORKER

echo "→ Бэкап → $ARCHIVE"
echo
su -c "sh '$WORK' '$DEST' '$ARCHIVE'"
rm -f "$WORK"

echo
echo "→ Содержимое архива:"
su -c "tar -tzf '$ARCHIVE'" | sed 's/^/   /'
echo
echo "✓ Готово:"
su -c "ls -lh '$ARCHIVE'"
echo
echo "⚠ keybox.xml внутри архива — конфиденциально, никуда не выкладывай."
