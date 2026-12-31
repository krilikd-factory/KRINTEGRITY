#!/bin/sh
# A keybox check must keep every detail whichever shell runs it (the manager's ash at boot,
# Android's mksh from the page) and with or without a network. Uses a generated dummy keybox.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# In mksh an unescaped | inside ${var%|*} means "or": nothing is cut.
if grep -rnE '\$\{[A-Za-z_0-9]+(%%?|##?)(\*?\||[^}]*[^\\"}]\|)' "$ROOT" --include='*.sh' --exclude-dir=tests --exclude-dir=.git | grep -v ':[0-9]*: *#'; then
  fail "unescaped | in a parameter expansion"
fi

python3 - "$T" <<'E'
import subprocess, sys
t = sys.argv[1]
def s(v): return bytes([0x60 + len(v)]) + v.encode()
cbor = b'\xa4\x01\x18\x20\x03' + s('OnePlus') + b'\x07\x1a' + (20261201).to_bytes(4, 'big') + b'\x08' + s('green')
open(t + '/c.cnf', 'w').write('[req]\ndistinguished_name=d\nprompt=no\nx509_extensions=e\n[d]\nCN=k\nO=TEE\n[e]\n'
    '1.3.6.1.4.1.11129.2.1.30=DER:' + ':'.join('%02x' % b for b in cbor) + '\n')
subprocess.run(['openssl', 'req', '-x509', '-newkey', 'ec', '-pkeyopt', 'ec_paramgen_curve:P-256', '-nodes', '-days', '12',
    '-keyout', t + '/k.pem', '-out', t + '/leaf.pem', '-config', t + '/c.cnf', '-set_serial', '0x1fda4e5935963842f0cda52d11428811'],
    check=True, stderr=subprocess.DEVNULL)
open(t + '/keybox.xml', 'w').write('<AndroidAttestation><Keybox DeviceID="x"><Key algorithm="ecdsa"><CertificateChain>'
    '<Certificate format="pem">\n' + open(t + '/leaf.pem').read() + '</Certificate></CertificateChain></Key></Keybox></AndroidAttestation>\n')
E
SER=1fda4e5935963842f0cda52d11428811
mkdir -p "$T/m/webroot/json" "$T/data/cache" "$T/data/config/val" "$T/omk" "$T/tmp"
cp -r "$ROOT/features" "$ROOT/lib" "$T/m/"
cat >> "$T/m/lib/common.sh" <<X2

SPECTER_DIR=$T/data; CONFIG_DIR=$T/data/config; OMK_DIR=$T/omk; OMK_MODULE=$T/none
detect_keystore_manager() { KSM=omk; KSM_KEYBOX=$T/keybox.xml; }
check_network() { [ -e $T/online ]; }
download() {
  [ -e $T/online ] || { echo x >> $T/offline_downloads; return 1; }
  case "\$1" in *catalog*) if [ -n "\${2:-}" ]; then cp $T/catalog.json "\$2"; else cat $T/catalog.json; fi ;; *) return 1 ;; esac
}
X2
printf '{"entries":[{"id":"a","source":"TAKR","version":"85","serial":"%s","text":"85","revoked":false,"softbanned":false,"rkp":true,"expires_at":""}],"latest":{"TAKR":"85"},"working":{"source":"TAKR"}}' "$SER" > "$T/catalog.json"
export TMPDIR="$T/tmp"
check() { # shell label source version
  $1 "$T/m/features/keybox_info.sh" --fresh >/dev/null 2>&1 || fail "$1 $2: exit"
  python3 - "$T/m/webroot/json" "$1 $2" "$3" "$4" "${5:-False}" <<'E' || exit 1
import json, sys
d, label, src, ver, revoked = sys.argv[1:]
k = json.load(open(d + '/keybox_info.json'))
assert json.load(open(d + '/state.json'))['keybox'] == k, label + ': the page sees other data'
got = (k['source'], k['source_version'], k['rkp_brand'], k['rkp_vb_state'], bool(k['expires_at']), k['cert_validity'], str(k['revoked']))
want = (src, ver, 'OnePlus', 'green', True, 'valid', revoked)
if got != want: sys.exit('FAIL: %s: %s, expected %s' % (label, got, want))
E
}
n=0
for sh in mksh "busybox ash"; do
  command -v "${sh%% *}" >/dev/null 2>&1 || { [ "${CI:-}" = "" ] || fail "$sh is missing"; echo "skip: $sh"; continue; }
  n=$((n + 1)); rm -f "$T"/data/cache/* "$T"/data/config/val/* "$T/offline_downloads"
  touch "$T/online"; check "$sh" online TAKR 85
  rm "$T/online"; check "$sh" "offline, catalog kept" TAKR 85
  rm -f "$T"/data/cache/* "$T/offline_downloads"; check "$sh" "offline, no catalog" Imported ""
  if grep -q . "$T/offline_downloads" 2>/dev/null && [ "$(wc -l < "$T/offline_downloads")" -gt 1 ]; then fail "$sh: the catalog was requested without a network"; fi
  echo TAKR > "$T/data/config/val/keybox_import_source.val"; echo "$SER" > "$T/data/config/val/keybox_import_serial.val"
  echo 636 > "$T/data/config/val/keybox_import_version.val"; check "$sh" "import stamp" TAKR 636
  printf '{"entries":{"%s":{"status":"REVOKED","reason":"KEY_COMPROMISE"}}}' "$SER" > "$T/data/cache/google_revocation.json"
  check "$sh" revoked TAKR 636 True
done
[ "$n" -gt 0 ] || fail "no shell to test with"
echo "keybox_info: ALL PASSED ($n shells)"
