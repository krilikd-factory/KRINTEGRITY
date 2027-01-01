#!/system/bin/sh
# Read-only folder listing for the WebUI file picker: folders and XML files of one directory.
# Usage: file_browse.sh <absolute directory>
# Output, tab separated: "D <directory>", then "d <folder>", "k <keybox XML>", "f <other XML>".
_dir="${1:-/sdcard}"
case "$_dir" in
  /*) ;;
  *) echo "ERR path must be absolute"; exit 2 ;;
esac
while [ "$_dir" != "/" ] && [ "${_dir%/}" != "$_dir" ]; do _dir="${_dir%/}"; done
# Some root managers run commands where the emulated /sdcard is not mounted.
if [ "$_dir" = "/sdcard" ] && ! ls "$_dir/" >/dev/null 2>&1; then _dir=/data/media/0; fi
[ -d "$_dir" ] && ls "$_dir/" >/dev/null 2>&1 || { echo "ERR cannot open folder"; exit 1; }

_tab=$(printf '\t')
_nl='
'
_base="${_dir%/}"
printf 'D\t%s\n' "$_dir"
set --
for _p in "$_base"/*; do
  _n="${_p##*/}"
  # A name with a tab or a line break cannot be sent as one record.
  case "$_n" in *"$_tab"*|*"$_nl"*) continue ;; esac
  if [ -d "$_p" ]; then
    printf 'd\t%s\n' "$_n"
  else
    case "$_n" in *.[xX][mM][lL]) [ -f "$_p" ] && [ ! -L "$_p" ] && set -- "$@" "$_p" ;; esac
  fi
done
[ "$#" -gt 0 ] || exit 0
_keys=$(grep -l '<Keybox' "$@" /dev/null 2>/dev/null)
for _p in "$@"; do
  case "$_nl$_keys$_nl" in
    *"$_nl$_p$_nl"*) printf 'k\t%s\n' "${_p##*/}" ;;
    *) printf 'f\t%s\n' "${_p##*/}" ;;
  esac
done
exit 0
