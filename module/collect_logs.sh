#!/system/bin/sh
# KRINTEGRITY diagnostic bundle: run after an install, after pressing Action, or when
# something looks wrong. Writes a single tar.gz with everything needed to diagnose it,
# nothing more (no device IMEI/serial, no app data beyond target.txt/keybox metadata).
MODDIR=${0%/*}
CFG=/data/adb/tricky_store
OUT_DIR=/sdcard/Download
TS=$(date +%Y%m%d_%H%M%S)
WORK=$(mktemp -d /data/local/tmp/krintegrity_log.XXXXXX) || WORK=/data/local/tmp/krintegrity_log.$TS
mkdir -p "$WORK"

{
  echo "== KRINTEGRITY collect_logs $TS =="
  echo "module.prop:"; cat "$MODDIR/module.prop" 2>/dev/null
  echo; echo "device: $(getprop ro.product.model) / $(getprop ro.build.version.release) / API $(getprop ro.build.version.sdk)"
  echo "root: KSU=$KSU APATCH=$APATCH MAGISK=$(command -v magisk >/dev/null 2>&1 && magisk -v)"
} > "$WORK/summary.txt"

echo "== PIF ==" > "$WORK/pif.txt"
ls -la "$MODDIR"/zygisk 2>/dev/null >> "$WORK/pif.txt"
for f in pif.prop custom.pif.prop pif.json custom.pif.json; do
  [ -f "$MODDIR/$f" ] && { echo "--- $f ---" >> "$WORK/pif.txt"; cat "$MODDIR/$f" >> "$WORK/pif.txt"; }
done

{
  echo "== Tricky Store OSS =="
  echo "daemon process:"; pgrep -af TrickyStoreOSS 2>/dev/null
  echo "lock dir:"; ls -la "$MODDIR/.tricky.lock" 2>/dev/null
  echo "config dir listing:"; ls -la "$CFG" 2>/dev/null
  echo "target.txt:"; cat "$CFG/target.txt" 2>/dev/null
  echo "keybox.xml size/hash:"; wc -c "$CFG/keybox.xml" 2>/dev/null; sha256sum "$CFG/keybox.xml" 2>/dev/null
} > "$WORK/tricky_store.txt"

[ -f "$MODDIR/tricky.service.log" ] && cp -a "$MODDIR/tricky.service.log" "$WORK/"

logcat -d -v threadtime 2>/dev/null | grep -iE 'tricky|playintegrity|krintegrity|zygisk' > "$WORK/logcat_filtered.txt" || true
dmesg 2>/dev/null | tail -n 400 > "$WORK/dmesg_tail.txt" || true

mkdir -p "$OUT_DIR"
ARCHIVE="$OUT_DIR/krintegrity_log_$TS.tar.gz"
tar -czf "$ARCHIVE" -C "$(dirname "$WORK")" "$(basename "$WORK")" 2>/dev/null \
  || (cd "$(dirname "$WORK")" && zip -qr "${ARCHIVE%.tar.gz}.zip" "$(basename "$WORK")" && ARCHIVE="${ARCHIVE%.tar.gz}.zip")
rm -rf "$WORK"
echo "KRINTEGRITY: diagnostic bundle written to $ARCHIVE"
