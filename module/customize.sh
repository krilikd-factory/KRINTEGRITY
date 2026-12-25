# shellcheck disable=SC2034,SC2086
# KRINTEGRITY = Play Integrity Fork (device-prop spoofing, upstream osm0sis/chiteroman)
# + Tricky Store OSS (keystore attestation, upstream beakthoven/TrickyStoreOSS), merged under one id.
SKIPUNZIP=0
MIN_SDK=29
CONFIG_DIR=/data/adb/tricky_store

if [ "$BOOTMODE" != true ]; then
  ui_print "! Please install in Magisk Manager or KernelSU Manager"
  abort "! Install from recovery is NOT supported"
fi
if [ "$KSU" = true ] && [ "${KSU_VER_CODE:-0}" -lt 10670 ]; then
  abort "! Please update your KernelSU and KernelSU Manager"
fi

ui_print "- Installing KRINTEGRITY $(grep_prop version "$TMPDIR/module.prop")"
ui_print "  (Play Integrity Fork + Tricky Store OSS, one module)"
ui_print ""

case "$ARCH" in
  arm64) ABI_DIR="arm64-v8a" ;;
  arm)   ABI_DIR="armeabi-v7a" ;;
  x64)   ABI_DIR="x86_64" ;;
  x86)   ABI_DIR="x86" ;;
  *)     abort "! Unsupported architecture: $ARCH" ;;
esac
[ "$API" -lt "$MIN_SDK" ] && abort "! Unsupported SDK: $API. Minimum required is $MIN_SDK"
ui_print "- Device: $ARCH, SDK $API"
ui_print ""

# --- Replace any standalone component this module absorbs ---
for remove_id in playintegrityfork playintegrityfix tricky_store teesim oh_my_keymint specter safetynet-fix; do
  if [ -d "/data/adb/modules/$remove_id" ] && [ "$remove_id" != "krintegrity" ]; then
    touch "/data/adb/modules/$remove_id/remove"
    ui_print "! $(grep_prop name "/data/adb/modules/$remove_id/module.prop" 2>/dev/null || echo "$remove_id") will be removed on next reboot (merged into KRINTEGRITY)"
  fi
done

# --- Drop the ABI dirs this device does not need, matching PIF/Tricky Store upstream layout ---
for d in arm64-v8a armeabi-v7a x86 x86_64; do
  [ "$d" = "$ABI_DIR" ] && continue
  rm -rf "$MODPATH/zygisk/$d.so" "$MODPATH/lib_ts/$d"
done
if [ -f "$MODPATH/zygisk/$ABI_DIR.so" ]; then
  ui_print "- PIF zygisk module present for $ABI_DIR"
else
  ui_print "! No PIF zygisk binary for $ABI_DIR, device-prop spoofing runs in scripts-only mode"
fi

# --- Flatten the Tricky Store libs the way its own installer does ---
if [ -d "$MODPATH/lib_ts/$ABI_DIR" ]; then
  mv "$MODPATH/lib_ts/$ABI_DIR/libTrickyStoreOSS.so" "$MODPATH/libTrickyStoreOSS.so"
  mv "$MODPATH/lib_ts/$ABI_DIR/libinject.so" "$MODPATH/inject"
  chmod 755 "$MODPATH/inject"
fi
rm -rf "$MODPATH/lib_ts"

# --- Run PIF's own common setup (DenyList housekeeping, conflicting ROM app hiding) ---
if [ -d "$MODPATH/zygisk" ] && [ -f "$MODPATH/zygisk/$ABI_DIR.so" ]; then
  . "$MODPATH/common_func.sh"
  . "$MODPATH/common_setup.sh"
else
  rm -rf "$MODPATH/zygisk"
fi

# --- Tricky Store OSS keystore config: seed on first install only, never overwrite a user's own files ---
if [ ! -d "$CONFIG_DIR" ]; then
  ui_print "- Creating keystore configuration directory"
  mkdir -p "$CONFIG_DIR"
fi
if [ ! -f "$CONFIG_DIR/keybox.xml" ]; then
  ui_print "- Seeding AOSP software keybox (replace with your own device's keybox.xml for hardware-backed attestation)"
  cp -af "$MODPATH/keybox.xml" "$CONFIG_DIR/keybox.xml"
fi
if [ ! -f "$CONFIG_DIR/target.txt" ]; then
  ui_print "- Seeding default target scope"
  cp -af "$MODPATH/target.txt" "$CONFIG_DIR/target.txt"
fi
rm -f "$MODPATH/keybox.xml" "$MODPATH/target.txt"

chmod 755 "$MODPATH/tricky_daemon" "$MODPATH/inject" 2>/dev/null || true

ui_print ""
ui_print "- Done. Reboot, then press [Action] once to match this device's props."
