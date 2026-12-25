<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/🇬🇧%20English-16a34a?style=flat-square" alt="English"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="https://img.shields.io/badge/🇷🇺%20Русский-1f2937?style=flat-square" alt="Русский (soon)"></a>
</p>

<p align="center">
  <img src="docs/assets/readme-banner.svg" alt="KRINTEGRITY — Play Integrity · TEE · root-hide" width="100%">
</p>

<p align="center"><strong>Play Integrity, hardware keystore attestation and root-hiding — one drop-in stack.</strong></p>
<p align="center">A single flashable module: a unified control plane with a bundled software TEE (TEESimulator) plus the TrickyStoreOSS keystore backend, PlayIntegrityFork fingerprint spoof and the Tricky Addon target manager — driven by a masonic WebUI. For KernelSU and forks, APatch and Magisk.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PLAY_INTEGRITY-BASIC_·_DEVICE_·_STRONG-16a34a?style=for-the-badge" alt="Play Integrity">
  <img src="https://img.shields.io/badge/ENGINE-TEESimulator--RS_·_TrickyStoreOSS-0f766e?style=for-the-badge" alt="Attestation engines">
  <img src="https://img.shields.io/badge/WEBUI-MASONIC_·_AMOLED_·_GLASS-f59e0b?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/LICENSE-see_components-334155?style=for-the-badge" alt="License">
</p>

<p align="center">
  <a href="https://github.com/krilikd-factory/KRILIKD-KERNEL">KRILIKD Kernel</a> ·
  <a href="https://github.com/krilikd-factory/KriZygisk">KriZygisk</a> ·
  <a href="https://github.com/krilikd-factory/AutoSystemBoost">AutoSystemBoost</a>
</p>

## ⚡ What is KRINTEGRITY?

KRINTEGRITY is a **packaging** — it bundles existing open-source modules into one flashable stack and wires them together at install time, so you flash one zip instead of chasing several. It adds no attestation engine of its own; every engine — including the bundled **TEESimulator** software TEE — is the work of its authors (see [Credits](#-credits)). KRINTEGRITY only wires them into a selector and a WebUI, and carries two small source patches to TEESimulator (see `patches/teesim/`).

> 🧩 **One drop-in.** One zip installs the whole stack: software TEE + keystore backend, fingerprint spoof, target manager and the masonic control WebUI.
>
> 🛡️ **Full verdict coverage.** TrickyStoreOSS patches the keystore / TEE attestation (leaf + certificate chain) for DEVICE/STRONG; PlayIntegrityFork fixes the Play Integrity fingerprint for BASIC/DEVICE and Wallet/RCS.
>
> 🜂 **STRONG even on a broken TEE.** The bundled TEESimulator engine is selectable (`Auto / TEE-Sim / TrickyStore`); on devices whose hardware TEE is broken (`teeBroken=true`) it supplies attestation in software so STRONG stays reachable. Auto prefers the software TEE; switch engines any time in the WebUI.
>
> 🎛️ **Convenient control.** A bespoke WebUI in the AutoSystemBoost / KriZygisk visual language (emerald + AMOLED, three themes: dark / light / Liquid Glass, RU + EN) with a masonic layer — the Key seal, gold hairlines and compass wards — drives the integrity rite, keybox install/refresh, engine choice, fingerprint, Widevine L1, target scope and automation.
>
> 🤝 **House style.** Sits next to [KriZygisk](https://github.com/krilikd-factory/KriZygisk) and [AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost): same packaging discipline, same honesty about upstream.

## 📦 What's inside

| Component | Role | Author(s) | Upstream |
|:---|:---|:---|:---|
| **Specter** | Control plane base · root/boot/ROM hiding · keybox & target management | **dpejoh** | [dpejoh/specter](https://github.com/dpejoh/specter) |
| **TrickyStoreOSS** | Keystore / TEE attestation daemon (leaf patch + cert chain) | **beakthoven** | [beakthoven/TrickyStoreOSS](https://github.com/beakthoven/TrickyStoreOSS) |
| **TEESimulator** | Bundled software TEE engine (STRONG without a working hardware TEE), built from source + patched | **JingMatrix** & upstream | [JingMatrix/TEESimulator](https://github.com/JingMatrix/TEESimulator) |
| **PlayIntegrityFork** | Play Integrity fingerprint spoof (BASIC/DEVICE, Wallet/RCS) | **osm0sis** & **chiteroman** | [osm0sis/PlayIntegrityFork](https://github.com/osm0sis/PlayIntegrityFork) |
| **Tricky Addon – Update Target List** | Configure `target.txt` (target manager) | **KOWX712** | [KOWX712/Tricky-Addon-Update-Target-List](https://github.com/KOWX712/Tricky-Addon-Update-Target-List) |

The **masonic WebUI** (control plane, this module) is KRINTEGRITY's own, in the house visual language.

Acknowledged: **AlwaysStrong** (Evokerr, JingMatrix, Enginex0, osm0sis, KOWX712) — [gitlab.com/Evokerr/AlwaysStrong](https://gitlab.com/Evokerr/AlwaysStrong). Its "always-strong" idea — a bundled software TEE plus auto-refreshed keybox/fingerprint — is matched here by the bundled TEESimulator engine and the keybox-watch / autopif automation.

## 🚀 Installation

| Step | |
|:---:|:---|
| 0️⃣ | Remove the standalone modules this one replaces — **Specter, Tricky Store OSS, Tricky Addon, Play Integrity Fork** (and any other keystore manager: TEE Simulator / OhMyKeymint). All four are bundled here; your data is carried over (see below). |
| 1️⃣ | Flash `KRINTEGRITY-v*.zip` in KernelSU / APatch / Magisk. |
| 2️⃣ | Reboot. |
| 3️⃣ | Open the **KRINTEGRITY** WebUI, pick a keybox, set your target apps, run the Action. |

Requirements: Android 8+ (API 29+), arm64-v8a / armeabi-v7a / x86_64 / x86.

> [!TIP]
> **Migrating from the separate modules?** You can delete all four safely:
> - `keybox.xml`, `target.txt`, `security_patch.txt` live in `/data/adb/tricky_store` — outside the modules, so they survive on their own.
> - The control config lives in `/data/adb/specter` and is never wiped.
> - Your **PIF fingerprint** is carried across automatically: the installer preserves `custom.pif.*` and keeps a copy in `/data/adb/specter/pif`. If you prefer to delete everything *first*, run the backup helper ([`docs/krintegrity-backup.sh`](docs/krintegrity-backup.sh), Termux + root) once beforehand — it also drops a restore anchor in `/data/adb/.krintegrity_migrate` that the installer picks up.
>
> If no custom fingerprint is found, PIF simply auto-generates a fresh valid one on first boot.

> [!NOTE]
> A valid **keybox** is required for STRONG/DEVICE hardware attestation. KRINTEGRITY ships the AOSP software keybox only; a hardware keybox is yours to supply.

## 🧩 How the pieces run

One zip, but each engine keeps its own module process — that is how they are meant to run (separate classpath and zygisk), and it keeps each updatable on its own:

- `krintegrity` — control plane + masonic WebUI (this module).
- `tricky_store` — TrickyStoreOSS keystore daemon (hardware-TEE engine: leaf patch + certificate chain).
- `teesim` — **TEESimulator** software-TEE engine (in-process reference KeyMint TA). Mutually exclusive with `tricky_store`; the active keystore engine is chosen by `keystore_manager` (`auto` prefers the software TEE), and only one of the two is enabled at a time.
- `playintegrityfork` — PIF zygisk.
- `TA_utl` — Tricky Addon target manager.

## 🙏 Credits

KRINTEGRITY is assembled and maintained by [krilikd](https://github.com/krilikd). It contains no new core attestation code — all of it is the work of the authors above, used under their own licenses. Every upstream `module.prop` is preserved under `krintegrity_backends/` and `LICENSES/`, so each author's name travels with their code. Full attribution: [CREDITS.md](CREDITS.md).

KRINTEGRITY is **not** an upstream release and is **not endorsed** by the upstream authors.

## ⚖️ License

Mixed, per component. The TrickyStore family and Tricky Addon are **GPL-3.0**; Specter and PlayIntegrityFork carry the terms stated in their repositories. See [LICENSES/](LICENSES/) and each upstream project. KRINTEGRITY's own packaging (installer, layout, branding) adds no claim over the bundled engines.
