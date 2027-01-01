# Third-Party Notices — KRINTEGRITY

KRINTEGRITY is a modified and extended version of the [Specter](https://github.com/dpejoh/specter) attestation control plane (by dpejoh); the original copyright and license notices are kept in the source files and in [NOTICE](NOTICE). KRINTEGRITY's own code is free software under the GNU General Public License v3.0 — the full text is in [LICENSE](LICENSE).

> [!NOTE]
> KRINTEGRITY **vendors** its engines inside the release ZIP and runs them from inside the single module, so the whole stack installs as one module (no separate engine modules appear in the manager). In the UI these engines carry KRILIKD-family names (KriKey, KriPIF); the table below maps those names to their upstream origin. Each vendored component keeps its own original license and its own `module.prop`; the per-component notices are in [`LICENSES/`](LICENSES/). Redistribution must keep this file, `NOTICE`, and the `LICENSES/` notices together with the package.

## Vendored components

| UI name | Upstream | Role in KRINTEGRITY | Author | License |
|---------|----------|---------------------|--------|---------|
| — (base) | [dpejoh/specter](https://github.com/dpejoh/specter) | The KRINTEGRITY plane itself (installer, selectors, WebUI, props) | dpejoh | GPL-3.0 |
| KriKey/CMK | [ITxiao6666/CustomMyKeymint](https://github.com/ITxiao6666/CustomMyKeymint) | Default vendored KeyMint engine (keystore2 daemons: attestation chain + injector → DEVICE/STRONG) | James Clef, ITxiao6666 | General License Agreement v4 |
| TEESimulator-RS | [Enginex0/TEESimulator-RS](https://github.com/Enginex0/TEESimulator-RS), based on [JingMatrix/TEESimulator](https://github.com/JingMatrix/TEESimulator) | Alternative vendored KeyMint engine, v6.1.0-321 | Enginex0, JingMatrix | GPL-3.0 |
| KriPIF | [osm0sis/PlayIntegrityFork](https://github.com/osm0sis/PlayIntegrityFork) | Play Integrity fingerprint / props spoofing | osm0sis & chiteroman | GPL-3.0 |

The full General License Agreement v4 for CustomMyKeymint (© James Clef) ships at [`krintegrity_backends/omk/LICENSE.md`](krintegrity_backends/omk/LICENSE.md).

TEESimulator-RS v6.1.0-321 is redistributed from AlwaysStrong v1.0.7 with its GPL-3.0 license, upstream NOTICE and corresponding-source patch under [`krintegrity_backends/tee/`](krintegrity_backends/tee/). `SOURCE.md` names the exact upstream base commit and binary source. The upstream demonstration keybox and default target list are not bundled.

## Brand marks

Phone brand outlines in `webroot/brands.js` come from [Simple Icons](https://github.com/simple-icons/simple-icons) 16.42.0 (CC0-1.0). The marks are trademarks of their owners and are used only to name the maker recorded inside a keybox.

## Keybox & catalog data

The keybox catalog and keybox payloads are fetched at runtime from an external source (`keybox.kowx712.cc`, by KOWX712); they are **not** vendored in this repository and are the property of their respective sources. KRINTEGRITY only lists catalog entries and applies the one you select.

> [!IMPORTANT]
> If we have used your code and not credited you correctly, or have listed the wrong license, please tell us — open an issue or reach out and we will fix it promptly. No omission is intentional; we want to credit everyone properly. For removal or relicensing requests about a vendored component, contact the maintainer through the channels in [SUPPORT.md](.github/SUPPORT.md).
