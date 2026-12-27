#!/usr/bin/env bash
# Build a flashable KRINTEGRITY zip from the repository root.
# Usage: scripts/build-zip.sh [output.zip]
# The repo root IS the module (module.prop + META-INF at the top), so the
# zip is just the tree minus VCS/CI/dev files.
set -eu

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VER="$(sed -n 's/^version=//p' module.prop | head -1)"
OUT="${1:-KRINTEGRITY-${VER}.zip}"
OUT="$(cd "$(dirname "$OUT")" 2>/dev/null && pwd)/$(basename "$OUT")" || OUT="$ROOT/$OUT"

[ -f META-INF/com/google/android/update-binary ] || { echo "! missing update-binary" >&2; exit 1; }
[ -f module.prop ] || { echo "! missing module.prop" >&2; exit 1; }

rm -f "$OUT"
zip -r9 -X "$OUT" . \
  -x '.git/*' '.github/*' 'scripts/*' 'docs/*' 'tests/*' '*.zip' 'update.json' \
     'README.md' 'README.ru.md' 'CHANGELOG.md' 'AGENTS.md' '.gitignore' '.gitattributes' \
     'banner.png' >/dev/null

echo "Built: $OUT"
echo "Size:  $(du -h "$OUT" | cut -f1)"
echo "--- contents (top) ---"
unzip -l "$OUT" | awk 'NR<=4 || /module.prop|update-binary|customize.sh|action.sh|webroot\/index.html/'
# banner.png is intentionally NOT bundled: module.prop pulls it from raw.githubusercontent.
if unzip -l "$OUT" | grep -q 'banner.png'; then echo "! banner.png leaked into zip" >&2; exit 1; fi
