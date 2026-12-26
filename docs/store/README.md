# KRINTEGRITY — store / listing icons

The KRINTEGRITY mark is a golden **Key** with an emerald, six-sided bow standing in
the gate of the Royal Arch, its keystone above, on the emerald hexagon of the
krilikd-factory family. [`icon.svg`](icon.svg) is the same 256×256 vector as
`webroot/icon.svg`, drawn by `docs/assets/brand/build_marks.py` of
[AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost); the PNGs
below are rendered from it.

| File | Size | Use |
|------|------|-----|
| `icon-48.png`   | 48×48     | mdpi launcher / list row |
| `icon-72.png`   | 72×72     | hdpi |
| `icon-96.png`   | 96×96     | xhdpi |
| `icon-144.png`  | 144×144   | xxhdpi |
| `icon-192.png`  | 192×192   | xxxhdpi / adaptive foreground base |
| `icon-512.png`  | 512×512   | store listing icon |
| `icon-1024.png` | 1024×1024 | hi-res master |

These assets ship with the repository only; they are excluded from the
flashable module zip (the module itself uses `webroot/icon.svg`).

To regenerate after editing `icon.svg`, re-render each size at 1× from the
vector (no upscaling of the raster).

The Social preview (`docs/assets/social-preview.png`) and the module banner are described in
[`docs/banner/README.md`](../banner/README.md).
