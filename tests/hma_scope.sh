#!/bin/sh
# HMA scope/preset regression: Duck must be present without hiding itself.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL hma_scope: $*" >&2; exit 1; }
HMAOSS_CMD_TIMEOUT=10
# shellcheck source=../lib/hma.sh
. "$ROOT/lib/hma.sh"

[ "$HMAOSS_KNOWN_DETECTORS" = com.eltavine.duckdetector ] || fail "Duck is not a cache-independent detector"
printf '%s\n' com.eltavine.duckdetector > "$T/detectors"
printf '%s\n' com.eltavine.duckdetector example.bank > "$T/apps"
_hma_appconfig_json > "$T/default"
_hma_appconfig_json no-detectors > "$T/default-no-detectors"
_hma_build_scope "$T/apps" "$T/scope" "$T/default" "$T/default-no-detectors" "$T/detectors"
: > "$T/base"
_hma_merge_config "$T/base" "$T/scope" "$T/default" "$T/merged" 10 "" "$T/detectors" merge || fail "merge failed"
node -e 'JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"))' "$T/merged" || fail "merged JSON is invalid"
_hma_list_scope "$T/merged" > "$T/list"
for pkg in com.eltavine.duckdetector example.bank; do
  grep -Fxq "$pkg" "$T/list" || fail "$pkg missing from scope"
done

duck=$(_hma_scope_appconfig "$T/merged" com.eltavine.duckdetector) || fail "Duck AppConfig not found"
bank=$(_hma_scope_appconfig "$T/merged" example.bank) || fail "bank AppConfig not found"
for preset in root_apps xposed sus_apps; do
  case "$duck" in *"\"$preset\""*) ;; *) fail "Duck lacks $preset" ;; esac
done
case "$duck" in *'"detector_apps"'*) fail "Duck hides detector_apps from itself" ;; esac
for preset in root_apps xposed sus_apps detector_apps; do
  case "$bank" in *"\"$preset\""*) ;; *) fail "ordinary target lacks $preset" ;; esac
done

# Pretty-printing changes whitespace and must not confuse read-back extraction.
node -e 'const fs=require("fs"); const p=process.argv[1]; fs.writeFileSync(process.argv[2], JSON.stringify(JSON.parse(fs.readFileSync(p,"utf8")), null, 2))' "$T/merged" "$T/pretty"
duck_pretty=$(_hma_scope_appconfig "$T/pretty" com.eltavine.duckdetector) || fail "formatted Duck AppConfig not found"
for preset in root_apps xposed sus_apps; do
  case "$duck_pretty" in *"\"$preset\""*) ;; *) fail "formatted read-back lost $preset" ;; esac
done

echo "PASS hma_scope: scope read-back and root/xposed/sus/detector presets are correct"
