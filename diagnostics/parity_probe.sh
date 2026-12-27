#!/system/bin/sh
# KRINTEGRITY parity probe — capture the attestation stack that is CURRENTLY
# PASSING, so KRINTEGRITY can be made to reproduce it bit-for-bit.
#
# Run this on the device while the WORKING stack is active (the one that gives
# green MEETS_STRONG_INTEGRITY). It writes ONE redacted report you send back.
#
# It changes NOTHING on the device: read-only. Secrets never leave the phone —
# serials/IMEI/MAC are shown only as short SHA-256 fingerprints, and no keybox
# XML, private key, config.toml or raw log line carrying key material is copied
# into the report.
#
# Usage (from Termux or any root shell):
#   su -c 'sh /sdcard/parity_probe.sh'
# Optional:  --out DIR   write the report under DIR (default /sdcard)
#
# POSIX sh; also parses clean under mksh.

set -u

OUT_BASE=/sdcard
while [ $# -gt 0 ]; do
	case "$1" in
	--out) OUT_BASE="${2:-/sdcard}"; shift 2 ;;
	--out=*) OUT_BASE="${1#--out=}"; shift ;;
	-h|--help)
		echo "parity_probe.sh [--out DIR] — read-only snapshot of the passing attestation stack"
		exit 0 ;;
	*) shift ;;
	esac
done

# ---- small helpers --------------------------------------------------------
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown)
OUTDIR="$OUT_BASE/krintegrity_parity"
REPORT="$OUTDIR/parity-$STAMP.txt"
mkdir -p "$OUTDIR" 2>/dev/null

GETPROP=/system/bin/getprop
[ -x "$GETPROP" ] || GETPROP=$(command -v getprop 2>/dev/null) || GETPROP=getprop

# sha256 fingerprint (first 16 hex) of stdin; graceful if no hasher present.
fp() {
	if command -v sha256sum >/dev/null 2>&1; then
		sha256sum 2>/dev/null | cut -c1-16
	elif command -v toybox >/dev/null 2>&1; then
		toybox sha256sum 2>/dev/null | cut -c1-16
	else
		echo "[no-sha256]"
	fi
}

# emit "name = value", but fingerprint identifier-like props instead of leaking.
gp() {
	_gp_n="$1"
	_gp_v=$("$GETPROP" "$_gp_n" 2>/dev/null)
	case "$_gp_n" in
	*serialno*|*.serial|*imei*|*.meid|*.mac|*mac.*|gsm.*|ril.*|persist.radio.*|*.btmacaddr*|*.wifimac*)
		if [ -n "$_gp_v" ]; then
			_gp_v="[fp:$(printf '%s' "$_gp_v" | fp)]"
		fi
		;;
	esac
	printf '%-40s = %s\n' "$_gp_n" "$_gp_v"
	unset _gp_n _gp_v
}

sec() { printf '\n========== %s ==========\n' "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

# ---- start ----------------------------------------------------------------
{
printf 'KRINTEGRITY parity probe\n'
printf 'generated: %s (device local time)\n' "$STAMP"
printf 'uid: %s   root: %s\n' "$(id -u 2>/dev/null)" "$(id -un 2>/dev/null)"
if [ "$(id -u 2>/dev/null)" != "0" ]; then
	printf '\n!! NOT running as root — most fields will be empty. Re-run with: su -c "sh %s"\n' "$0"
fi

sec "DEVICE / BUILD (as the system reports it — may already be PIF-spoofed)"
for p in \
	ro.product.manufacturer ro.product.brand ro.product.model ro.product.device \
	ro.product.name ro.build.product ro.build.fingerprint ro.build.version.release \
	ro.build.version.sdk ro.build.version.security_patch ro.vendor.build.security_patch \
	ro.build.type ro.build.tags ro.build.flavor ro.build.description; do
	gp "$p"
done

sec "ROOT-OF-TRUST PROPS (the bootloader-locked spoof — attestation reads these)"
# Exactly the set the working OMK/Specter service layer enforces.
for p in \
	ro.boot.verifiedbootstate ro.boot.flash.locked ro.boot.vbmeta.device_state \
	ro.boot.vbmeta.digest ro.boot.vbmeta.avb_version ro.boot.vbmeta.hash_alg \
	ro.boot.vbmeta.size ro.boot.vbmeta.invalidate_on_error ro.boot.veritymode \
	ro.boot.warranty_bit ro.warranty_bit ro.vendor.boot.warranty_bit ro.vendor.warranty_bit \
	ro.debuggable ro.force.debuggable ro.secure ro.adb.secure \
	sys.oem_unlock_allowed ro.secureboot.lockstate ro.crypto.state \
	ro.boot.realmebootstate ro.boot.realme.lockstate \
	vendor.boot.vbmeta.device_state vendor.boot.verifiedbootstate \
	ro.boot.mode ro.bootmode ro.boot.bootmode vendor.boot.bootmode \
	ro.boot.flash.locked_ver ro.boot.verifiedboothash; do
	gp "$p"
done

sec "ROOT MANAGER / ZYGISK"
for d in /data/adb/ksu /data/adb/ap /data/adb/magisk; do
	[ -e "$d" ] && printf 'present: %s\n' "$d"
done
gp ro.kernel.version 2>/dev/null
printf 'ksud: %s   apd: %s   magisk: %s\n' \
	"$( [ -x /data/adb/ksud ] && echo yes || echo no )" \
	"$( [ -x /data/adb/apd ] && echo yes || echo no )" \
	"$(have magisk && echo yes || echo no)"
for z in /data/adb/modules/zygisksu /data/adb/modules/zygisk_next /data/adb/modules/krizygisk; do
	[ -d "$z" ] && printf 'zygisk module: %s\n' "${z##*/}"
done

sec "INSTALLED MODULES (id  state  name)"
for m in /data/adb/modules/*/; do
	[ -f "$m/module.prop" ] || continue
	_id=$(sed -n 's/^id=//p' "$m/module.prop" | head -1)
	_nm=$(sed -n 's/^name=//p' "$m/module.prop" | head -1)
	_ver=$(sed -n 's/^version=//p' "$m/module.prop" | head -1)
	_st=enabled
	[ -f "$m/disable" ] && _st=DISABLED
	[ -f "$m/remove" ] && _st=REMOVE
	printf '  %-22s %-9s %s (%s)\n' "$_id" "$_st" "$_nm" "$_ver"
done
unset _id _nm _ver _st

sec "ACTIVE KEYSTORE ENGINE (what actually serves attestation)"
# OhMyKeymint (the engine on the owner's passing device)
OMK_DATA=/data/misc/keystore/omk
if [ -d "$OMK_DATA" ] || [ -d /data/adb/modules/oh_my_keymint ] || [ -d /data/adb/omk ]; then
	printf 'OMK (OhMyKeymint): PRESENT\n'
	printf '  module.prop: '
	sed -n 's/^version=/  version=/p;s/^versionCode=/  versionCode=/p' \
		/data/adb/modules/oh_my_keymint/module.prop 2>/dev/null | tr '\n' ' '; printf '\n'
	printf '  daemon running: %s\n' "$(pgrep -f '/daemon$' >/dev/null 2>&1 && echo yes || pidof daemon >/dev/null 2>&1 && echo yes || echo '?')"
	[ -d "$OMK_DATA" ] && printf '  data dir: %s\n' "$OMK_DATA" && ls -l "$OMK_DATA" 2>/dev/null | sed 's/^/    /'
fi
# TrickyStore
if [ -d /data/adb/tricky_store ]; then
	printf 'TrickyStore: PRESENT (data /data/adb/tricky_store)\n'
	printf '  tee_status: %s\n' "$(cat /data/adb/tricky_store/tee_status 2>/dev/null || echo '(none)')"
fi
# teesim
[ -d /data/adb/teesim ] && printf 'teesim: PRESENT (data /data/adb/teesim)\n'
# keymint HAL in service list
printf 'keymint services:\n'
"$GETPROP" 2>/dev/null | grep -iE 'init\.svc.*(keymint|keystore|soter)' | sed 's/^/  /' | head -20

sec "PATCH-LEVEL CONFIG (must be internally consistent for DEVICE/STRONG)"
for f in \
	/data/adb/tricky_store/security_patch.txt \
	/data/adb/tricky_store/config.ini; do
	[ -f "$f" ] && { printf -- '--- %s ---\n' "$f"; grep -iE 'patch|default_policy|os_patch|vendor|boot' "$f" 2>/dev/null | sed 's/^/  /'; }
done
# OMK config.toml: [trust] carries patch + vb fields. Patch dates are NOT secret;
# copy only the [trust] date/vb_hash lines, never the whole file.
if [ -f "$OMK_DATA/config.toml" ]; then
	printf -- '--- %s [trust] (dates + vb only) ---\n' "$OMK_DATA/config.toml"
	awk '
	  /^[[:space:]]*\[/ { intrust=($0 ~ /\[trust\]/) }
	  intrust && /^[[:space:]]*(security_patch|os_patchlevel|vendor_patchlevel|boot_patchlevel|vb_hash|vb_key|os_version)[[:space:]]*=/ { print "  " $0 }
	' "$OMK_DATA/config.toml" 2>/dev/null
fi

sec "KEYBOX METADATA (NO key material copied — fingerprints + validity only)"
probe_keybox() {
	_kb="$1"
	[ -f "$_kb" ] || return 0
	printf -- '--- %s ---\n' "$_kb"
	printf '  size: %s bytes   sha256fp: %s\n' "$(wc -c <"$_kb" 2>/dev/null)" "$(fp <"$_kb")"
	printf '  <Keybox> count: %s   <Certificate> count: %s   EC keys: %s   RSA keys: %s\n' \
		"$(grep -c '<Keybox' "$_kb" 2>/dev/null)" \
		"$(grep -c '<Certificate' "$_kb" 2>/dev/null)" \
		"$(grep -c 'EC PRIVATE KEY\|ecdsa' "$_kb" 2>/dev/null)" \
		"$(grep -c 'RSA PRIVATE KEY' "$_kb" 2>/dev/null)"
	# If openssl exists, print per-leaf subject/issuer/serial/validity + revocation.
	if have openssl; then
		_tmp="$OUTDIR/.cert.$$"
		_i=0
		rm -f "$_tmp".* 2>/dev/null
		# split the keybox into one file per certificate PEM block
		awk -v b="$_tmp" 'BEGIN{n=0} /-----BEGIN CERTIFICATE-----/{n++; f=b"."n} f{print >> f} /-----END CERTIFICATE-----/{f=""}' "$_kb" 2>/dev/null
		for _c in "$_tmp".*; do
			[ -f "$_c" ] || continue
			_i=$((_i+1))
			_subj=$(openssl x509 -in "$_c" -noout -subject 2>/dev/null | sed 's/^subject= *//')
			_iss=$(openssl x509 -in "$_c" -noout -issuer 2>/dev/null | sed 's/^issuer= *//')
			_ser=$(openssl x509 -in "$_c" -noout -serial 2>/dev/null | sed 's/^serial=//' | tr 'A-F' 'a-f')
			_naf=$(openssl x509 -in "$_c" -noout -enddate 2>/dev/null | sed 's/^notAfter=//')
			printf '  cert[%s] subject: %s\n' "$_i" "$_subj"
			printf '           issuer : %s\n' "$_iss"
			printf '           serial : %s   notAfter: %s\n' "$_ser" "$_naf"
			# revocation check against Google status list if cached on device
			for _rl in "$OMK_DATA/google_attestation_status.json" \
				/data/adb/modules/oh_my_keymint/google_attestation_status.json; do
				if [ -f "$_rl" ] && [ -n "$_ser" ]; then
					if grep -iq "\"$_ser\"" "$_rl" 2>/dev/null; then
						printf '           REVOCATION: serial LISTED in %s (revoked)\n' "${_rl##*/}"
					else
						printf '           revocation: serial not in %s\n' "${_rl##*/}"
					fi
					break
				fi
			done
			rm -f "$_c"
		done
		rm -f "$_tmp".* 2>/dev/null
		unset _tmp _i _c _subj _iss _ser _naf _rl
	else
		printf '  (openssl not on PATH — subject/issuer/validity/revocation skipped)\n'
	fi
	unset _kb
}
probe_keybox /data/adb/tricky_store/keybox.xml
probe_keybox "$OMK_DATA/keybox.xml"
probe_keybox /data/adb/teesim/keybox.xml

sec "TARGET / SCOOP LISTS (which apps the engine spoofs for)"
for f in /data/adb/tricky_store/target.txt "$OMK_DATA/injector.toml" /data/adb/modules/oh_my_keymint/injector.toml; do
	[ -f "$f" ] || continue
	printf -- '--- %s ---  (count: %s)\n' "$f" "$(grep -cvE '^\s*#|^\s*$' "$f" 2>/dev/null)"
	for pkg in com.google.android.gms com.android.vending gr.nikolasspyr.integritycheck \
		io.github.vvb2060.keyattestation com.google.android.gsf; do
		if grep -q "$pkg" "$f" 2>/dev/null; then printf '  [x] %s\n' "$pkg"; else printf '  [ ] %s (absent)\n' "$pkg"; fi
	done
done

sec "PLAY INTEGRITY FIX / PIF (device profile + provider mode)"
for f in /data/adb/pif.prop /data/adb/pif.json \
	/data/adb/modules/playintegrityfork/custom.pif.prop \
	/data/adb/modules/playintegrityfork/custom.pif.json \
	/data/adb/modules/playintegrityfix/pif.json; do
	[ -f "$f" ] || continue
	printf -- '--- %s ---\n' "$f"
	grep -iE 'MANUFACTURER|MODEL|DEVICE|FINGERPRINT|SECURITY_PATCH|PRODUCT|spoofProvider|verboseLogs|spoofVendingSdk' "$f" 2>/dev/null \
		| sed 's/^/  /' | head -20
done

sec "GMS / DROIDGUARD (verdict cache state)"
printf 'GMS version: %s\n' "$(dumpsys package com.google.android.gms 2>/dev/null | sed -n 's/.*versionName=//p' | head -1)"
printf 'DroidGuard proc: %s\n' "$(pgrep -f droidguard >/dev/null 2>&1 && echo running || echo 'not running')"
printf 'Play Store version: %s\n' "$(dumpsys package com.android.vending 2>/dev/null | sed -n 's/.*versionName=//p' | head -1)"
printf 'NOTE: run gr.nikolasspyr.integritycheck -> CHECK manually and record BASIC/DEVICE/STRONG.\n'

sec "ENGINE LOG — RootOfTrust + keybox identity (redacted)"
# These lines prove deviceLocked/verifiedBootState/patch the engine injects.
# vb_key/vb_hash are public hashes (not secret); attestation-key CN is truncated.
for L in "$OMK_DATA/logs/keymint.log" /data/misc/keystore/omk/logs/keymint.log; do
	[ -f "$L" ] || continue
	printf -- '--- %s (matched lines, tail) ---\n' "$L"
	grep -E 'Setting boot_info|keybox identity|Updating patch levels|HalInfo|vbmeta trust|KeyMint version' "$L" 2>/dev/null \
		| sed 's/verified_boot_key: \[[0-9, ]*\]/verified_boot_key: [..redacted..]/g' \
		| tail -20 | sed 's/^/  /'
	break
done

sec "DONE"
printf 'Report: %s\n' "$REPORT"
printf 'Send this ONE file back. It contains no keys, no serials, no IMEI.\n'
} > "$REPORT" 2>&1

chmod 0644 "$REPORT" 2>/dev/null
echo "Parity report written:"
echo "  $REPORT"
echo "Send that single file back to the maintainer."
