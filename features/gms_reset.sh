#!/system/bin/sh
set -e
MODDIR=${0%/*}
. "$MODDIR/../lib/common.sh"
. "$MODDIR/../lib/integrity.sh"

# features/gms_reset.sh --confirmed: clear ALL data of Google Play services.
#
# Last resort for a verdict that stays wrong while keybox, engine and fingerprint are fine: Play
# services keeps its old evaluation of the device and usually refreshes it by itself in some
# days. The price is high: every Google account is signed out, Wallet cards are gone and a watch
# has to be paired again. So nothing in the module calls this by itself. Only the WebUI button
# does, after a warning, and never while Google confirms full integrity.

GMS_PKG=com.google.android.gms
[ "${1:-}" = "--confirmed" ] || { echo "GMS_RESET=not_confirmed"; exit 2; }

detect_keystore_manager
if integrity_google_full; then
  log_i "GMS_RESET" "Google confirms full integrity, a reset is not needed"
  echo "GMS_RESET=not_needed"
  exit 0
fi
if ! pm list packages 2>/dev/null | grep -Fxq "package:$GMS_PKG"; then
  log_w "GMS_RESET" "$GMS_PKG is not installed"
  echo "GMS_RESET=no_gms"
  exit 0
fi

log_w "GMS_RESET" "Clearing all data of $GMS_PKG at the user's request"
am force-stop "$GMS_PKG" >/dev/null 2>&1 || true
if pm clear "$GMS_PKG" 2>/dev/null | grep -q Success; then
  rm -f "$INTEGRITY_GOOGLE" 2>/dev/null || true
  log_i "GMS_RESET" "Data cleared"
  echo "GMS_RESET=done"
else
  log_e "GMS_RESET" "pm clear $GMS_PKG failed"
  echo "GMS_RESET=failed"
  exit 1
fi
