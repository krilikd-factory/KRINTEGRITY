# KRINTEGRITY — Credits & Attribution

KRINTEGRITY is a **packaging** of existing open-source modules into one
flashable stack. It is maintained/packaged by **krilikd**. It contains no
new core attestation code — the engines below are the work of their
respective authors, used under their own licenses. Keep this file intact.

| Component | Role in the stack | Author(s) | Upstream |
|-----------|-------------------|-----------|----------|
| **Specter** | Control plane, WebUI, root/boot/ROM hiding, keybox & target management | **dpejoh** | https://github.com/dpejoh/specter |
| **TrickyStoreOSS** | Keystore / TEE attestation daemon (leaf patch + cert chain) | **beakthoven** | https://github.com/beakthoven/TrickyStoreOSS |
| **TEESimulator** | Software TEE attestation engine (STRONG without a working hardware TEE) — bundled as a standalone, selectable keystore engine (`keystore_manager`) | **JingMatrix** & upstream | https://github.com/JingMatrix/TEESimulator |
| **PlayIntegrityFork** | Play Integrity fingerprint spoof (BASIC/DEVICE verdict, Wallet/RCS) | **osm0sis** & **chiteroman** @ XDA | https://github.com/osm0sis/PlayIntegrityFork |
| **Tricky Addon – Update Target List** | WebUI to configure Tricky Store `target.txt` | **KOWX712** | https://github.com/KOWX712/Tricky-Addon-Update-Target-List |

### Also acknowledged
- **AlwaysStrong** — Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712 — https://gitlab.com/Evokerr/AlwaysStrong
  (The "always-strong" idea — a bundled software TEE plus auto-refreshed keybox/fingerprint — is matched here by the bundled TEESimulator engine and Specter's keybox-watch / autopif features.)
- **OhMyKeymint** and related keystore backends — their respective authors (detected and driven when installed; not bundled).

### TEESimulator — bundling & patch note
The TEESimulator engine (in-process reference-KeyMint-TA architecture:
`libteesim_keymint.so`, `libteesim_keystore.so`, `libteesim_logcat.so`,
`inject`, `teesim-uds`, `classes.dex`) is **built from source** at upstream
commit `83f75fc` of https://github.com/JingMatrix/TEESimulator and bundled as a
standalone module (`id=teesim`), selectable via `keystore_manager=teesim`.

KRINTEGRITY carries **two small source patches** on top of upstream, both in
`keymint/` (see `LICENSES/` and the project changelog):
- `getHardwareInfo` reports a KeyMint version ≥ 100 to keystore2 so that
  `Tag::CREATION_DATETIME` is stamped at the KEYSTORE security level, exactly
  as on a real device (it is otherwise injected into the TA parameters, which
  some detectors flag);
- `getHardwareInfo` is added to the intercepted-operation set so the version
  override actually takes effect.

The native engine is otherwise the work of its upstream authors; KRINTEGRITY
only applies the above patches and wires it into the control plane
(`keystore_manager` selector, `/data/adb/teesim/config.json`).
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
