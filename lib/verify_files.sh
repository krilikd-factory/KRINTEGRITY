# shellcheck shell=sh
# Compare the unpacked module with files.sha256, the list scripts/build-zip.sh adds to the ZIP.
# It catches a damaged download or a partial unpack. It is no signature: the list travels in
# the same archive.
# 0 = every file matches, 1 = damaged (names in VERIFY_BAD), 2 = nothing to compare with.
verify_module_files() {
  VERIFY_BAD=""
  [ -f "$1/files.sha256" ] && command -v sha256sum >/dev/null 2>&1 || return 2
  (cd "$1" && sha256sum -c files.sha256) >/dev/null 2>&1 && return 0
  # Name the files, and do not trust the failure alone: a sha256sum without -c fails too.
  while IFS= read -r _vf_line; do
    _vf_name=${_vf_line#*  }
    [ "$(sha256sum "$1/$_vf_name" 2>/dev/null | cut -d' ' -f1)" = "${_vf_line%%  *}" ] && continue
    VERIFY_BAD="$VERIFY_BAD $_vf_name"
  done < "$1/files.sha256"
  unset _vf_line _vf_name
  [ -z "$VERIFY_BAD" ]
}
