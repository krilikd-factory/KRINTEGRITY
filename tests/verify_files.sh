#!/bin/sh
# The file list in the ZIP: a good unpack passes, a damaged or missing file is named.
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
bash "$ROOT/scripts/build-zip.sh" "$T/k.zip" >/dev/null
unzip -q "$T/k.zip" -d "$T/m"
[ "$(find "$T/m" -type f ! -path "$T/m/META-INF/*" | wc -l)" -eq "$(($(wc -l < "$T/m/files.sha256") + 2))" ] || fail "the list does not cover the package"
rm -rf "$T/m/META-INF"; printf 'x=1\n' >> "$T/m/module.prop"
check() { # shell
  _c=0; $1 -c '. "$1/lib/verify_files.sh"; r=0; verify_module_files "$2" || r=$?; echo "$r$VERIFY_BAD"' x "$ROOT" "$T/m"
}
for s in sh dash mksh "busybox sh" bash; do
  command -v "${s%% *}" >/dev/null 2>&1 || continue
  [ "$(check "$s")" = 0 ] || fail "$s: a good package: $(check "$s")"
  cp "$T/m/action.sh" "$T/keep"; echo >> "$T/m/action.sh"; mv "$T/m/service.sh" "$T/gone"
  [ "$(check "$s")" = "1 action.sh service.sh" ] || fail "$s: a damaged package: $(check "$s")"
  cp "$T/keep" "$T/m/action.sh"; mv "$T/gone" "$T/m/service.sh"
done
# A sha256sum without -c must not stop a good install; a ZIP without the list is not checked.
mkdir "$T/bin"; real=$(command -v sha256sum)
printf '#!/bin/sh\n[ "$1" != -c ] || exit 1\nexec %s "$@"\n' "$real" > "$T/bin/sha256sum"; chmod 755 "$T/bin/sha256sum"
[ "$(PATH="$T/bin:$PATH" check sh)" = 0 ] || fail "sha256sum without -c"
rm "$T/m/files.sha256"; [ "$(check sh)" = 2 ] || fail "no list"
# The check stands before the first change on the phone.
v=$(grep -n '^_vf_rc=0; verify_module_files' "$ROOT/customize.sh" | cut -d: -f1)
p=$(grep -n '^ksm_enforce_singleton\|^purge_conflicting_modules\|^mkdir' "$ROOT/customize.sh" | head -1 | cut -d: -f1)
[ "$v" -lt "$p" ] || fail "the check runs after changes"
echo "verify_files: OK"
