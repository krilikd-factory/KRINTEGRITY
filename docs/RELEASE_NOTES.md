<p align="center"><img src="https://raw.githubusercontent.com/krilikd-factory/KRINTEGRITY/main/docs/assets/social-preview.png" alt="KRINTEGRITY — Play Integrity · TEE · Keystore" width="100%"></p>

<h2 align="center">🔑 KRINTEGRITY V2</h2>
<p align="center"><b>Android 17, безопасный StrongBox и восстановленный OMK — в одном модуле.<br>
Android 17, a safer StrongBox path and a repaired OMK engine — in one drop-in module.</b></p>
<p align="center"><a href="#-english">🇬🇧 English</a> · <a href="#-русский">🇷🇺 Русский</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Release-V2-16a34a?style=for-the-badge" alt="Release V2">
  <img src="https://img.shields.io/badge/StrongBox-Direct DEX · Independent Keybox-0ea5e9?style=for-the-badge" alt="StrongBox V2">
  <img src="https://img.shields.io/badge/Root-KernelSU · APatch · Magisk-8b5cf6?style=for-the-badge" alt="Root managers">
</p>

---

# 🇬🇧 English

> [!IMPORTANT]
> ### 🕯️ Install, reboot, consecrate
> Flash **`KRINTEGRITY-V2.zip`** in KernelSU / APatch / Magisk and reboot. Then open the WebUI and tap **Consecrate device**. Your keybox, fingerprint and settings are preserved across updates.

## 🛡️ StrongBox, rebuilt without the bootloop path

- **No LSPlant/Dobby or ART method hooks in `system_server`.** An in-memory DEX helper edits the existing `SystemConfig.getAvailableFeatures()` singleton map directly before PackageManagerService receives it. The same approach is used on Android 17/API 37; a failure leaves the original feature list intact.
- **PackageManager + OMK Keystore agree.** With **StrongBox level** enabled, PackageManager no longer advertises `android.hardware.strongbox_keystore`, while OMK withholds its StrongBox security level. TEE-backed STRONG remains independent.
- **A real independent StrongBox identity.** The Engine tab can import or remove `/data/misc/keystore/omk/keybox_strongbox.xml` without touching the TEE keybox, its pin or catalog state.
- **Validation before replacement.** The native importer checks the private key, StrongBox leaf metadata and a signature-linked issuer chain. A TEE-labelled keybox, a broken chain or a single self-signed certificate is rejected before the atomic write; the previous valid override survives a failed import.
- **Separate telemetry.** StrongBox validity, expiry, level and file size are shown independently of the TEE certificate. To use the dedicated identity, disable the mask and reboot.

> [!WARNING]
> ### Honest boundaries
> VINTF XML and the vendor ServiceManager registration are **not** masked. Consequently, V2 does not promise full Duck clearance or consistency across all four StrongBox surfaces. It also does not repair a broken eSE, provision StrongBox RKP on an unsupported device, or generate a genuine SB keybox. Supply a real StrongBox private key and its matching chain — never rename a TEE keybox.

## 🔧 Engine and Android 17 fixes

- **Rust Keystore2 corrections:** finalized or missing operations return `INVALID_OPERATION_HANDLE` with AOSP-compatible context; `importWrappedKey` uses the standard `KeyDescriptor` again.
- **Safe configuration migration:** multiline TA delay arrays and already-corrupted tails are repaired without recreating `[crypto]`, the keybox or owner settings. Migration is read-back-verified and idempotent.
- **Bundled binaries actually win:** installer and daemon apply the expected SELinux label to both `keymint` and `inject`; daemon, injector and management commands prefer the current module payload over legacy hot-update copies.
- **Source-verified VBMeta public-key digest:** Android 17 uses only the existing bootloader value or the SHA-256 of the active top-level VBMeta public key. No donor digest, `vb_hash` substitution or random fallback.
- **One unified OMK Zygisk payload:** PIF, Soter, EngineerMode and StrongBox masking share one slot. PIF imports have hash/read-back guards; `spoofVendingFinger` migrates to `spoofVendingBuild`.
- **PIF flags are written one at a time:** concurrent WebUI and daemon writes no longer lose an update, and a writer killed mid-update does not block the next one.

## 🎯 HMA-OSS and WebUI

- Detector-focused HMA scope replaces the legacy “hide every user app” blanket. Existing owner scope is preserved, no-op writes are skipped and live read-back verifies the result.
- RKP donor brand / boot state, per-chain TEE/StrongBox metadata and shared-intermediate warnings are visible without modifying Google-signed data.
- The WebUI remains bilingual (RU / EN), with AMOLED, light and Liquid Glass themes.

## ✅ Package and compatibility

- **Architecture:** `arm64-v8a` only; the unverified 32-bit Zygisk payload is not shipped.
- **Managers:** KernelSU and forks, APatch / FolkPatch, Magisk with WebUI support.
- **Field baseline:** OnePlus CPH2745, Android 17 / ColorOS. Earlier device runs restored BASIC / DEVICE / STRONG after the boot-safety fixes. The new V2 StrongBox path has been compiled and headless-tested; its final device-specific detector result still requires an on-device check.

---

# 🇷🇺 Русский

> [!IMPORTANT]
> ### 🕯️ Установка, перезагрузка, освящение
> Прошей **`KRINTEGRITY-V2.zip`** в KernelSU / APatch / Magisk и перезагрузись. Затем открой WebUI и нажми **«Освятить устройство»**. Keybox, отпечаток и настройки сохраняются при обновлении.

## 🛡️ StrongBox без прежнего bootloop-пути

- **Никаких LSPlant/Dobby и ART hooks в `system_server`.** In-memory DEX напрямую изменяет singleton-Map `SystemConfig.getAvailableFeatures()` до её передачи в PackageManagerService. Это же работает на Android 17/API 37; при ошибке исходный список функций сохраняется.
- **PackageManager и OMK Keystore согласованы.** При включённом **«Уровне StrongBox»** PackageManager не объявляет `android.hardware.strongbox_keystore`, а OMK не публикует StrongBox security level. STRONG на TEE остаётся независимым.
- **Настоящая отдельная StrongBox-идентичность.** На вкладке «Движок» можно импортировать или удалить `/data/misc/keystore/omk/keybox_strongbox.xml`, не затрагивая TEE-keybox, его pin и catalog state.
- **Проверка до замены.** Нативный импорт проверяет приватный ключ, StrongBox-метаданные листа и связанную подписями цепочку издателя. TEE-keybox, сломанная цепочка и одиночный self-signed сертификат отклоняются до атомарной записи; прежний валидный override сохраняется.
- **Отдельная телеметрия.** Validity, expiry, уровень и размер StrongBox не заимствуются из TEE. Для отдельной идентичности отключи маску и перезагрузись.

> [!WARNING]
> ### Честные ограничения
> VINTF XML и регистрация vendor HAL в ServiceManager **не маскируются**. Поэтому V2 не обещает полную чистоту Duck или согласование всех четырёх StrongBox-поверхностей. Релиз также не чинит неисправный eSE, не провизионирует StrongBox RKP на неподдерживаемом устройстве и не генерирует настоящий SB-keybox. Нужен подлинный StrongBox private key с соответствующей цепочкой — переименованный TEE-файл не подходит.

## 🔧 Движок и Android 17

- **Исправления Rust Keystore2:** finalized/отсутствующий operation получает `INVALID_OPERATION_HANDLE` с AOSP-контекстом; `importWrappedKey` снова использует стандартный `KeyDescriptor`.
- **Безопасная миграция конфига:** многострочные TA delay arrays и уже повреждённые хвосты исправляются без пересоздания `[crypto]`, keybox и настроек владельца. Read-back и идемпотентность проверяются регрессиями.
- **Bundled binaries имеют приоритет:** installer и daemon помечают и `keymint`, и `inject` нужным SELinux label; все management-команды выбирают payload текущего модуля вместо старого hot-update.
- **VBMeta public-key digest из проверенного источника:** только существующее значение bootloader или SHA-256 публичного ключа активного top-level VBMeta. Никаких donor digest, подмены на `vb_hash` и random fallback.
- **Единый OMK Zygisk:** PIF, Soter, EngineerMode и StrongBox mask занимают один slot. Импорт PIF получил hash/read-back guard; `spoofVendingFinger` переносится в `spoofVendingBuild`.
- **Флаги PIF пишутся по очереди:** одновременные записи WebUI и демона больше не теряют изменение, а процесс, убитый посреди записи, не блокирует следующий.

## 🎯 HMA-OSS и WebUI

- Scope только для детекторов вместо скрытия всех пользовательских приложений. Настройки владельца сохраняются, no-op запись пропускается, а живой read-back проверяет результат.
- Brand / boot state RKP-донора, отдельные TEE/StrongBox-цепочки и предупреждение об общем intermediate видны без изменения Google-signed данных.
- WebUI остаётся двуязычным (RU / EN), с AMOLED, светлой и Liquid Glass темами.

## ✅ Пакет и совместимость

- **Архитектура:** только `arm64-v8a`; непроверенный 32-bit Zygisk payload не входит в ZIP.
- **Менеджеры:** KernelSU и форки, APatch / FolkPatch, Magisk с поддержкой WebUI.
- **Полевая база:** OnePlus CPH2745, Android 17 / ColorOS. В предыдущих запусках после boot-safety fixes были восстановлены BASIC / DEVICE / STRONG. Новый StrongBox-путь V2 собран и проверен headless; итоговый результат на конкретном устройстве требует отдельной проверки.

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
