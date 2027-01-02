#!/bin/sh
# KRINTEGRITY — smart keybox scoring contract test. No device, no network.
# Exercises keybox_rkp_score (lib/keybox.sh) with stubbed RKP readers, so the
# +4 green / +2 brand-match / +1 distinct-chains math and its bounds are pinned.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
export ROOT
fail=0

PAYLOAD='
  eval "$(awk "/^keybox_rkp_score\(\) \{/{f=1} f{print} f&&/^\}/{exit}" "$ROOT/lib/keybox.sh")"
  keybox_rkp_provisioning() { [ -n "$MOCK_PROV" ] && printf "%s\n" "$MOCK_PROV"; }
  keybox_rkp_chains() { [ -n "$MOCK_CHAINS" ] && printf "%s\n" "$MOCK_CHAINS"; }
  f="${TMPDIR:-/tmp}/.kbs.$$"; : > "$f"
  check() {
    got=$(keybox_rkp_score "$f" "$2"); sc=${got%% *}
    if [ "$sc" = "$3" ]; then echo "  ok $1 -> [$got]"
    else echo "  FAIL $1 -> [$got] want $3"; rm -f "$f"; exit 1; fi
  }
  MOCK_PROV="oneplus|green"; MOCK_CHAINS="tee|oneplus|green|aaa
strongbox|oneplus|green|bbb"; check perfect oneplus 7
  MOCK_PROV="oneplus|green"; MOCK_CHAINS="tee|oneplus|green|aaa"; check tee_only_green oneplus 6
  MOCK_PROV="google|green"; MOCK_CHAINS="tee|google|green|xxx
strongbox|google|green|xxx"; check green_mismatch_shared oneplus 4
  MOCK_PROV="oneplus|orange"; MOCK_CHAINS="tee|oneplus|orange|aaa
strongbox|oneplus|orange|bbb"; check orange_brand_distinct oneplus 3
  MOCK_PROV="OnePlus|green"; MOCK_CHAINS=""; check case_insensitive_brand oneplus 6
  MOCK_PROV=""; MOCK_CHAINS=""; check no_metadata oneplus 0
  MOCK_PROV="oneplus|green"; MOCK_CHAINS="tee|oneplus|green|
strongbox|oneplus|green|"; check unreadable_intermediates oneplus 6
  MOCK_PROV="oneplus|green"; MOCK_CHAINS="tee|oneplus|green|
strongbox|oneplus|green|bbb"; check tee_id_missing oneplus 6
  MOCK_PROV="oneplus|green"; MOCK_CHAINS="tee|oneplus|green|aaa
strongbox|oneplus|green|"; check strongbox_id_missing oneplus 6
  MOCK_PROV="google|orange"; MOCK_CHAINS="tee|google|orange|xxx
strongbox|google|orange|xxx"; check worst oneplus 0
  rm -f "$f"
'

for b in sh dash mksh "busybox ash"; do
  command -v "${b%% *}" >/dev/null 2>&1 || { echo "SKIP keybox_smart: $b unavailable"; continue; }
  echo "== keybox_smart: $b =="
  $b -c "$PAYLOAD" || fail=1
done
[ "$fail" = 0 ] && echo "ALL KEYBOX SMART TESTS PASSED" || { echo "keybox_smart: FAILED"; exit 1; }
