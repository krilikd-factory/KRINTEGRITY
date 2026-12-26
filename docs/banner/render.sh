#!/bin/sh
# Rebuilds /banner.png (the module card cover, 1024x400) from docs/assets/readme-banner.svg:
# the module mark is refreshed from webroot/icon.svg, Chromium renders one still frame, then
# the frame is reduced to a 256-colour palette with no metadata (PIL). See README.md here.
# usage: sh docs/banner/render.sh
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd); OUT="$HERE/../../banner.png"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
python3 "$HERE/build_banner.py"
node "$HERE/render.js" "$HERE/../assets/readme-banner.svg" "$T/rgb.png"
python3 -I - "$T/rgb.png" "$OUT" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
assert im.size == (1024, 400), im.size
CX, CY, R = 205, 200, 70                      # the ring around the module mark
# One palette taken from the whole picture goes mostly to the dark background: the key comes out
# pale and the lettering turns grey in wide steps. So each part gets its own share of the 256.
parts = (((CX - R, CY - R, CX + R, CY + R), 76),    # the mark
         ((395, 130, 870, 195), 48),                # the name
         ((385, 205, 895, 305), 16),                # the two lines under it
         ((0, 0, 1024, 3), 12),                     # the gold hairline
         ((0, 0, 1024, 400), 104))                  # everything
colours = []
for box, n in parts:
    q = im.crop(box).quantize(colors=n, method=Image.Quantize.MEDIANCUT, kmeans=2)
    colours += q.getpalette()[:3 * n]
pal = Image.new("P", (1, 1)); pal.putpalette(colours)
out = im.quantize(palette=pal, dither=Image.Dither.FLOYDSTEINBERG)   # soft glows without bands
out.save(sys.argv[2], optimize=True)
PY
ls -l "$OUT"
