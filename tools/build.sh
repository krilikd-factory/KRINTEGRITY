#!/usr/bin/env bash
# Packages module/ into a flashable KRINTEGRITY.zip. Run from the repo root.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -f KRINTEGRITY.zip
(cd module && zip -r -X ../KRINTEGRITY.zip . -x '.*')
echo "Built KRINTEGRITY.zip ($(du -h KRINTEGRITY.zip | cut -f1))"
