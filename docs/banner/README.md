# Cover, link row and Social preview

## The animated cover, the link row and `/banner.png`

`docs/assets/readme-cover.svg` (1672x941, animated) is the picture on top of the README, in the look of
the AutoSystemBoost, KriZygisk and KRILIKD Kernel covers. The mark sits in
a vault lock; BASIC, DEVICE and STRONG are sealed one after another and shoot its bolts home.
`docs/assets/readme-stack-1.svg` to `readme-stack-5.svg` join it from below: the five projects in the
order of the layers, KRINTEGRITY lit, each tile a link. `/banner.png` is the card cover the root manager loads through `banner=` in `module.prop`
(raw GitHub, `main`): KernelSU Next draws it behind the whole card, so the name stands between the author
line and the switch and the emblem under the switch (`card-zones.txt` holds their boxes). On the owner's
card (405 dp wide, developer lines on) both are clear of the text; without the developer lines, or on a
narrower card with a larger font, they can touch the description or the switch. None of them is part of the module ZIP.

All of it is built by one script of the shared kit in
[AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost/tree/main/docs/assets/brand):

```sh
cd <AutoSystemBoost>/docs/assets/brand
python3 build_marks.py <KriSUSFS> <KRINTEGRITY>          # only after the mark changed: writes webroot/icon.svg of both
python3 build_module_covers.py krintegrity <KRINTEGRITY>
```

`node <KriZygisk>/docs/banner/preview.js banner.png <dir> docs/banner/card-zones.txt
docs/banner/card-text.json` (one line) draws the card in every shape it takes and lists any overlap;
`card-text.json` holds the words the manager shows on it.

The emblem is `webroot/icon.svg` without its dark tile, copied, never redrawn. The words on the pills
repeat this README: when a feature changes, change it in `COVERS` of the script and build again.
Needs Python with Pillow and fontTools, Node with Playwright (Chromium) and the fonts Inter Display,
DejaVu Sans Mono and Noto Color Emoji.

The stack diagram is shown only on the [organization page](https://github.com/krilikd-factory).

## `docs/assets/social-preview.png`

1280x640, under 1 MB. The template is shared by the KRILIKD FACTORY repositories and lives in
AutoSystemBoost; the words and the emblem of this one are in `social-preview.json`:

    cd <AutoSystemBoost>/docs/assets/brand
    python3 build_github_social.py --spec <KRINTEGRITY>/docs/banner/social-preview.json \
        <KRINTEGRITY>/docs/assets/social-preview.png

A self-contained renderer also lives next to the spec, so the card can be rebuilt without the
shared kit — it needs only Node with Playwright (Chromium) and the Inter Display font:

    node -e "const{chromium}=require('playwright');(async()=>{const b=await chromium.launch();\
    const p=await b.newPage({viewport:{width:1280,height:640},deviceScaleFactor:1});\
    await p.goto('file://'+process.cwd()+'/docs/banner/social-preview.html');\
    await p.waitForTimeout(400);\
    await p.screenshot({path:'docs/assets/social-preview.png'});await b.close()})()"

`social-preview.html` carries the V1 words inline; keep it and `social-preview.json` in step when
a pill changes. GitHub does not read the PNG from the repository. After every change upload it by
hand: **Settings → General → Social preview → Edit → Upload an image**.
