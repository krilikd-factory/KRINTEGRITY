# Banner, Social preview and link row

## `/banner.png` and `docs/assets/readme-banner.svg`

`docs/assets/readme-banner.svg` (1024x400, animated) is the source; `/banner.png` is one still
frame of it and is what the README shows and what the root manager draws on the module card
(`banner=` in module.prop, raw GitHub, `main`). It is not part of the module ZIP.

The emblem in the ring is `webroot/icon.svg` without its dark tile. It is copied, never redrawn:

    sh docs/banner/render.sh                       # refresh the mark, render, reduce to 256 colours
    python3 docs/banner/build_banner.py --check    # fails if the banner holds an older icon

Needs Python with Pillow and Node with Playwright (Chromium). The lettering uses the fonts named
in the SVG; look at the PNG after a render on another machine.

## `docs/assets/social-preview.png`

1280x640, under 1 MB. The template is shared by the KRILIKD FACTORY repositories and lives in
AutoSystemBoost; the words and the emblem of this one are in `social-preview.json`:

    cd <AutoSystemBoost>/docs/assets/brand
    python3 build_github_social.py --spec <KRINTEGRITY>/docs/banner/social-preview.json \
        <KRINTEGRITY>/docs/assets/social-preview.png

GitHub does not read this file from the repository. After every change upload it by hand:
**Settings → General → Social preview → Edit → Upload an image**.

## `docs/assets/readme-stack-1..5.svg`

The row of linked cards under the README banner, one tile per project in the order of the layers:
KRILIKD Kernel, KriSUFS, KriZygisk, KRINTEGRITY (lit), AutoSystemBoost. Built in AutoSystemBoost:

    cd <AutoSystemBoost>/docs/assets/brand
    python3 build_covers.py --row krintegrity <KRINTEGRITY>/docs/assets

The stack diagram in the README is loaded from AutoSystemBoost `main`
(`docs/assets/brand/links/stack5_*.svg`), so it changes there for all repositories at once.
