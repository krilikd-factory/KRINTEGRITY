<p align="center"><img src="https://raw.githubusercontent.com/krilikd-factory/KRINTEGRITY/main/docs/assets/social-preview.png" alt="KRINTEGRITY — Play Integrity · TEE · Keystore" width="100%"></p>

<h2 align="center">🔑 KRINTEGRITY V3</h2>
<p align="center"><b>Срочный фикс цветопередачи после V2: system_server снова стартует нетронутым.<br>
Urgent display-colour fix after V2: system_server starts untouched again.</b></p>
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
> Flash **`KRINTEGRITY-V3.zip`** over V2 and reboot. Keybox, fingerprint and settings are kept. The StrongBox mask is switched off once on the first boot.

## 🎨 Display colour fix

- **StrongBox mask off by default.** When the mask is on, the Zygisk helper calls `SystemConfig.getInstance()` while system_server specializes, before `SystemServer.main`, so the singleton is built ahead of the framework. V2 had the mask on by default, and on ColorOS/OxygenOS the screen colour rendering changed after it. The link comes from the timing and the helper code; it is not yet confirmed on a device, so the mask is off, not removed.
- **V2's value reset once.** V2 seeded `toggle_mask_strongbox=1` itself, and an update keeps saved values. On the first V3 boot it is set to 0 once; if you turn the mask on again, it stays on.
- **The switch now applies before zygote.** `[main].mask_strongbox_feature` used to change only on the rite. Now it follows the WebUI switch on every boot, before zygote, so a change takes effect after a plain reboot.
- **Play Integrity is unaffected.** STRONG comes from TEE; the mask only hides the StrongBox feature.

## 🔍 Self-test and WebUI

- New **StrongBox mask** check: pass when off, warn when on or when the switch and `config.toml` differ until a reboot.
- The switch texts (RU/EN) describe the ColorOS/OxygenOS side effect.

> [!TIP]
> If the colours stay changed after V3 and a reboot, send `pm list features | grep -i display` and the KRINTEGRITY log: then the cause is elsewhere.

---

# 🇷🇺 Русский

> [!IMPORTANT]
> ### 🕯️ Поставь поверх V2 и перезагрузись
> Прошей **`KRINTEGRITY-V3.zip`** поверх V2 и перезагрузись. Keybox, отпечаток и настройки сохраняются. Маска StrongBox один раз выключается на первой загрузке.

## 🎨 Исправление цветопередачи

- **Маска StrongBox по умолчанию выключена.** При включённой маске Zygisk-помощник вызывает `SystemConfig.getInstance()` во время специализации system_server, до `SystemServer.main`, то есть строит singleton раньше фреймворка. В V2 маска была включена по умолчанию, и на ColorOS/OxygenOS после этого изменились оттенки экрана. Связь выведена по времени и по коду помощника, на устройстве ещё не подтверждена, поэтому маска выключена, а не удалена.
- **Значение V2 сбрасывается один раз.** V2 сам записал `toggle_mask_strongbox=1`, а обновление сохраняет настройки. На первой загрузке V3 оно один раз ставится в 0; если включишь маску снова, она останется включённой.
- **Переключатель применяется до zygote.** Раньше `[main].mask_strongbox_feature` менялся только при «Освящении». Теперь он следует переключателю WebUI на каждой загрузке до zygote, и изменение срабатывает после обычной перезагрузки.
- **Play Integrity не затронут.** STRONG даёт TEE, маска только скрывает функцию StrongBox.

## 🔍 Самопроверка и WebUI

- Новая проверка **«Маска StrongBox»**: pass, когда выключена; warn, когда включена или когда переключатель и `config.toml` расходятся до перезагрузки.
- Тексты переключателя (RU/EN) описывают побочный эффект на ColorOS/OxygenOS.

> [!TIP]
> Если цвета после V3 и перезагрузки не вернулись, пришли `pm list features | grep -i display` и лог KRINTEGRITY: значит, причина в другом.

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
