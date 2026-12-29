# shellcheck shell=sh
# Minimal TOML helpers for the KriKey backend.

# -- TOML helpers (private) --
# Deliberately minimal: only understands the shapes KRINTEGRITY owns (a
# top-level `scoop = [...]` array and scalar `KEY = VALUE` lines inside the
# [main] and [trust] tables), not the full TOML grammar. Every table lookup is
# section-scoped: identically named keys in [crypto] or another table are never
# read, replaced, or removed.

_toml_read_scoop() {
  _trs_file="$1"
  [ -f "$_trs_file" ] || return 0
  awk '
    BEGIN { capture = 0 }
    {
      line = $0
      if (!capture) {
        if (line ~ /^[ ]*scoop[ ]*=/) {
          capture = 1
          sub(/^[ ]*scoop[ ]*=[ ]*/, "", line)
        } else {
          next
        }
      }
      while (match(line, /"[^"]*"/)) {
        print substr(line, RSTART + 1, RLENGTH - 2)
        line = substr(line, RSTART + RLENGTH)
      }
      if (line ~ /\]/) capture = 0
    }
  ' "$_trs_file"
}

# stdin packages → rewrite scoop in FILE; leave other keys alone.
_toml_write_scoop() {
  _tws_file="$1"
  [ -f "$_tws_file" ] || { unset _tws_file; return 1; }

  _tws_block="${_tws_file}.block.$$"
  {
    printf 'scoop = [\n'
    while IFS= read -r _tws_pkg || [ -n "$_tws_pkg" ]; do
      [ -z "$_tws_pkg" ] && continue
      printf '  "%s",\n' "$_tws_pkg"
    done
    printf ']\n'
  } > "$_tws_block"

  _tws_tmp="${_tws_file}.new.$$"

  if grep -Eq '^[ ]*scoop[ ]*=' "$_tws_file"; then
    awk -v blockfile="$_tws_block" '
      function emit(   line) { while ((getline line < blockfile) > 0) print line; close(blockfile) }
      {
        if (capture) { if ($0 ~ /\]/) capture = 0; next }
        if ($0 ~ /^[ ]*scoop[ ]*=/) {
          emit()
          if ($0 !~ /\]/) capture = 1
          next
        }
        print
      }
    ' "$_tws_file" > "$_tws_tmp"
  elif grep -Eq '^[ ]*\[' "$_tws_file"; then
    awk -v blockfile="$_tws_block" '
      function emit(   line) { while ((getline line < blockfile) > 0) print line; close(blockfile) }
      BEGIN { injected = 0 }
      {
        if (!injected && $0 ~ /^[ ]*\[/) { emit(); injected = 1 }
        print
      }
    ' "$_tws_file" > "$_tws_tmp"
  else
    cat "$_tws_block" > "$_tws_tmp"
    if [ -s "$_tws_file" ]; then
      printf '\n' >> "$_tws_tmp"
      cat "$_tws_file" >> "$_tws_tmp"
    fi
  fi

  _ksm_inplace_from "$_tws_tmp" "$_tws_file" || {
    rm -f "$_tws_tmp" "$_tws_block"
    unset _tws_file _tws_block _tws_tmp _tws_pkg
    return 1
  }
  rm -f "$_tws_tmp" "$_tws_block"
  unset _tws_file _tws_block _tws_tmp _tws_pkg
}

# VALUE must already be TOML-shaped (quoted string, bare number/bool/array, …).
# TABLE is deliberately restricted to the two tables this module owns.
# Net bracket depth of one TOML line, ignoring brackets inside basic ("...")
# and literal ('...') strings and everything after a bare # comment. A
# multiline array value ends where the running depth returns to zero, so
# "1, # ]" or "\"a]\"" inside the array never cuts the removal short.
_TOML_AWK_DEPTH='
function toml_depth(s,   i, n, c, q, d) {
  d = 0; q = ""; n = length(s)
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1)
    if (q == "\"") { if (c == "\\") i++; else if (c == "\"") q = ""; continue }
    if (q != "") { if (c == q) q = ""; continue }
    if (c == "\"" || c == "\047") { q = c; continue }
    if (c == "#") break
    if (c == "[") d++
    else if (c == "]") d--
  }
  return d
}
'

_toml_set_table_key() {
  _tsk_file="$1" _tsk_table="$2" _tsk_key="$3" _tsk_val="$4"
  case "$_tsk_table" in main|trust) ;; *) return 1 ;; esac
  [ -f "$_tsk_file" ] || { unset _tsk_file _tsk_table _tsk_key _tsk_val; return 1; }

  _tsk_tmp="${_tsk_file}.new.$$"
  if grep -Eq "^[[:space:]]*\\[$_tsk_table\\][[:space:]]*(#.*)?$" "$_tsk_file"; then
    awk -v table="$_tsk_table" -v key="$_tsk_key" -v val="$_tsk_val" "$_TOML_AWK_DEPTH"'
      BEGIN { in_table = 0; written = 0; array_tail = 0 }
      {
        # Replacing only the first line of a multiline array leaves its values
        # behind as bare TOML keys (for example "    1,"). Consume the complete
        # old value through its closing bracket before writing the new one.
        if (array_tail > 0) {
          array_tail += toml_depth($0)
          if (array_tail <= 0) array_tail = 0
          next
        }
      }
      /^[[:space:]]*\[/ {
        if (in_table && !written) { print key " = " val; written = 1 }
        in_table = ($0 ~ ("^[[:space:]]*\\[" table "\\][[:space:]]*(#.*)?$"))
        print
        next
      }
      {
        if (in_table && !written && $0 ~ ("^[[:space:]]*" key "[[:space:]]*=")) {
          print key " = " val
          written = 1
          rhs = $0
          sub(/^[^=]*=/, "", rhs)
          array_tail = toml_depth(rhs)
          if (array_tail < 0) array_tail = 0
          next
        }
        print
      }
      END {
        if (in_table && !written) print key " = " val
      }
    ' "$_tsk_file" > "$_tsk_tmp"
  else
    cat "$_tsk_file" > "$_tsk_tmp"
    printf '\n[%s]\n%s = %s\n' "$_tsk_table" "$_tsk_key" "$_tsk_val" >> "$_tsk_tmp"
  fi

  _ksm_inplace_from "$_tsk_tmp" "$_tsk_file" || {
    rm -f "$_tsk_tmp"
    unset _tsk_file _tsk_table _tsk_key _tsk_val _tsk_tmp
    return 1
  }
  rm -f "$_tsk_tmp"
  unset _tsk_file _tsk_table _tsk_key _tsk_val _tsk_tmp
}

_toml_get_table_key() {
  _tgk_file="$1" _tgk_table="$2" _tgk_key="$3"
  case "$_tgk_table" in main|trust) ;; *) return 1 ;; esac
  [ -f "$_tgk_file" ] || return 1
  awk -v table="$_tgk_table" -v key="$_tgk_key" '
    BEGIN { in_table = 0 }
    /^[[:space:]]*\[/ { in_table = ($0 ~ ("^[[:space:]]*\\[" table "\\][[:space:]]*(#.*)?$")); next }
    in_table && $0 ~ ("^[[:space:]]*" key "[[:space:]]*=") {
      sub(/^[^=]*=[[:space:]]*/, "")
      sub(/[[:space:]]*$/, "")
      sub(/^"/, ""); sub(/"$/, "")
      print
      exit
    }
  ' "$_tgk_file"
  unset _tgk_file _tgk_table _tgk_key
}

# Repair the exact orphan tails produced by the former one-line delay writer.
# Only bare integer lines and their lone closing bracket immediately following a
# managed inline [0, 0] value are removed. Every other line is preserved.
_toml_repair_delay_array_tails() {
  _trd_file="$1"
  [ -f "$_trd_file" ] || { unset _trd_file; return 1; }
  _trd_tmp="${_trd_file}.repair.$$"
  awk '
    BEGIN { in_main = 0; orphan_tail = 0 }
    {
      if (orphan_tail) {
        if ($0 ~ /^[[:space:]]*-?[0-9]+,[[:space:]]*$/) next
        if ($0 ~ /^[[:space:]]*\][[:space:]]*$/) { orphan_tail = 0; next }
        orphan_tail = 0
      }
      if ($0 ~ /^[[:space:]]*\[/) in_main = ($0 ~ /^[[:space:]]*\[main\][[:space:]]*(#.*)?$/)
      if (in_main && $0 ~ /^[[:space:]]*(ta_operation_delay_ms|ta_generation_delay_ms|ta_control_delay_ms)[[:space:]]*=[[:space:]]*\[0, 0\][[:space:]]*$/) {
        orphan_tail = 1
      }
      print
    }
  ' "$_trd_file" > "$_trd_tmp"
  _ksm_inplace_from "$_trd_tmp" "$_trd_file" || {
    rm -f "$_trd_tmp"
    unset _trd_file _trd_tmp
    return 1
  }
  rm -f "$_trd_tmp"
  unset _trd_file _trd_tmp
}

_toml_remove_table_key() {
  _trk_file="$1" _trk_table="$2" _trk_key="$3"
  case "$_trk_table" in main|trust) ;; *) return 1 ;; esac
  [ -f "$_trk_file" ] || return 1
  _trk_tmp="${_trk_file}.new.$$"
  awk -v table="$_trk_table" -v key="$_trk_key" "$_TOML_AWK_DEPTH"'
    BEGIN { in_table = 0; array_tail = 0 }
    {
      # Mirror _toml_set_table_key: a multiline array value is removed through
      # its closing bracket, never left behind as bare TOML lines.
      if (array_tail > 0) {
        array_tail += toml_depth($0)
        if (array_tail <= 0) array_tail = 0
        next
      }
    }
    /^[[:space:]]*\[/ { in_table = ($0 ~ ("^[[:space:]]*\\[" table "\\][[:space:]]*(#.*)?$")); print; next }
    in_table && $0 ~ ("^[[:space:]]*" key "[[:space:]]*=") {
      rhs = $0
      sub(/^[^=]*=/, "", rhs)
      array_tail = toml_depth(rhs)
      if (array_tail < 0) array_tail = 0
      next
    }
    { print }
  ' "$_trk_file" > "$_trk_tmp"
  _ksm_inplace_from "$_trk_tmp" "$_trk_file" || {
    rm -f "$_trk_tmp"
    unset _trk_file _trk_table _trk_key _trk_tmp
    return 1
  }
  rm -f "$_trk_tmp"
  unset _trk_file _trk_table _trk_key _trk_tmp
}

_toml_set_main_key() { _toml_set_table_key "$1" main "$2" "$3"; }
_toml_get_main_key() { _toml_get_table_key "$1" main "$2"; }
_toml_set_trust_key() { _toml_set_table_key "$1" trust "$2" "$3"; }
_toml_get_trust_key() { _toml_get_table_key "$1" trust "$2"; }
