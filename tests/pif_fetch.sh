#!/bin/sh
# Pixel data is downloaded only from a server with a valid certificate, with no fallback that skips the check.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd); S="$ROOT/krintegrity_backends/pif/autopif4.sh"
T=$(mktemp -d); trap 'kill "$P" 2>/dev/null || true; rm -rf "$T"' EXIT; P=""
fail() { echo "FAIL: $*" >&2; exit 1; }
[ "$(grep -c 'no-check-certificate' "$S")" -eq 2 ] || fail "a download outside fetch skips the certificate check"
{ echo 'warn() { echo "W: $@"; }'; echo 'wget() { echo called >> "$T/wget"; echo data > "$T/out"; }'
  sed -n '/^CURL="";/,/^if date -D/p' "$S" | sed '$d'; echo '"$@"'; } > "$T/f.sh"
openssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj /CN=localhost -addext subjectAltName=DNS:localhost \
  -keyout "$T/key" -out "$T/crt" 2>/dev/null
mkdir "$T/www"; echo hello > "$T/www/a"
python3 - "$T" <<'PY' &
import functools, http.server, ssl, sys
t = sys.argv[1]
h = functools.partial(http.server.SimpleHTTPRequestHandler, directory=t + '/www')
h.log_message = None
s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), h)
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(t + '/crt', t + '/key')
s.socket = c.wrap_socket(s.socket, server_side=True)
open(t + '/port.tmp', 'w').write(str(s.server_port)); __import__('os').rename(t + '/port.tmp', t + '/port')
s.serve_forever()
PY
P=$!
n=0; while [ ! -f "$T/port" ]; do n=$((n + 1)); [ "$n" -lt 50 ] || fail "no test server"; sleep 0.1; done
U="https://localhost:$(cat "$T/port")/a"
export T NO_PROXY=localhost no_proxy=localhost
if sh "$T/f.sh" fetch "$T/out" "$U" >/dev/null 2>&1; then fail "an unknown certificate was accepted"; fi
[ ! -e "$T/out" ] && [ ! -e "$T/wget" ] || fail "the refusal was bypassed"
CURL_CA_BUNDLE="$T/crt" sh "$T/f.sh" fetch "$T/out" "$U" "https://flash.android.com" >/dev/null 2>&1 || fail "a good certificate was refused"
[ "$(cat "$T/out")" = hello ] || fail "wrong content"
CURL_CA_BUNDLE="$T/crt" sh "$T/f.sh" fetch_headers "$T/h" "$U" >/dev/null 2>&1
grep -q '^Last-Modified: .*GMT$' "$T/h" || fail "no release date in the headers"
if sh "$T/f.sh" fetch "$T/out" "http://localhost/a" >/dev/null 2>&1; then fail "plain http was accepted"; fi
echo "pif_fetch: OK"
