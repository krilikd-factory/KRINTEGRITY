<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/🇬🇧%20English-16a34a?style=flat-square" alt="English"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="https://img.shields.io/badge/🇷🇺%20Русский-1f2937?style=flat-square" alt="Русский (soon)"></a>
</p>

<p align="center">
  <img src="docs/assets/readme-cover.svg" alt="KRINTEGRITY — Play Integrity, TEE and keystore attestation, root hiding: one drop-in module. One system with KRILIKD Kernel, KriSUSFS, KriZygisk and AutoSystemBoost" width="100%" align="top"><br><a href="https://github.com/krilikd-factory/KRILIKD-KERNEL"><img src="docs/assets/readme-stack-1.svg" alt="KRILIKD Kernel" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriSUSFS"><img src="docs/assets/readme-stack-2.svg" alt="KriSUSFS" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriZygisk"><img src="docs/assets/readme-stack-3.svg" alt="KriZygisk" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="docs/assets/readme-stack-4.svg" alt="KRINTEGRITY" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/AutoSystemBoost"><img src="docs/assets/readme-stack-5.svg" alt="AutoSystemBoost" width="20%" align="top"></a>
</p>

<p align="center"><strong>Play Integrity, hardware-keystore attestation and root-hiding — one drop-in module.</strong></p>
<p align="center">🔑 One flashable module: an attestation <b>control plane</b> that bundles and drives a software TEE (TEESimulator), the TrickyStoreOSS keystore, PlayIntegrityFork and a Tricky Addon target manager — all from one masonic WebUI. For KernelSU and forks, APatch and Magisk.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PLAY_INTEGRITY-BASIC_·_DEVICE_·_STRONG-16a34a?style=for-the-badge" alt="Play Integrity levels">
  <img src="https://img.shields.io/badge/ENGINE-TEESimulator_·_TrickyStoreOSS-0f766e?style=for-the-badge" alt="Attestation engines">
  <img src="https://img.shields.io/badge/WEBUI-RU_%2F_EN_·_AMOLED_%2F_GLASS-f59e0b?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/LICENSE-GPL--3.0-334155?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/releases/latest"><img src="https://img.shields.io/github/v/release/krilikd-factory/KRINTEGRITY?style=for-the-badge&logo=github&label=Release&color=16a34a" alt="Latest release"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/krilikd-factory/KRINTEGRITY/ci.yml?branch=main&style=for-the-badge&logo=github&label=CI" alt="CI"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/📝_Changelog-334155?style=for-the-badge" alt="Changelog"></a>
  <a href="https://t.me/KRILIKD"><img src="https://img.shields.io/badge/Telegram-229ED9?style=for-the-badge&logo=telegram&logoColor=white" alt="Telegram"></a>
</p>

---

## 🧩 One stack, one ecosystem

KRINTEGRITY is the **attestation** layer of the KRILIKD stack. The five projects are built to work as one system — one owner per surface, no two modules fighting over the same property, mount or node:

| Project | Role in the stack |
|:---|:---|
| [⚛️ KRILIKD‑KERNEL](https://github.com/krilikd-factory/KRILIKD-KERNEL) | GKI kernel: KernelSU‑Next + SUSFS + NoMount, BORE/ADIOS, exec gate, caps telemetry. |
| [👁 KriSUSFS](https://github.com/krilikd-factory/KriSUSFS) | Surgical SUSFS mount/trace hiding companion. |
| [🧬 KriZygisk](https://github.com/krilikd-factory/KriZygisk) | The single Zygisk engine; per‑app scoping and exec‑gate owner. |
| **🔑 KRINTEGRITY** *(this repo)* | **Owns OS properties, fingerprint, security patch, keystore/TEE attestation and the Play Integrity verdict.** |
| [🛸 AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost) | Performance / power / thermal / network policy layer. |

> **One owner per surface.** When KRINTEGRITY is installed it is the single writer of attestation properties; KriSUSFS yields them to it automatically. See the [organization page](https://github.com/krilikd-factory) for how the five fit together.

## ⚡ What is KRINTEGRITY?

KRINTEGRITY is a rebranded, extended **Specter** control plane. Instead of making you install and wire four separate modules, it bundles them as **managed backends** and drives them from one place:

- **TrickyStoreOSS** (beakthoven) — the **default keystore engine**. In generate mode (`tee_status=teeBroken=true`, on by default) it builds the whole attestation chain from the keybox, so it returns **DEVICE/STRONG** on an unlocked bootloader and on Android 13+ RKP devices, where the real attestation path reports the true (unlocked) boot state and cannot be leaf‑patched.
- **TEESimulator** (JingMatrix) — an in‑process reference KeyMint TA, selectable as the alternative. Exactly **one** keystore engine is active at a time.
- **PlayIntegrityFork** (osm0sis & chiteroman) — in‑process fingerprint / props spoofing for the BASIC + DEVICE verdict.
- **Tricky Addon** (KOWX712) — the target‑list manager and keybox storage.

Everything is controlled from the **masonic WebUI**: the attestation verdict, keystore engine choice, keybox management, the PIF device profile, the security patch and Widevine L1.

## ✨ Highlights

| Area | What you get |
|:---|:---|
| 🏅 **Play Integrity** | BASIC · DEVICE · STRONG from one module; the WebUI estimates from the keybox, the engine and the profile which level is within reach. |
| 🔐 **Two keystore engines** | Hardware‑path TrickyStoreOSS (default — generate mode `teeBroken` builds the chain from the keybox → DEVICE/STRONG on unlocked / RKP devices) or software‑TEE TEESimulator; switch and reboot, exactly one active. PlayIntegrityFork's `spoofProvider` is kept **off** so the engine owns the keystore. |
| 🗝️ **Keybox management** | Status, validity, Google‑revocation and RKP‑expiry checks, auto‑replace of an unhealthy keybox, the live **TAKR** repository, and a **fresh‑keybox list** drawn from the live TAKR index (the five freshest *valid* keyboxes, newest first; tap one to open the repository and install). |
| 📱 **PIF device profile** | Pick a Pixel device profile, or switch on the daily refresh of a valid Pixel fingerprint (off by default). |
| 🩹 **Security patch** | Spoof the Android security‑patch level from the device (`build.prop`), the latest Pixel bulletin or a synthetic current‑month value — or pin a custom date — straight from the WebUI (off by default: the device's real patch is used). |
| 🎯 **Protected‑apps editor** | A TrickyStore‑style editor on the Engine tab: search, select‑all / clear‑all and a per‑app toggle over every installed app (with labels), applied in one write. The Google/GMS core apps stay protected and are shown locked. |
| 🎚️ **PIF flags editor** | Toggle the seven PlayIntegrityFork flags live (`spoofBuild`, `spoofProps`, `spoofProvider`, `spoofSignature`, `spoofVendingFinger`, `spoofVendingSdk`, `verboseLogs`); `spoofProvider` is guarded to stay **off** so the engine keeps the hardware chain. |
| ♻️ **Safe Play/GMS refresh** | One tap force‑stops GMS/Play and clears **only** their cache so Play Integrity re‑attests — never `pm clear`, so Google accounts and a paired Wear OS watch survive. |
| 🎬 **Widevine L1** | Optional DRM L1 restore for HD streaming (Qualcomm devices with the vendor `KmInstallKeybox` tool). |
| 🧩 **One module, four backends** | PIF, TEESimulator, TrickyStore and Tricky Addon are bundled and driven centrally — no four‑module wiring, no conflicting writers. |
| 🧷 **Conflict resolution** | Detects and neutralises competing attestation/keystore modules on install (see `config/conflicts.txt`); migrates an existing Specter without wiping your settings. |
| 🩺 **Diagnostics self‑test** | One tap (“Проверить всё” on the Device tab) runs a read‑only stack self‑test — module, data, keystore engine, keybox health, security patch, PIF, TAKR & rawbin reachability, last integrity rite — as pass / warn / fail rows with a copyable, serial‑masked report. |
| 🪪 **Live status card** | The root‑manager module card reflects the real integrity state on its own — at boot and after any change, not only after the Action button — and shows `🏅 STRONG-ready` when the keybox is strong‑capable (readiness, not a claim the device already passes STRONG — the ground truth is the PI checker / `diagnostics/integrity_tuner.sh`). |
| 🎨 **Masonic WebUI** | Overview · Keybox · Engine · Device tabs; dark AMOLED, light and Liquid Glass; RU / EN. The "Освятить устройство" rite plays a masonic consecration animation (igniting wards, a turning compass, a pulsing keystone) with a five‑degree progress track. |
| 📱 **Root managers** | KernelSU and forks, APatch/FolkPatch, Magisk. 64‑bit (`arm64‑v8a` / `x86_64`); on 32‑bit the software‑TEE engine is skipped and the stack falls back to TrickyStoreOSS. |

## 📋 Checked on

Only runs that were recorded; nothing is claimed that was not observed on a device.

| Device | Firmware | Root | Hiding | Date | Result |
| :--- | :--- | :--- | :--- | :---: | :--- |
| OnePlus (ColorOS) | Android 17, GKI android16‑6.12 | KernelSU‑Next 3.4.2 | SUSFS v2.4.0 (GKI) + KriSUSFS | 2026‑12‑26 | Play Integrity **MEETS_STRONG_INTEGRITY**; the hardest native detector (`com.scdetector.app`) reports **PASS** with the software‑TEE engine active. Removing KRINTEGRITY flips that detector to Risk 100/100 — attestation is doing the work. |

A report from another phone is welcome in [Issues](https://github.com/krilikd-factory/KRINTEGRITY/issues/new/choose).

## 🚀 Installation

Install the whole stack from the bottom layer up:

1. **KRILIKD‑KERNEL** → boot once.
2. **KriSUSFS** — SUSFS mount/trace hiding.
3. **KriZygisk** — the single Zygisk engine.
4. **KRINTEGRITY** — owns the attestation properties.
5. **AutoSystemBoost** — perf/power/net policy.
6. Reboot.

Only the kernel has to come first. The modules find each other at boot, not at install, so their order is not critical.

Before installing KRINTEGRITY, **remove** any standalone Play Integrity Fork / Fix, Tricky Store (OSS) + addon, TEESimulator, or other attestation modules — KRINTEGRITY bundles and manages its own. The installer also disables known conflicts automatically.

> Flash the release ZIP from your root manager and reboot. Open the KRINTEGRITY WebUI to see the verdict and choose the engine / keybox / PIF profile.

Removing KRINTEGRITY also removes the backend modules it installed (after a reboot); a copy you installed yourself later stays. Your keybox, target lists and PIF profile are kept in `/data/adb` for the next install.

## 🔑 Credits & upstreams

KRINTEGRITY is packaged by **krilikd**. It builds on and bundles the work of others, each under its own license — see [CREDITS.md](CREDITS.md) / [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and [NOTICE](NOTICE):

- **Specter** control plane — dpejoh
- **TrickyStoreOSS** — beakthoven (GPL‑3.0)
- **TEESimulator** — JingMatrix
- **PlayIntegrityFork** — osm0sis & chiteroman
- **Tricky Addon** — KOWX712 (Apache‑2.0)

## 📜 License

KRINTEGRITY's own code is **GPL‑3.0** ([LICENSE](LICENSE)). Bundled third‑party components keep their own licenses; redistribution must keep [NOTICE](NOTICE) and the per‑component notices. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

<p align="center"><sub>KRILIKD FACTORY · one stack: Kernel · KriSUSFS · KriZygisk · KRINTEGRITY · ASB</sub></p>
