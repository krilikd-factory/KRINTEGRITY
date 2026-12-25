<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/🇬🇧%20English-16a34a?style=flat-square" alt="English"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="https://img.shields.io/badge/🇷🇺%20Русский-1f2937?style=flat-square" alt="Русский (soon)"></a>
</p>

<p align="center">
  <img src="banner.png" alt="KRINTEGRITY — Play Integrity · TEE · root-hide" width="100%">
</p>

<p align="center"><strong>Play Integrity, hardware keystore attestation and root-hiding — one drop-in stack.</strong></p>
<p align="center">A single flashable module that sets up the Specter control plane with a bundled TrickyStoreOSS keystore backend, PlayIntegrityFork fingerprint spoof and the Tricky Addon target manager. For KernelSU and forks, APatch and Magisk.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PLAY_INTEGRITY-BASIC_·_DEVICE_·_STRONG-16a34a?style=for-the-badge" alt="Play Integrity">
  <img src="https://img.shields.io/badge/BACKEND-TrickyStoreOSS-0f766e?style=for-the-badge" alt="TrickyStoreOSS backend">
  <img src="https://img.shields.io/badge/WEBUI-MATERIAL_3_·_AMOLED_·_MONET-f59e0b?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/LICENSE-see_components-334155?style=for-the-badge" alt="License">
</p>

<p align="center">
  <a href="https://github.com/krilikd-factory/KRILIKD-KERNEL">KRILIKD Kernel</a> ·
  <a href="https://github.com/krilikd-factory/KriZygisk">KriZygisk</a> ·
  <a href="https://github.com/krilikd-factory/AutoSystemBoost">AutoSystemBoost</a>
</p>

## ⚡ What is KRINTEGRITY?

KRINTEGRITY is a **packaging** — it bundles four existing open-source modules into one flashable stack and wires them together at install time, so you flash one zip instead of chasing four. It adds no new attestation engine of its own; the engines are the work of their authors (see [Credits](#-credits)).

> 🧩 **One drop-in.** One zip installs the whole stack: keystore backend, fingerprint spoof, target manager and control WebUI.
>
> 🛡️ **Full verdict coverage.** TrickyStoreOSS patches the keystore / TEE attestation (leaf + certificate chain) for DEVICE/STRONG; PlayIntegrityFork fixes the Play Integrity fingerprint for BASIC/DEVICE and Wallet/RCS.
>
> 🎛️ **Convenient control.** Specter's Material 3 WebUI (dark / AMOLED / Monet dynamic color, multi-language) drives keybox install and refresh, target scope, security-patch spoofing and root/boot/ROM hiding.
>
> 🤝 **House style.** Sits next to [KriZygisk](https://github.com/krilikd-factory/KriZygisk) and [AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost): same packaging discipline, same honesty about upstream.

## 📦 What's inside

| Component | Role | Author(s) | Upstream |
|:---|:---|:---|:---|
| **Specter** | Control plane · WebUI · root/boot/ROM hiding · keybox & target management | **dpejoh** | [dpejoh/specter](https://github.com/dpejoh/specter) |
| **TrickyStoreOSS** | Keystore / TEE attestation daemon (leaf patch + cert chain) | **beakthoven** | [beakthoven/TrickyStoreOSS](https://github.com/beakthoven/TrickyStoreOSS) |
| **PlayIntegrityFork** | Play Integrity fingerprint spoof (BASIC/DEVICE, Wallet/RCS) | **osm0sis** & **chiteroman** | [osm0sis/PlayIntegrityFork](https://github.com/osm0sis/PlayIntegrityFork) |
| **Tricky Addon – Update Target List** | WebUI to configure `target.txt` | **KOWX712** | [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) |

Acknowledged, not bundled: **AlwaysStrong** (Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712) — [gitlab.com/Evokerr/AlwaysStrong](https://gitlab.com/Evokerr/AlwaysStrong). Its "always-strong auto-refresh" behavior is covered here by Specter's keybox-watch / auto-keybox.

## 🚀 Installation

| Step | |
|:---:|:---|
| 0️⃣ | Remove other keystore managers (Tricky Store / TEE Simulator / OhMyKeymint) and standalone PIF/PlayIntegrityFork from your root manager — the installer disables obvious conflicts, but a clean start is safer. |
| 1️⃣ | Flash `KRINTEGRITY-v*.zip` in KernelSU / APatch / Magisk. |
| 2️⃣ | Reboot. |
| 3️⃣ | Open the **KRINTEGRITY** WebUI, pick a keybox, set your target apps, run the Action. |

Requirements: Android 8+ (API 29+), arm64-v8a / armeabi-v7a / x86_64 / x86.

> [!NOTE]
> A valid **keybox** is required for STRONG/DEVICE hardware attestation. KRINTEGRITY ships the AOSP software keybox only; a hardware keybox is yours to supply.

## 🧩 How the pieces run

One zip, but each engine keeps its own module process — that is how they are meant to run (separate classpath and zygisk), and it keeps each updatable on its own:

- `krintegrity` — Specter control plane + WebUI (this module).
- `tricky_store` — TrickyStoreOSS keystore daemon.
- `playintegrityfork` — PIF zygisk.
- `TA_utl` — Tricky Addon target WebUI.

## 🙏 Credits

KRINTEGRITY is assembled and maintained by [krilikd](https://github.com/krilikd). It contains no new core attestation code — all of it is the work of the authors above, used under their own licenses. Every upstream `module.prop` is preserved under `krintegrity_backends/` and `LICENSES/`, so each author's name travels with their code. Full attribution: [CREDITS.md](CREDITS.md).

KRINTEGRITY is **not** an upstream release and is **not endorsed** by the upstream authors.

## ⚖️ License

Mixed, per component. The TrickyStore family and Tricky Addon are **GPL-3.0**; Specter and PlayIntegrityFork carry the terms stated in their repositories. See [LICENSES/](LICENSES/) and each upstream project. KRINTEGRITY's own packaging (installer, layout, branding) adds no claim over the bundled engines.
