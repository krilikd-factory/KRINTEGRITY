#!/bin/sh
# The folder listing behind the WebUI keybox picker, and the WebUI texts around it.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL file_browse: $*" >&2; exit 1; }
D="$T/Мои файлы \$(x) 'q'"
mkdir -p "$D/Папка" "$D/b dir" "$T/empty"
printf '<AndroidAttestation><Keybox DeviceID="x"/></AndroidAttestation>' > "$D/my keybox.XML"
printf '<map/>' > "$D/[other].xml"
printf '<Keybox/>' > "$D/note.txt"
ln -s "my keybox.XML" "$D/link.xml"
printf 'D\t%s\nd\tb dir\nd\tПапка\nf\t[other].xml\nk\tmy keybox.XML\n' "$D" > "$T/want"
n=0
for s in sh dash bash mksh "busybox ash"; do
  command -v ${s%% *} >/dev/null 2>&1 || continue
  n=$((n+1))
  $s "$ROOT/features/file_browse.sh" "$D//" > "$T/out" || fail "$s: exit code"
  { head -n 1 "$T/out"; tail -n +2 "$T/out" | LC_ALL=C sort; } | cmp -s - "$T/want" || { cat "$T/out"; fail "$s: listing"; }
  [ "$($s "$ROOT/features/file_browse.sh" "$T/empty")" = "$(printf 'D\t%s' "$T/empty")" ] || fail "$s: empty folder"
  $s "$ROOT/features/file_browse.sh" / | head -n 1 | grep -qx "$(printf 'D\t/')" || fail "$s: root folder"
  ! $s "$ROOT/features/file_browse.sh" "$T/none" >/dev/null || fail "$s: missing folder accepted"
  ! $s "$ROOT/features/file_browse.sh" relative >/dev/null || fail "$s: relative path accepted"
done
for id in file-sheet file-sheet-list file-sheet-path file-sheet-close sb-keybox-file sb-keybox-file-name; do
  grep -q "id=\"$id\"" "$ROOT/webroot/index.html" || fail "WebUI lost #$id"
done
! grep -q 'hint-eye\|sb-keybox-path' "$ROOT"/webroot/index.html "$ROOT"/webroot/app.js "$ROOT"/webroot/style.css || fail "removed notes or path field are back"
echo "PASS file_browse ($n shells)"
