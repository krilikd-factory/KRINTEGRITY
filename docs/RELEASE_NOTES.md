<p align="center"><img src="https://raw.githubusercontent.com/krilikd-factory/KRINTEGRITY/main/docs/assets/social-preview.png" alt="KRINTEGRITY — Play Integrity · TEE · Keystore" width="100%"></p>

<h2 align="center">🔑 KRINTEGRITY V1</h2>
<p align="center"><b>Play Integrity, аппаратная keystore/TEE-аттестация и скрытие рута — одним устанавливаемым модулем.<br>
One drop-in module for Play Integrity, hardware keystore / TEE attestation and root-hiding.</b></p>
<p align="center"><a href="#-english">🇬🇧 English</a> · <a href="#-русский">🇷🇺 Русский</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Release-V1-16a34a?style=for-the-badge" alt="Release V1">
  <img src="https://img.shields.io/badge/Verdict-BASIC · DEVICE · STRONG-0ea5e9?style=for-the-badge" alt="Verdict">
  <img src="https://img.shields.io/badge/Root-KernelSU · APatch · Magisk-8b5cf6?style=for-the-badge" alt="Root managers">
</p>

---

# 🇬🇧 English

> [!IMPORTANT]
> ### 🕯️ Consecrate once
> After flashing, open the WebUI and tap **Consecrate device**. The whole attestation chain is forged one time — **DEVICE / STRONG** is then restored on every boot by itself.

> [!NOTE]
> ### 📥 Install & update
> Flash `KRINTEGRITY-V1.zip` in KernelSU / APatch / Magisk and reboot. Conflicting attestation modules are detected and cleared automatically; your keybox and fingerprint are kept across updates.

## ⚡ What is KRINTEGRITY
An attestation **control plane**. A single keystore engine (**KriKey**) and the device-fingerprint component (**KriPIF**) are vendored inside one module — no siblings, no juggling. The engine builds the entire attestation chain from the keybox itself, keeps the security patch synchronised across every layer, and re-certifies Google Play once. You consecrate the device a single time; integrity holds on its own from then on. There is nothing else like it.

## 🧩 Highlights
- 🏅 **BASIC · DEVICE · STRONG** out of the box
- 🔐 **KriKey** — software TEE + keystore engine: STRONG even when the hardware TEE is broken (`teeBroken`)
- 🗝️ **Keybox** — live catalog (TAKR), auto-check and replacement of AOSP / revoked / expired boxes
- 📱 **KriPIF** — pick a Pixel profile, auto-refresh the fingerprint
- 🩹 **Security patch** synchronised across every layer
- 🧹 Conflicting modules purged automatically on install
- 🔎 Readiness shown in the masonic **WebUI** (RU / EN · AMOLED / Glass)
- 📲 **KernelSU · APatch · Magisk**

## ✅ Compatibility
Built and verified on **OnePlus (CPH2745, Android 17 / ColorOS)**. Other arm64-v8a devices with KernelSU / APatch / Magisk should work — make a backup first.

---

# 🇷🇺 Русский

> [!IMPORTANT]
> ### 🕯️ Освятить один раз
> После прошивки открой WebUI и нажми **«Освятить устройство»**. Вся цепочка аттестации куётся один раз — дальше **DEVICE / STRONG** восстанавливается на каждой загрузке сам.

> [!NOTE]
> ### 📥 Установка и обновление
> Прошей `KRINTEGRITY-V1.zip` в KernelSU / APatch / Magisk и перезагрузись. Конфликтующие модули аттестации находятся и вычищаются автоматически; keybox и отпечаток сохраняются при обновлении.

## ⚡ Что это
**Control plane аттестации.** Единственный keystore-движок (**KriKey**) и компонент отпечатка (**KriPIF**) вживлены в один модуль — без сиблингов и жонглирования. Движок сам строит всю цепочку аттестации из keybox, синхронизирует патч безопасности по всем слоям и однократно переаттестовывает Google Play. Освящаешь устройство один раз — дальше целостность держится сама. Аналогов нет.

## 🧩 Возможности
- 🏅 **BASIC · DEVICE · STRONG** из коробки
- 🔐 **KriKey** — программный TEE + keystore-движок: STRONG даже при сломанном аппаратном TEE (`teeBroken`)
- 🗝️ **Keybox** — живой каталог (TAKR), авто-проверка и замена AOSP / отозванных / просроченных
- 📱 **KriPIF** — профили Pixel на выбор, авто-обновление отпечатка
- 🩹 **Security patch** синхронизируется по всем слоям
- 🧹 Авто-чистка конфликтующих модулей при установке
- 🔎 Готовность видна в масонском **WebUI** (RU / EN · AMOLED / Glass)
- 📲 **KernelSU · APatch · Magisk**

## ✅ Совместимость
Собрано и проверено на **OnePlus (CPH2745, Android 17 / ColorOS)**. Другие arm64-v8a устройства с KernelSU / APatch / Magisk должны работать — сначала сделай резервную копию.

---

### 🧩 Works with · Работает вместе с

| | Latest · Последний |
|:---|:---|
| ⚛️ **KRILIKD Kernel** | [releases/latest](https://github.com/krilikd-factory/KRILIKD-KERNEL/releases/latest) |
| 🚀 **AutoSystemBoost** | [releases/latest](https://github.com/krilikd-factory/AutoSystemBoost/releases/latest) |
| 🧬 **KriZygisk** | [releases/latest](https://github.com/krilikd-factory/KriZygisk/releases/latest) |
| 👁 **KriSUSFS** | [releases/latest](https://github.com/krilikd-factory/KriSUSFS/releases/latest) |

---

<p align="center"><i>Печать Великого Архитектора истинна — KRINTEGRITY тому свидетель.</i></p>
