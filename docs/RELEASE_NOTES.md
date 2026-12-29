<p align="center"><img src="https://raw.githubusercontent.com/krilikd-factory/KRINTEGRITY/main/docs/assets/social-preview.png" alt="KRINTEGRITY — Play Integrity · TEE · Keystore" width="100%"></p>

<h2 align="center">🔑 KRINTEGRITY V3</h2>
<p align="center"><b>Маска StrongBox без побочки на цвета экрана.<br>
StrongBox mask without the display-colour side effect.</b></p>
<p align="center"><a href="#-english">🇬🇧 English</a> · <a href="#-русский">🇷🇺 Русский</a></p>

<p align="center">
  <img src="https://img.shields.io/badge/Release-V3-16a34a?style=for-the-badge" alt="Release V3">
  <img src="https://img.shields.io/badge/Fix-Display colour-f59e0b?style=for-the-badge" alt="Display colour fix">
  <img src="https://img.shields.io/badge/Root-KernelSU · APatch · Magisk-8b5cf6?style=for-the-badge" alt="Root managers">
</p>

---

# 🇬🇧 English

> [!IMPORTANT]
> ### 🕯️ Install over V2 and reboot
> Flash **`KRINTEGRITY-V3.zip`** over V2 and reboot. Keybox, fingerprint and settings are kept. The StrongBox mask is switched off once on the first boot; turn it on again in Engine → StrongBox level if you want it.

## 🎨 StrongBox mask without the colour side effect

- **What went wrong in V2.** With the mask on, a Zygisk DEX helper built `SystemConfig` inside system_server while it was still specializing, ahead of the framework, and removed StrongBox from the finished map. On ColorOS/OxygenOS the screen colour rendering changed with it.
- **The new path.** PackageManager now drops `android.hardware.strongbox_keystore` through Android's own `<unavailable-feature>` entry in the module's `system/etc/permissions`. SystemConfig applies it itself, at its normal time. With the mask off, the module's `system/` tree is removed and nothing is mounted.
- **system_server is not touched.** The bundled Zygisk payload no longer acts on `mask_strongbox_feature`; OMK keymint still reads it, so Keystore reports TEE-only. Play Integrity is unaffected: STRONG comes from TEE.
- **Applies after a reboot.** Both halves follow the WebUI switch on every boot, before zygote.

## 🔍 Self-test and WebUI

- The **StrongBox mask** check compares the switch, `config.toml`, the XML and the live `pm list features`.
- The StrongBox section is short again: no long notes.

---

# 🇷🇺 Русский

> [!IMPORTANT]
> ### 🕯️ Поставь поверх V2 и перезагрузись
> Прошей **`KRINTEGRITY-V3.zip`** поверх V2 и перезагрузись. Keybox, отпечаток и настройки сохраняются. Маска StrongBox один раз выключается на первой загрузке; при желании включи её снова: Движок → Уровень StrongBox.

## 🎨 Маска StrongBox без побочки на цвета

- **Что было в V2.** При включённой маске Zygisk-помощник строил `SystemConfig` внутри system_server ещё во время его специализации, раньше фреймворка, и вырезал StrongBox из готовой Map. На ColorOS/OxygenOS вместе с этим менялась цветопередача экрана.
- **Новый путь.** PackageManager теперь убирает `android.hardware.strongbox_keystore` штатной записью Android `<unavailable-feature>` в `system/etc/permissions` модуля. SystemConfig применяет её сам, в своё обычное время. При выключенной маске каталог `system/` модуля удаляется, и монтировать нечего.
- **system_server не трогается.** Zygisk payload больше не реагирует на `mask_strongbox_feature`; OMK keymint по-прежнему читает это поле, поэтому Keystore отвечает только TEE. Play Integrity не затронут: STRONG даёт TEE.
- **Срабатывает после перезагрузки.** Обе половины на каждой загрузке приводятся к переключателю WebUI до старта zygote.

## 🔍 Самопроверка и WebUI

- Проверка **«Маска StrongBox»** сверяет переключатель, `config.toml`, XML и живой `pm list features`.
- Раздел StrongBox снова короткий, без длинных пояснений.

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
