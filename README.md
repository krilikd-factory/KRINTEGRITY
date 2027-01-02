<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/🇬🇧%20English-16a34a?style=flat-square" alt="English"></a>
  <a href="README.ru.md"><img src="https://img.shields.io/badge/🇷🇺%20Русский-1f2937?style=flat-square" alt="Русский"></a>
</p>

<p align="center">
  <img src="docs/assets/readme-cover.svg" alt="KRINTEGRITY — Play Integrity, TEE and keystore attestation, root hiding: one drop-in module. One system with KRILIKD Kernel, KriSUSFS, KriZygisk and AutoSystemBoost" width="100%" align="top"><br><a href="https://github.com/krilikd-factory/KRILIKD-KERNEL"><img src="docs/assets/readme-stack-1.svg" alt="KRILIKD Kernel" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriSUSFS"><img src="docs/assets/readme-stack-2.svg" alt="KriSUSFS" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriZygisk"><img src="docs/assets/readme-stack-3.svg" alt="KriZygisk" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="docs/assets/readme-stack-4.svg" alt="KRINTEGRITY" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/AutoSystemBoost"><img src="docs/assets/readme-stack-5.svg" alt="AutoSystemBoost" width="20%" align="top"></a>
</p>

<p align="center"><strong>Play Integrity, hardware-keystore attestation and root-hiding — one drop-in module.</strong></p>
<p align="center">🔑 One flashable module: an attestation <b>control plane</b> with a single automatic keystore engine (<b>KriKey</b>) and device‑fingerprint component (<b>KriPIF</b>) vendored inside — it builds the attestation chain, keeps the security patch synchronised and re‑certifies Google Play by itself, all from one masonic WebUI. For KernelSU and forks, APatch and Magisk.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PLAY_INTEGRITY-BASIC_·_DEVICE_·_STRONG-16a34a?style=for-the-badge" alt="Play Integrity levels">
  <img src="https://img.shields.io/badge/ENGINE-KriKey_·_KriPIF-0f766e?style=for-the-badge" alt="Attestation engine">
  <img src="https://img.shields.io/badge/WEBUI-RU_%2F_EN_·_AMOLED_%2F_GLASS-f59e0b?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/LICENSE-GPL--3.0-334155?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/releases/latest"><img src="https://img.shields.io/github/v/release/krilikd-factory/KRINTEGRITY?style=for-the-badge&logo=github&label=Release&color=16a34a" alt="Latest release"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/krilikd-factory/KRINTEGRITY/ci.yml?branch=main&style=for-the-badge&logo=github&label=CI" alt="CI"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/📝_Changelog-334155?style=for-the-badge" alt="Changelog"></a>
  <a href="https://t.me/KRILIKD"><img src="https://img.shields.io/badge/Telegram-229ED9?style=for-the-badge&logo=telegram&logoColor=white" alt="Telegram"></a>
  <a href="#-support-the-project"><img src="https://img.shields.io/badge/Support%20KRINTEGRITY-DB2777?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Support KRINTEGRITY development"></a>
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

KRINTEGRITY is not another bundle of attestation modules — it is a single, self‑contained **attestation control plane**, and there is nothing quite like it. One flashable module builds its own hardware attestation chain, keeps every layer in step, applies the device fingerprint and re‑certifies Google Play by itself — and you drive all of it from one masonic WebUI. Nothing else to install, nothing to wire together, no two modules fighting over the same keystore.

- **Two KeyMint engines, exactly one active** — **KriKey/CMK** remains the default. Its daemon GENERATES the whole attestation chain from the keybox and its injector patches keystore2 (both TEE and StrongBox), returning **DEVICE / STRONG** on an unlocked bootloader and on Android 13+ RKP devices. **TEESimulator-RS** is an explicit alternative applied after a full reboot; a soft reboot never starts a second backend beside a live one.
- **Unified OMK Zygisk** — one in‑process payload covers the Pixel device profile, Soter and EngineerMode regardless of the selected KeyMint backend. Since V3 it does nothing in system_server; the StrongBox mask goes through `<unavailable-feature>`. Switching engines therefore neither removes OMK traces nor promises that an OMK-family detector label disappears.
- **The rite** — you *consecrate* the device once (the «Освятить устройство» rite): the engine comes up, the keybox and security patch are set, the fingerprint applies — and every boot afterward restores DEVICE / STRONG on its own.

It all lives in one honest **masonic WebUI** — the attestation verdict, keybox management, the device profile and the security patch — and the Overview shows where the device truly stands, never a level it has not reached. Open attribution for the vendored components is in [CREDITS.md](CREDITS.md).

## 🎛 WebUI

<p align="center"><img src="docs/assets/webui-en.jpg" alt="KRINTEGRITY WebUI: Overview, Keybox, Engine and Device, sample data" width="100%"></p>

Four tabs: **Overview** (the integrity verdict and the one‑tap **Consecrate device**), **Keybox**, **Engine** and **Device**. Dark, light and glass themes. Step by step: [How to use](#-how-to-use).

## ✨ Highlights

| Area | What you get |
|:---|:---|
| 🏅 **Play Integrity** | BASIC · DEVICE · STRONG from one module; the WebUI estimates from the keybox, the engine and the profile which level is within reach. |
| 🔐 **KeyMint engine selection** | **KriKey/CMK** builds the attestation chain by default. **TEESimulator-RS** can be selected explicitly in the Engine tab and becomes active only after a full reboot. Requested and active states are shown separately. Existing keybox/target files are preserved; only missing destination files are migrated. KriPIF's `spoofProvider` stays **off**. |
| 🗝️ **Keybox management** | Status, validity, Google‑revocation and RKP‑expiry checks, smart RKP‑ranked pick of the best keybox (green, device brand, distinct chains) and auto‑replace of an unhealthy keybox, the live **TAKR** repository, and a **fresh‑keybox list** drawn from the live TAKR index (the five freshest *valid* keyboxes, newest first, each with the logo of the phone brand recorded inside it; tap one to open the repository and install). |
| 📱 **KriPIF device profile** | Pick a Pixel device profile, or switch on the daily refresh of a valid Pixel fingerprint (off by default). |
| 🩹 **Security patch** | Spoof the Android security‑patch level from the device (`build.prop`), the latest Pixel bulletin or a synthetic current‑month value — or pin a custom date — straight from the WebUI (off by default: the device's real patch is used). |
| 🎯 **Protected‑apps editor** | A per‑app target editor on the Engine tab: search, select‑all / clear‑all and a per‑app toggle over every installed app (with labels), applied in one write. The Google/GMS core apps stay protected and are shown locked. |
| 🎚️ **OMK PIF flags editor** | Toggle the supported unified-payload flags (`spoofBuild`, `spoofProps`, `spoofVendingBuild`); legacy `spoofVendingFinger` migrates to the new name. `spoofProvider` stays **off** so the engine keeps the hardware chain. |
| 🛡️ **StrongBox level** | Off by default. When on, OMK withholds its StrongBox security level (`[main].mask_strongbox_feature`) and PackageManager drops `android.hardware.strongbox_keystore` through Android's own `<unavailable-feature>` entry in the module's `system/etc/permissions`, applied by SystemConfig at its normal time; TEE still provides STRONG. Since V3 nothing runs inside system_server (V2's Zygisk helper changed the screen colours on ColorOS/OxygenOS). Both halves follow the switch before zygote, so a change applies after a reboot. VINTF XML and vendor ServiceManager registration are not rewritten, so full detector clearance is not promised. |
| 🧿 **Independent StrongBox keybox** | Import or remove `/data/misc/keystore/omk/keybox_strongbox.xml` separately from the TEE keybox; the file is picked in a folder browser inside the WebUI. Native validation requires StrongBox metadata, a matching private key and a signed issuer chain; TEE‑labelled and single self‑signed inputs are rejected before an atomic write. No SB keybox is generated or fabricated. Disable the mask and reboot to use the dedicated identity. |
| ♻️ **Google data stays yours** | The rite and the “Refresh Play/GMS” button clear **only the cache** of Play services. Since V4 nothing clears their data by itself. If STRONG still does not return while keybox, engine and fingerprint are healthy, Engine → “Reset Play services data” does it by hand, after a warning: Google accounts are signed out, Wallet cards have to be added again and a watch paired again. Google usually refreshes the verdict by itself in a few days, so waiting comes first. The Play Store's own data is cleared by the rite only when Google itself answered that attestation is incomplete. |
| 🎯 **Live main card** | The state is measured on every open, on return to the page and every minute, and by the scheduler every 15 minutes: engine processes, injection into keystore2, keybox, revocation list, fingerprint. “PROTECTION IS ON” means everything local is fine; “STRONG IS WORKING” appears only after Google confirmed all three checks. The **Google** button reads that answer through the Play Integrity API Checker app (has to be installed). |
| 🧩 **One self‑contained module** | KriKey and KriPIF are vendored and driven centrally — no multi‑module wiring, no conflicting writers. |
| 🧷 **Conflict auto‑purge** | On install it removes competing keystore / TEE / Play‑Integrity modules — known ids **and** a name/id heuristic that catches renamed variants — and cleans their foreign traces in `/data/adb`, while **never** touching the data KRINTEGRITY reuses (your keybox, fingerprint, engine). Nothing to uninstall by hand. |
| 🔁 **One‑time hardware fix** | After the very first consecration the module shows a masonic toast and reboots once (~5 s) so a cold boot locks the keystore2 injection in from the start — first install only, never again. |
| 🌐 **Adaptive status card** | The root‑manager module card writes its masonic status in the device's own language (10 languages, English fallback) — no setting to touch. |
| ⏱️ **Your refresh interval** | The proactive keybox‑refresh timer is yours to set — presets (1 / 6 / 12 / 24 / 48 h) or any custom hour value — from the Keybox tab. |
| 🩺 **Diagnostics self‑test** | One tap (“Проверить всё” on the Device tab) runs a read‑only stack self‑test — module, data, requested/active/pending/running keystore state, keybox health and local stability, RKP verified-boot/donor brand/TEE–StrongBox separation, security patch, KriPIF, network reachability, the last rite, and bounded SOTER/HMA checks — as pass / warn / fail / n/a rows with a copyable, serial‑masked report. App-scoped ASK/TA and PackageManager/PackageInstaller results stay `unknown` when shell evidence is insufficient; package lists and the keybox fingerprint are not exported. |
| 🪪 **Live status card** | The root‑manager module card reflects the real integrity state on its own — at boot and after any change, not only after the Action button — and shows `🏅 STRONG-ready` when the keybox is strong‑capable (readiness, not a claim the device already passes STRONG — the ground truth is the PI checker / `diagnostics/integrity_tuner.sh`). |
| 🎨 **Masonic WebUI** | Overview · Keybox · Engine · Device tabs — **swipe left/right to move between them**; dark AMOLED, light and Liquid Glass; RU / EN. The "Освятить устройство" rite opens a full‑screen masonic lodge (pillars B and J, the pyramid, square and compasses, the all‑seeing eye, the seal) with five degrees of progress. |
| 📱 **Root managers** | KernelSU and forks, APatch/FolkPatch, Magisk. The vendored engine is **arm64‑v8a**. |

## 📋 Checked on

Only runs that were recorded; nothing is claimed that was not observed on a device.

| Device | Firmware | Root | Hiding | Date | Result |
| :--- | :--- | :--- | :--- | :---: | :--- |
| OnePlus (ColorOS) | Android 17, GKI android16‑6.12 | KernelSU‑Next 3.4.2 | SUSFS v2.4.0 (GKI) + KriSUSFS | 2026‑12‑26 | Play Integrity **MEETS_STRONG_INTEGRITY**; the hardest native detector (`com.scdetector.app`) reports **PASS** with the KriKey engine active. Removing KRINTEGRITY flips that detector to Risk 100/100 — attestation is doing the work. |

A report from another phone is welcome in [Issues](https://github.com/krilikd-factory/KRINTEGRITY/issues/new/choose).

## 🚀 Installation

**You need:** a rooted device on **KernelSU** (or a fork), **APatch / FolkPatch** or **Magisk**, with a WebUI‑capable manager. The vendored engine is **arm64‑v8a**.

**Install in three steps:**

1. Download the latest **`KRINTEGRITY-*.zip`** from [Releases](https://github.com/krilikd-factory/KRINTEGRITY/releases/latest).
2. Flash it in your root manager (*Modules → Install from storage*).
3. **Reboot.**

That's it — KRINTEGRITY works **on its own** on any rooted device. You do **not** need to remove other Play‑Integrity / keystore / TEE modules first: the installer auto‑purges competing modules and cleans their traces, keeping only the data KRINTEGRITY reuses.

<details>
<summary><b>Installing the whole KRILIKD stack?</b> (optional)</summary>

Install from the bottom layer up — only the kernel has to come first; the modules find each other at boot, so the rest of the order is not critical:

1. **[KRILIKD‑KERNEL](https://github.com/krilikd-factory/KRILIKD-KERNEL)** → boot once.
2. **[KriSUSFS](https://github.com/krilikd-factory/KriSUSFS)** — SUSFS mount/trace hiding.
3. **[KriZygisk](https://github.com/krilikd-factory/KriZygisk)** — the single Zygisk engine.
4. **KRINTEGRITY** — owns the attestation properties.
5. **[AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost)** — perf/power/net policy.
6. Reboot.

</details>

## 📖 How to use

Everything lives in the **KRINTEGRITY WebUI** — open it from your root manager (KernelSU / APatch: the module's **Open / WebUI** action; Magisk: via a WebUI loader).

1. **Consecrate the device — one tap.** On the **Overview** tab press **«Освятить устройство» / Consecrate device**. KRINTEGRITY runs the full rite — targets → keybox → fingerprint → security patch — starts the keystore engine, and **the first time only** reboots once (after a short toast) to lock the hardware fix in. When it comes back, you're done.
2. **Read the verdict.** The Overview hero shows the live integrity state with **BASIC · DEVICE · STRONG** chips; the status card lists keybox, engine, fingerprint and patch at a glance. It all fits on one screen, no scrolling, on any screen size.
3. **Keybox tab** — check keybox health, turn on **auto‑replace** of an unhealthy keybox, pick a fresh hardware keybox from the live **TAKR** list, and set **how often** KRINTEGRITY proactively re‑checks it (presets or your own hours).
4. **Engine tab** — pick a Pixel **device profile** (or enable the daily fingerprint refresh), edit the **protected‑apps** list, and tune the KriPIF flags.
5. **Device tab** — one tap **«Проверить всё» / Run self‑test** (read‑only diagnostics), see the **authors' brotherhood** (credits), and copy a serial‑masked report. Tapping an author opens their GitHub profile in your browser and brings you back to the Device tab, right where you left off.

> **Verify it works:** run any Play Integrity checker (or a hard native detector). With the engine active you should see **DEVICE / STRONG**; remove KRINTEGRITY and the same checker fails — that's the attestation doing the work.

Your keybox, target lists and device profile live in `/data/adb` and survive the next install.

## 🔑 Credits & upstreams

KRINTEGRITY is packaged by **krilikd**. It builds on and vendors open‑source work, each component under its own license. The full attribution — which upstream project each engine comes from and who authored it — is kept in [CREDITS.md](CREDITS.md), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [NOTICE](NOTICE) and the per‑component notices in [`LICENSES/`](LICENSES/).

## ⭐ Support the project

**If KRINTEGRITY keeps your device attested and your apps happy, consider supporting its development.** Voluntary contributions help sustain development time, device testing, debugging, documentation and release maintenance. Every contribution is appreciated, regardless of size.

KRINTEGRITY remains free and open source. Donations do not unlock features or guarantee priority support. If you cannot donate, testing, constructive feedback and sharing the project are equally welcome.

Choose a one-time contribution via PayPal or Revolut below; cryptocurrency options are available in the expandable section.

- 💬 [Telegram](https://t.me/KRILIKD)
- 🐛 [Report an issue on GitHub](https://github.com/krilikd-factory/KRINTEGRITY/issues)
- ⭐ Star the repository

<p align="center">
  <a href="https://paypal.me/lugaru46"><img src="https://img.shields.io/badge/PayPal-Support-00457C?style=for-the-badge&logo=paypal&logoColor=white" alt="PayPal"></a>
  <a href="https://revolut.me/dmytroa6f7"><img src="https://img.shields.io/badge/Revolut-Support-191C1F?style=for-the-badge&logo=revolut&logoColor=white" alt="Revolut"></a>
</p>

<details>
<summary><b>🪙 Crypto</b> — BTC · ETH · USDT · USDC · SOL · GRAM</summary>

| Asset | Network | Address |
|:--|:--|:--|
| <img src="https://img.shields.io/badge/BTC-F7931A?style=flat-square&logo=bitcoin&logoColor=white" alt="BTC"> | Bitcoin | `3FFogzCGvtJJN4dpxE9QVh1LXJmfFW76ij` |
| <img src="https://img.shields.io/badge/ETH-627EEA?style=flat-square&logo=ethereum&logoColor=white" alt="ETH"> | Ethereum | `0x7ecB66B9F29919D05f602Ba849AB7fAacbe8787e` |
| <img src="https://img.shields.io/badge/USDT-26A17B?style=flat-square&logo=tether&logoColor=white" alt="USDT"> | TRON · TRC-20 | `TWfAxWvU5MRjm87Qsy8uXep7Z3AFAiATuo` |
| <img src="https://img.shields.io/badge/USDC-2775CA?style=flat-square&logo=circle&logoColor=white" alt="USDC"> | Solana | `Epvu3PZR3AVqKYpJeHzQm1WUnn22uM2bEkgmqePMX6tN` |
| <img src="https://img.shields.io/badge/SOL-9945FF?style=flat-square&logo=solana&logoColor=white" alt="SOL"> | Solana | `Epvu3PZR3AVqKYpJeHzQm1WUnn22uM2bEkgmqePMX6tN` |
| <img src="https://img.shields.io/badge/GRAM-0098EA?style=flat-square&logo=ton&logoColor=white" alt="GRAM"> | TON | `UQBj9WmZLqZA7kVU3prBM9gxrbr8d569RrrFD7qLe6FblONc` |

<sub>Send only the listed asset on the listed network — a transfer on another network will not arrive.</sub>
</details>

## 📜 License

KRINTEGRITY's own code is **GPL‑3.0** ([LICENSE](LICENSE)). Bundled third‑party components keep their own licenses; redistribution must keep [NOTICE](NOTICE) and the per‑component notices. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

<p align="center"><sub>KRILIKD FACTORY · one stack: Kernel · KriSUSFS · KriZygisk · KRINTEGRITY · ASB</sub></p>
