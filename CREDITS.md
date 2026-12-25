# KRINTEGRITY — Credits & Attribution

KRINTEGRITY is a **packaging** of existing open-source modules into one
flashable stack. It is maintained/packaged by **krilikd**. It contains no
new core attestation code — the engines below are the work of their
respective authors, used under their own licenses. Keep this file intact.

| Component | Role in the stack | Author(s) | Upstream |
|-----------|-------------------|-----------|----------|
| **Specter** | Control plane, WebUI, root/boot/ROM hiding, keybox & target management | **dpejoh** | https://github.com/dpejoh/specter |
| **TrickyStoreOSS** | Keystore / TEE attestation daemon (leaf patch + cert chain) | **beakthoven** | https://github.com/beakthoven/TrickyStoreOSS |
| **PlayIntegrityFork** | Play Integrity fingerprint spoof (BASIC/DEVICE verdict, Wallet/RCS) | **osm0sis** & **chiteroman** @ XDA | https://github.com/osm0sis/PlayIntegrityFork |
| **Tricky Addon – Update Target List** | WebUI to configure Tricky Store `target.txt` | **KOWX712** | https://github.com/KOWX712/Tricky-Addon-Update-Target-List |

### Also acknowledged (not bundled, but part of this ecosystem)
- **AlwaysStrong** — Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712 — https://gitlab.com/Evokerr/AlwaysStrong
  (The "always-strong auto-refresh" behavior is covered here by Specter's keybox-watch / auto-keybox features.)
- **TEE-Simulator / OhMyKeymint** and related keystore backends — their respective authors.

### Licenses
Each bundled component is distributed under the license of its upstream
project. The TrickyStore family and Tricky Addon are **GPL-3.0**; Specter
and PlayIntegrityFork carry the terms stated in their repositories. The
unmodified upstream `module.prop` of each backend is preserved inside
`krintegrity_backends/<component>/` and in `/data/adb/modules/<id>/` after
install, so each author's name travels with their code. See `LICENSES/`.

### What krilikd contributed
Packaging only: the unified installer (`customize.sh`), the single-zip
layout, this attribution, and the KRINTEGRITY branding. Nothing here
claims authorship over the engines above.
