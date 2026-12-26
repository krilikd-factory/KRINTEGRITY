# Third-Party Notices — KRINTEGRITY

KRINTEGRITY is a modified and extended version of the [Specter](https://github.com/dpejoh/specter) attestation control plane (by dpejoh); the original copyright and license notices are kept in the source files and in [NOTICE](NOTICE). KRINTEGRITY's own code is free software under the GNU General Public License v3.0 — the full text is in [LICENSE](LICENSE).

> [!NOTE]
> Unlike the KRILIKD kernel (which fetches its dependencies at build time), KRINTEGRITY **bundles** its backend modules inside the release ZIP so the whole stack installs as one module. Each bundled component keeps its own original license and its own `module.prop`; the per-component notices are in [`LICENSES/`](LICENSES/). Redistribution must keep this file, `NOTICE`, and the `LICENSES/` notices together with the package.

## Bundled backend modules

| Component | Role in KRINTEGRITY | Upstream | Author | License |
|-----------|---------------------|----------|--------|---------|
| Control plane | The KRINTEGRITY plane itself (installer, selectors, WebUI, props) | [dpejoh/specter](https://github.com/dpejoh/specter) | dpejoh | GPL-3.0 |
| TEESimulator | Default software-TEE keystore engine (in-process reference KeyMint TA) | [JingMatrix/TEESimulator](https://github.com/JingMatrix/TEESimulator) | JingMatrix | GPL-3.0 |
| TrickyStoreOSS | Alternative hardware-path keystore engine | [beakthoven/TrickyStoreOSS](https://github.com/beakthoven/TrickyStoreOSS) | beakthoven | GPL-3.0 |
| PlayIntegrityFork | Play Integrity fingerprint / props spoofing | PlayIntegrityFork (`osm0sis` & `chiteroman`, XDA) | osm0sis & chiteroman | GPL-3.0 |
| Tricky Addon — Update Target List | Target-list manager + keybox storage WebUI | [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) | KOWX712 | Apache-2.0 |

## Patches

KRINTEGRITY carries a small set of source patches to its bundled backends; the corresponding source is in [`patches/`](patches/) and is itself GPL-3.0:

- `patches/teesim/` — stamps `CREATION_DATETIME` at the KEYSTORE security level (reports a KeyMint version ≥ 100 to keystore2 so the tag is added the authentic way), removing a generate-mode fingerprint.

## Keybox & catalog data

The keybox catalog and keybox payloads are fetched at runtime from the configured catalog source (see `lib/constants.sh`); they are **not** vendored in this repository and are the property of their respective sources. KRINTEGRITY only lists catalog entries and applies the one you select.

> [!IMPORTANT]
> If we have used your code and not credited you correctly, or have listed the wrong license, please tell us — open an issue or reach out and we will fix it promptly. No omission is intentional; we want to credit everyone properly. For removal or relicensing requests about a bundled component, contact the maintainer through the channels in [SUPPORT.md](.github/SUPPORT.md).
