# KRINTEGRITY — Credits & Attribution

KRINTEGRITY is a **packaging** of existing open-source work into one flashable
attestation module. It is maintained/packaged by **krilikd**. It contains no new
core attestation code — the components below are the work of their respective
authors, used under their own licenses. Keep this file intact.

In the module UI the components carry KRILIKD-family names (KriKey, KriPIF). This
file is the single place where those names are mapped to their upstream origin and
authors, as the attribution requirement for the project.

| UI name | Upstream component | Role in the stack | Author(s) | License | Upstream |
|---------|--------------------|-------------------|-----------|---------|----------|
| — (base) | **Specter** | Control plane, WebUI, root/boot/ROM hiding, keybox & target management | **dpejoh** | GPL-3.0 | https://github.com/dpejoh/specter |
| **KriKey/CMK** | **CustomMyKeymint** | Default vendored KeyMint engine — generates the attestation chain and injects it into keystore2 (DEVICE/STRONG) | **James Clef**, **ITxiao6666** | General License Agreement v4 (see `krintegrity_backends/omk/LICENSE.md`) | https://github.com/ITxiao6666/CustomMyKeymint |
| **TEESimulator-RS** | **TEESimulator-RS v6.1.0-321**, based on JingMatrix TEESimulator | Alternative vendored KeyMint engine; native certgen and keystore2 interception | **Enginex0**, **JingMatrix** | GPL-3.0 (see `krintegrity_backends/tee/LICENSE`, `NOTICE`, `SOURCE.md`) | https://github.com/Enginex0/TEESimulator-RS |
| **KriPIF** | **PlayIntegrityFork** | Vendored Play Integrity fingerprint / props component (BASIC/DEVICE verdict, Wallet/RCS) | **osm0sis** & **chiteroman** @ XDA | GPL-3.0 | https://github.com/osm0sis/PlayIntegrityFork |

### Acknowledged (not bundled)
- **Keybox catalog** — the "Fresh keybox" browser opens an external catalog at
  runtime (`keybox.kowx712.cc`, by **KOWX712**). Keybox payloads belong to their
  sources and are **not** vendored in this repository; KRINTEGRITY only lists
  catalog entries and applies the one you select.
- **AlwaysStrong** — Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712 —
  https://gitlab.com/Evokerr/AlwaysStrong (the "always-strong" idea: a bundled
  keystore engine plus auto-refreshed keybox/fingerprint).

### Licenses
Each vendored component is distributed under the license of its upstream project.
PlayIntegrityFork and TEESimulator-RS are **GPL-3.0**; Specter carries the terms stated in its
repository; CustomMyKeymint is distributed under the **General License Agreement
v4** (© James Clef), whose full text ships at
`krintegrity_backends/omk/LICENSE.md`. TEESimulator-RS's license, NOTICE and
corresponding-source patch ship under `krintegrity_backends/tee/`. The unmodified upstream `module.prop` of
each vendored component is preserved in `LICENSES/` and inside
`krintegrity_backends/<component>/`, so each author's name travels with their
code.

### What krilikd contributed
Packaging and integration only: the unified installer (`customize.sh`), the
single-module layout, the synchronized security-patch pipeline, the first-boot
automation, this attribution and the KRINTEGRITY branding. Nothing here claims
authorship over the components above.
