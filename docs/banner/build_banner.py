#!/usr/bin/env python3
"""Puts the module mark into the ring of the README banner.

usage: python3 docs/banner/build_banner.py [--check]

The mark of KRINTEGRITY is webroot/icon.svg (the same file as docs/store/icon.svg): an emerald
hexagon with a gold rim and a gold key with a hexagonal bow and a keyhole, on a dark square
tile. docs/assets/readme-banner.svg shows that mark in the middle of its HUD ring. This script
copies the drawing from webroot/icon.svg into the banner between the two "module mark"
comments, so the banner never carries a redrawn key: after the icon changes, run this script
and then render.sh.

What is taken: everything inside the icon's <svg>, as drawn. What is left out: the dark
square (the tile) and the two faint lines on it, because the banner has its own background.
The ids get the prefix "mk-", so they do not meet the banner's own ids (both files have
"gold" and "soft"). The mark is scaled around the centre of the ring so that the outer edge
of its gold rim stands where the edge of the first, flat emblem of the banner stood (a hexagon
136 px tall), which leaves the same thin gap to the ring around it.

--check writes nothing and fails if the banner does not hold the current icon.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
ICON = ROOT / "webroot" / "icon.svg"
BANNER = ROOT / "docs" / "assets" / "readme-banner.svg"

BEGIN = "<!-- module mark: webroot/icon.svg without its tile, placed by docs/banner/build_banner.py -->"
END = "<!-- /module mark -->"
TILE = '<rect width="256" height="256" fill="url(#bg)"/>'
LINES = re.compile(r'\s*<g stroke="#1fe6ab" stroke-opacity=".14" stroke-width="2" fill="none">.*?</g>', re.S)
TILE_FILL = re.compile(r'\s*<radialGradient id="bg".*?</radialGradient>', re.S)
COMMENT = re.compile(r"\s*<!--.*?-->", re.S)

CX, CY = 205, 200            # the centre of the ring in the banner
SCALE = 68 / 86.5            # the outer edge of the gold rim (84 + half of its 5 unit stroke) on the 68 px
                             # half-height of the first, flat emblem, so the mark fills the ring as that did


def mark():
    src = ICON.read_text(encoding="utf-8")
    body = src[src.index("<defs>"):src.rindex("</svg>")]
    if TILE not in body:
        raise SystemExit(f"{ICON}: the tile rectangle was not found; the icon changed its structure")
    body, n = LINES.subn("", body.replace(TILE, ""))
    if n != 1:
        raise SystemExit(f"{ICON}: the two lines of the tile were not found; the icon changed its structure")
    body = COMMENT.sub("", TILE_FILL.sub("", body))
    body = re.sub(r'id="([^"]+)"', r'id="mk-\1"', body)
    body = re.sub(r"url\(#([^)]+)\)", r"url(#mk-\1)", body)
    lines = [ln.strip() for ln in body.splitlines() if ln.strip()]
    return (f'{BEGIN}\n    <g transform="translate({CX} {CY}) scale({SCALE:.4f}) translate(-128 -128)">\n'
            + "\n".join("      " + ln for ln in lines) + f"\n    </g>\n    {END}")


def main():
    check = sys.argv[1:] == ["--check"]
    if sys.argv[1:] and not check:
        raise SystemExit(__doc__)
    svg = BANNER.read_text(encoding="utf-8")
    if svg.count(BEGIN) != 1 or svg.count(END) != 1:
        raise SystemExit(f"{BANNER}: the two module mark comments were not found")
    a, b = svg.index(BEGIN), svg.index(END) + len(END)
    new = svg[:a] + mark() + svg[b:]
    if check:
        if new != svg:
            raise SystemExit(f"{BANNER} does not hold the current {ICON.name}: run docs/banner/build_banner.py")
        print("readme-banner.svg holds the current webroot/icon.svg")
        return
    BANNER.write_text(new, encoding="utf-8")
    print(f"{BANNER}: {len(new.encode())} bytes")


if __name__ == "__main__":
    main()
