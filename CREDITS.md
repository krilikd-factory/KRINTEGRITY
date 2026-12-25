# KRINTEGRITY — Credits & Attribution

KRINTEGRITY is a **packaging** of existing open-source modules into one
flashable stack. It is maintained/packaged by **krilikd**. It contains no
new core attestation code — the engines below are the work of their
respective authors, used under their own licenses. Keep this file intact.

| Component | Role in the stack | Author(s) | Upstream |
|-----------|-------------------|-----------|----------|
| **Specter** | Control plane, WebUI, root/boot/ROM hiding, keybox & target management | **dpejoh** | https://github.com/dpejoh/specter |
| **TrickyStoreOSS** | Keystore / TEE attestation daemon (leaf patch + cert chain) | **beakthoven** | https://github.com/beakthoven/TrickyStoreOSS |
| **TEESimulator-RS** | Software TEE attestation engine (STRONG without a working hardware TEE) — bundled as a selectable engine inside the keystore slot (`tee_engine`) | **JingMatrix** & upstream | https://github.com/JingMatrix/TEE-Simulator |
| **PlayIntegrityFork** | Play Integrity fingerprint spoof (BASIC/DEVICE verdict, Wallet/RCS) | **osm0sis** & **chiteroman** @ XDA | https://github.com/osm0sis/PlayIntegrityFork |
| **Tricky Addon – Update Target List** | WebUI to configure Tricky Store `target.txt` | **KOWX712** | https://github.com/KOWX712/Tricky-Addon-Update-Target-List |

### Also acknowledged
- **AlwaysStrong** — Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712 — https://gitlab.com/Evokerr/AlwaysStrong
  (The "always-strong" idea — a bundled software TEE plus auto-refreshed keybox/fingerprint — is matched here by the bundled TEESimulator-RS engine and Specter's keybox-watch / autopif features.)
- **OhMyKeymint** and related keystore backends — their respective authors (detected and driven when installed; not bundled).

### TEESimulator-RS — bundling note
The TEESimulator-RS native engine (`libTEESimulator.so`, `libinject.so`,
`libsupervisor.so`, `libcertgen.so`, `tee_classes.dex`) is redistributed in
unmodified binary form under the keystore backend as a **selectable engine**
(`tee_engine=teesim|trickystore|auto`). It is the work of its upstream
authors; KRINTEGRITY only wires it into the engine selector and supervisor.
No attestation logic was authored here.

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
