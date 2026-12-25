MODPATH="${0%/*}"
# Leave /data/adb/tricky_store (the user's keybox.xml, target.txt) in place: another
# Tricky Store install, or a future KRINTEGRITY install, can reuse it.
rm -rf "$MODPATH/.tricky.lock" "$MODPATH/.service.lock"
