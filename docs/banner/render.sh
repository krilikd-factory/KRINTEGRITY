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
from PIL import Image, ImageDraw
im = Image.open(sys.argv[1]).convert("RGB")
assert im.size == (1024, 400), im.size
CX, CY, R = 205, 200, 70                      # the ring around the module mark
# The mark is a small part of the picture, and a palette taken from the picture alone has too
# few emeralds and golds for it: the key comes out pale and banded. So the palette is taken
# from the picture with two rows of copies of the mark under it.
mark = im.crop((CX - 72, CY - 72, CX + 72, CY + 72))
src = Image.new("RGB", (1008, 400 + 2 * 144))
src.paste(im.crop((16, 0, 1024, 400)), (0, 0))
for i in range(14):
    src.paste(mark, (i % 7 * 144, 400 + i // 7 * 144))
pal = src.quantize(colors=256, method=Image.Quantize.MEDIANCUT, kmeans=2)
# Flat colours everywhere (they pack well); Floyd-Steinberg dithering only inside the ring,
# where the mark's soft shading would band. The seam lies under the ring's bright line.
out = im.quantize(palette=pal, dither=Image.Dither.NONE)
ring = Image.new("L", im.size, 0)
ImageDraw.Draw(ring).ellipse((CX - R, CY - R, CX + R, CY + R), fill=255)
out.paste(im.quantize(palette=pal, dither=Image.Dither.FLOYDSTEINBERG), (0, 0), ring)
out.save(sys.argv[2], optimize=True)
PY
ls -l "$OUT"
