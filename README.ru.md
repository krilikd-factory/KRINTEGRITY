<p align="center">
  <a href="README.md"><img src="https://img.shields.io/badge/🇬🇧%20English-1f2937?style=flat-square" alt="English"></a>
  <a href="README.ru.md"><img src="https://img.shields.io/badge/🇷🇺%20Русский-16a34a?style=flat-square" alt="Русский"></a>
</p>

<p align="center">
  <img src="docs/assets/readme-cover.svg" alt="KRINTEGRITY — Play Integrity, аттестация TEE и keystore, скрытие рута: один устанавливаемый модуль. Единая система с KRILIKD Kernel, KriSUSFS, KriZygisk и AutoSystemBoost" width="100%" align="top"><br><a href="https://github.com/krilikd-factory/KRILIKD-KERNEL"><img src="docs/assets/readme-stack-1.svg" alt="KRILIKD Kernel" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriSUSFS"><img src="docs/assets/readme-stack-2.svg" alt="KriSUSFS" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KriZygisk"><img src="docs/assets/readme-stack-3.svg" alt="KriZygisk" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/KRINTEGRITY"><img src="docs/assets/readme-stack-4.svg" alt="KRINTEGRITY" width="20%" align="top"></a><a href="https://github.com/krilikd-factory/AutoSystemBoost"><img src="docs/assets/readme-stack-5.svg" alt="AutoSystemBoost" width="20%" align="top"></a>
</p>

<p align="center"><strong>Play Integrity, аппаратная keystore-аттестация и скрытие рута — одним устанавливаемым модулем.</strong></p>
<p align="center">🔑 Один прошиваемый модуль: <b>control plane</b> аттестации с единственным автоматическим keystore-движком (<b>KriKey</b>) и компонентом отпечатка устройства (<b>KriPIF</b>) внутри — он строит цепочку аттестации, синхронизирует патч безопасности и сам заново сертифицирует Google Play, всё из одного масонского WebUI. Для KernelSU и форков, APatch и Magisk.</p>

<p align="center">
  <img src="https://img.shields.io/badge/PLAY_INTEGRITY-BASIC_·_DEVICE_·_STRONG-16a34a?style=for-the-badge" alt="Уровни Play Integrity">
  <img src="https://img.shields.io/badge/ДВИЖОК-KriKey_·_KriPIF-0f766e?style=for-the-badge" alt="Движок аттестации">
  <img src="https://img.shields.io/badge/WEBUI-RU_%2F_EN_·_AMOLED_%2F_GLASS-f59e0b?style=for-the-badge" alt="WebUI">
  <img src="https://img.shields.io/badge/ЛИЦЕНЗИЯ-GPL--3.0-334155?style=for-the-badge" alt="GPL-3.0">
</p>

<p align="center">
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/releases/latest"><img src="https://img.shields.io/github/v/release/krilikd-factory/KRINTEGRITY?style=for-the-badge&logo=github&label=Релиз&color=16a34a" alt="Последний релиз"></a>
  <a href="https://github.com/krilikd-factory/KRINTEGRITY/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/krilikd-factory/KRINTEGRITY/ci.yml?branch=main&style=for-the-badge&logo=github&label=CI" alt="CI"></a>
  <a href="CHANGELOG.md"><img src="https://img.shields.io/badge/📝_История_изменений-334155?style=for-the-badge" alt="Changelog"></a>
  <a href="https://t.me/KRILIKD"><img src="https://img.shields.io/badge/Telegram-229ED9?style=for-the-badge&logo=telegram&logoColor=white" alt="Telegram"></a>
  <a href="#-поддержать-проект"><img src="https://img.shields.io/badge/Поддержать%20KRINTEGRITY-DB2777?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="Поддержать разработку KRINTEGRITY"></a>
</p>

---

## 🧩 Один стек, одна экосистема

KRINTEGRITY — слой **аттестации** стека KRILIKD. Пять проектов созданы работать как единая система — один владелец на каждую поверхность, никакие два модуля не дерутся за одно свойство, монтирование или node:

| Проект | Роль в стеке |
|:---|:---|
| [⚛️ KRILIKD‑KERNEL](https://github.com/krilikd-factory/KRILIKD-KERNEL) | GKI-ядро: KernelSU‑Next + SUSFS + NoMount, BORE/ADIOS, exec-gate, телеметрия caps. |
| [👁 KriSUSFS](https://github.com/krilikd-factory/KriSUSFS) | Хирургический SUSFS-компаньон скрытия монтирований/следов. |
| [🧬 KriZygisk](https://github.com/krilikd-factory/KriZygisk) | Единственный Zygisk-движок; пофайловая изоляция и владелец exec-gate. |
| **🔑 KRINTEGRITY** *(этот репозиторий)* | **Владеет свойствами ОС, отпечатком, патчем безопасности, keystore/TEE-аттестацией и вердиктом Play Integrity.** |
| [🛸 AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost) | Слой политики производительности / энергии / температуры / сети. |

> **Один владелец на поверхность.** Когда KRINTEGRITY установлен, он единственный писатель свойств аттестации; KriSUSFS отдаёт их ему автоматически. Как все пять складываются вместе — на [странице организации](https://github.com/krilikd-factory).

## ⚡ Что такое KRINTEGRITY?

KRINTEGRITY — это не очередной набор модулей аттестации, а единый самодостаточный **control plane аттестации**, и аналогов ему нет. Один прошиваемый модуль сам строит аппаратную цепочку аттестации, держит все слои в согласии, применяет отпечаток устройства и сам заново сертифицирует Google Play — а управляешь всем этим из одного масонского WebUI. Больше нечего ставить, нечего связывать между собой, и никакие два модуля не дерутся за один keystore.

- **Два KeyMint-движка, активен строго один** — **KriKey/CMK** остаётся основным. Его демон ГЕНЕРИРУЕТ всю цепочку аттестации из keybox, а инжектор патчит keystore2 (и TEE, и StrongBox), возвращая **DEVICE / STRONG** на разлоченном загрузчике и на RKP-устройствах Android 13+. **TEESimulator-RS** — явная альтернатива, применяемая после полной перезагрузки; при soft reboot второй backend поверх живого не запускается.
- **Единый OMK Zygisk** — один внутрипроцессный payload обслуживает Pixel-профиль, Soter и EngineerMode независимо от выбранного KeyMint-backend. С V3 в system_server он ничего не делает; маска StrongBox идёт через `<unavailable-feature>`. Поэтому смена движка не удаляет OMK-следы и не обещает исчезновения семейной метки детектора.
- **Ритуал** — ты *освящаешь* устройство один раз (ритуал «Освятить устройство»): поднимается движок, ставятся keybox и патч безопасности, применяется отпечаток — а дальше каждый boot сам восстанавливает DEVICE / STRONG.

Всё живёт в одном честном **масонском WebUI** — вердикт аттестации, управление keybox, профиль устройства и патч безопасности, — а «Обзор» показывает, где устройство действительно находится, и никогда не рисует уровень, которого нет. Открытая атрибуция вендоренных компонентов — в [CREDITS.md](CREDITS.md).

## 🎛 WebUI

<p align="center"><img src="docs/assets/webui-ru.jpg" alt="WebUI KRINTEGRITY: Обзор, Keybox, Движок и Устройство, демонстрационные данные" width="100%"></p>

Четыре вкладки: **Обзор** (вердикт целостности и кнопка **«Освятить устройство»**), **Keybox**, **Движок** и **Устройство**. Тёмная, светлая и стеклянная темы. По шагам: [Как пользоваться](#-как-пользоваться).

## ✨ Возможности

| Область | Что вы получаете |
|:---|:---|
| 🏅 **Play Integrity** | BASIC · DEVICE · STRONG из одного модуля; WebUI оценивает по keybox, движку и профилю, какой уровень достижим. |
| 🔐 **Выбор KeyMint-движка** | **KriKey/CMK** строит цепочку аттестации по умолчанию. **TEESimulator-RS** выбирается явно на вкладке «Движок» и становится активным только после полной перезагрузки. Requested и active показаны отдельно. Существующие keybox/target-файлы сохраняются; мигрируют только отсутствующие файлы назначения. `spoofProvider` у KriPIF остаётся **выключенным**. |
| 🗝️ **Управление keybox** | Статус, валидность, проверки отзыва Google и RKP-истечения, умный выбор лучшего keybox по RKP (green, марка устройства, раздельные цепочки) и автозамена нездорового keybox, живой репозиторий **TAKR** и **список свежих keybox** из живого индекса TAKR (пять самых свежих *валидных* keybox, новые сверху, у каждого логотип марки, записанной внутри; нажми — откроется репозиторий для установки). |
| 📱 **Профиль устройства KriPIF** | Выбери профиль Pixel или включи ежедневное обновление валидного отпечатка Pixel (по умолчанию выкл). |
| 🩹 **Патч безопасности** | Подмена уровня патча безопасности Android из устройства (`build.prop`), последнего бюллетеня Pixel или синтетического значения текущего месяца — или задай свою дату — прямо из WebUI (по умолчанию выкл: берётся реальный патч устройства). |
| 🎯 **Редактор защищаемых приложений** | Пофайловый редактор целей на вкладке Движок: поиск, выбрать всё / снять всё и переключатель по каждому установленному приложению (с названиями), применяется одной записью. Google/GMS-ядро защищено и показано заблокированным. |
| 🎚️ **Редактор флагов OMK PIF** | Переключай поддерживаемые флаги единого payload (`spoofBuild`, `spoofProps`, `spoofVendingBuild`); старый `spoofVendingFinger` переносится в новое имя. `spoofProvider` остаётся **выкл**, чтобы движок держал аппаратную цепочку. |
| 🛡️ **Уровень StrongBox** | По умолчанию выключен. При включении OMK отключает свой StrongBox security level (`[main].mask_strongbox_feature`), а PackageManager убирает `android.hardware.strongbox_keystore` штатной записью Android `<unavailable-feature>` в `system/etc/permissions` модуля; SystemConfig применяет её в своё обычное время. STRONG держится на TEE. С V3 внутри system_server ничего не выполняется (Zygisk-помощник V2 менял цвета экрана на ColorOS/OxygenOS). Обе половины приводятся к переключателю до zygote, поэтому изменение срабатывает после перезагрузки. VINTF XML и регистрация vendor HAL в ServiceManager не перезаписываются, поэтому полная чистота детекторов не обещается. |
| 🧿 **Отдельный StrongBox keybox** | Импорт и удаление `/data/misc/keystore/omk/keybox_strongbox.xml` независимо от TEE-keybox; файл выбирается в обзоре папок прямо в WebUI. Нативная проверка требует StrongBox-метаданные, соответствующий приватный ключ и связанную подписями цепочку издателя; TEE-цепочка и одиночный самоподписанный сертификат отклоняются до атомарной записи. SB-keybox не генерируется и не подделывается. Для отдельной идентичности отключи маску и перезагрузись. |
| ♻️ **Данные Google остаются** | Обряд и кнопка «Обновить Play/GMS» чистят **только кэш** сервисов Google Play. С V4 их данные не сбрасываются сами никогда. Если STRONG так и не вернулся при исправных keybox, движке и отпечатке, сброс делается вручную: Движок → «Сбросить данные Play services», с предупреждением: выход из аккаунтов Google, карты Wallet и часы придётся добавить заново. Обычно Google обновляет вердикт сам за несколько дней, поэтому сначала стоит подождать. Данные самого Play Store обряд чистит, только если Google ответил, что аттестация неполная. |
| 🎯 **Живая главная карточка** | Состояние измеряется при каждом открытии, при возврате на страницу и раз в минуту, а планировщиком раз в 15 минут: процессы движка, внедрение в keystore2, keybox, список отзыва, отпечаток. «ЗАЩИТА РАБОТАЕТ» значит, что на телефоне всё исправно; «STRONG РАБОТАЕТ» появляется только после того, как Google подтвердил три галочки. Кнопка **Google** читает этот ответ через приложение Play Integrity API Checker (его нужно установить). |
| 🧩 **Один самодостаточный модуль** | KriKey и KriPIF вендорены и управляются централизованно — без обвязки из многих модулей, без конфликтующих писателей. |
| 🧷 **Автоочистка конфликтов** | При установке удаляет конкурирующие keystore / TEE / Play‑Integrity модули — известные id **и** эвристика по id/имени, ловящая переименованные варианты — и чистит их чужие следы в `/data/adb`, при этом **никогда** не трогая данные, которые KRINTEGRITY переиспользует (твой keybox, отпечаток, движок). Вручную ничего удалять не нужно. |
| 🔁 **Разовый железный фикс** | После самого первого освящения модуль показывает масонский тост и однократно перезагружается (~5 с), чтобы холодная загрузка закрепила инъекцию keystore2 с самого старта — только при первой установке, больше никогда. |
| 🌐 **Адаптивная карточка статуса** | Карточка модуля в root-менеджере пишет масонский статус на языке устройства (10 языков, английский как запасной) — ничего настраивать не надо. |
| ⏱️ **Свой интервал проверки** | Таймер упреждающего обновления keybox задаёшь сам — пресеты (1 / 6 / 12 / 24 / 48 ч) или любое своё значение в часах — на вкладке Keybox. |
| 🩺 **Самодиагностика** | Одно нажатие («Проверить всё» на вкладке Устройство) запускает read-only самопроверку стека — модуль, данные, requested/active/pending/running состояние keystore-движка, здоровье и локальную стабильность keybox, RKP verified-boot/марку донора/разделение TEE и StrongBox, патч, KriPIF, сети, последний ритуал, а также ограниченные SOTER/HMA-проверки — строками pass / warn / fail / не применимо с копируемым отчётом с маскированными серийниками. Недоступные app-scoped ASK/TA и PackageManager/PackageInstaller результаты честно остаются `unknown`, списки пакетов и fingerprint keybox не экспортируются. |
| 🪪 **Живая карточка статуса** | Карточка модуля в root-менеджере отражает реальное состояние целостности сама — при загрузке и после любого изменения, не только после кнопки Action — и показывает `🏅 STRONG-ready`, когда keybox strong-способен (готовность, а не утверждение, что устройство уже проходит STRONG — истину даёт PI-чекер / `diagnostics/integrity_tuner.sh`). |
| 🎨 **Масонский WebUI** | Вкладки Обзор · Keybox · Движок · Устройство — **переключаются свайпом влево/вправо**; тёмный AMOLED, светлый и Liquid Glass; RU / EN. Ритуал «Освятить устройство» раскрывает на весь экран масонскую ложу (колонны B и J, пирамида, наугольник и циркуль, всевидящее око, печать) с пятиступенчатым прогрессом. |
| 📱 **Root-менеджеры** | KernelSU и форки, APatch/FolkPatch, Magisk. Вендоренный движок — **arm64‑v8a**. |

## 📋 Проверено на

Только зафиксированные запуски; не заявляется ничего, что не наблюдалось на устройстве.

| Устройство | Прошивка | Root | Скрытие | Дата | Результат |
| :--- | :--- | :--- | :--- | :---: | :--- |
| OnePlus (ColorOS) | Android 17, GKI android16‑6.12 | KernelSU‑Next 3.4.2 | SUSFS v2.4.0 (GKI) + KriSUSFS | 2026‑12‑26 | Play Integrity **MEETS_STRONG_INTEGRITY**; самый жёсткий нативный детектор (`com.scdetector.app`) показывает **PASS** с активным движком KriKey. Удаление KRINTEGRITY переводит этот детектор в Risk 100/100 — работу делает именно аттестация. |

Отчёт с другого телефона приветствуется в [Issues](https://github.com/krilikd-factory/KRINTEGRITY/issues/new/choose).

## 🚀 Установка

**Нужно:** рутованное устройство на **KernelSU** (или форке), **APatch / FolkPatch** или **Magisk** с менеджером, поддерживающим WebUI. Вендоренный движок — **arm64‑v8a**.

**Установка в три шага:**

1. Скачай свежий **`KRINTEGRITY-*.zip`** из [Releases](https://github.com/krilikd-factory/KRINTEGRITY/releases/latest).
2. Прошей его в root-менеджере (*Модули → Установить из хранилища*).
3. **Перезагрузись.**

Вот и всё — KRINTEGRITY работает **сам по себе** на любом рутованном устройстве. Удалять другие Play‑Integrity / keystore / TEE модули заранее **не нужно**: установщик сам вычищает конкурентов и их следы, оставляя только данные, которые KRINTEGRITY переиспользует.

<details>
<summary><b>Ставишь весь стек KRILIKD?</b> (необязательно)</summary>

Ставь снизу вверх — первым обязательно только ядро; модули находят друг друга при загрузке, так что порядок остального не критичен:

1. **[KRILIKD‑KERNEL](https://github.com/krilikd-factory/KRILIKD-KERNEL)** → загрузись один раз.
2. **[KriSUSFS](https://github.com/krilikd-factory/KriSUSFS)** — скрытие монтирований/следов SUSFS.
3. **[KriZygisk](https://github.com/krilikd-factory/KriZygisk)** — единственный Zygisk-движок.
4. **KRINTEGRITY** — владеет свойствами аттестации.
5. **[AutoSystemBoost](https://github.com/krilikd-factory/AutoSystemBoost)** — политика перф/энергии/сети.
6. Перезагрузись.

</details>

## 📖 Как пользоваться

Всё живёт в **WebUI KRINTEGRITY** — открой его из root-менеджера (KernelSU / APatch: действие **Открыть / WebUI** у модуля; Magisk: через WebUI-загрузчик).

1. **Освяти устройство — одно нажатие.** На вкладке **Обзор** нажми **«Освятить устройство»**. KRINTEGRITY проводит полный ритуал — таргеты → keybox → отпечаток → патч безопасности — запускает keystore-движок и **только в первый раз** однократно перезагружается (после короткого тоста), чтобы закрепить железный фикс. Как вернётся — готово.
2. **Прочитай вердикт.** Герой на Обзоре показывает живое состояние целостности с чипами **BASIC · DEVICE · STRONG**; карточка статуса ниже перечисляет keybox, движок, отпечаток и патч одним взглядом. Всё помещается на один экран, без скролла, при любом размере экрана.
3. **Вкладка Keybox** — проверь здоровье keybox, включи **автозамену** нездорового keybox, выбери свежий аппаратный keybox из живого списка **TAKR** и задай, **как часто** KRINTEGRITY упреждающе его перепроверяет (пресеты или свои часы).
4. **Вкладка Движок** — выбери **профиль устройства** Pixel (или включи ежедневное обновление отпечатка), отредактируй список **защищаемых приложений** и подстрой флаги KriPIF.
5. **Вкладка Устройство** — одно нажатие **«Проверить всё»** (read-only диагностика), посмотри **братство авторов** (авторы) и скопируй отчёт с маскированными серийниками. Нажатие на автора открывает его профиль GitHub в браузере и возвращает тебя обратно на вкладку Устройство, ровно туда, где ты был.

> **Проверь, что работает:** запусти любой чекер Play Integrity (или жёсткий нативный детектор). С активным движком должно быть **DEVICE / STRONG**; удали KRINTEGRITY — тот же чекер падает. Это и есть работа аттестации.

Твой keybox, списки целей и профиль устройства лежат в `/data/adb` и переживают следующую установку.

## 🔑 Благодарности и апстримы

KRINTEGRITY упакован **krilikd**. Он построен на открытом коде и вендорит его, каждый компонент под своей лицензией. Полная атрибуция — из какого апстрима каждый движок и кто автор — ведётся в [CREDITS.md](CREDITS.md), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [NOTICE](NOTICE) и покомпонентных уведомлениях в [`LICENSES/`](LICENSES/).

## ⭐ Поддержать проект

**Если KRINTEGRITY держит ваше устройство аттестованным, а приложения — довольными, подумайте о поддержке разработки.** Добровольные взносы помогают оплачивать время разработки, тестирование на устройствах, отладку, документацию и сопровождение релизов. Любой вклад ценен, независимо от размера.

KRINTEGRITY остаётся бесплатным и открытым. Донаты не открывают функции и не дают приоритетной поддержки. Если возможности задонатить нет — тестирование, конструктивная обратная связь и репосты проекта так же приветствуются.

Разовый взнос — через PayPal или Revolut ниже; криптовалюта — в разворачиваемом разделе.

- 💬 [Telegram](https://t.me/KRILIKD)
- 🐛 [Сообщить об ошибке на GitHub](https://github.com/krilikd-factory/KRINTEGRITY/issues)
- ⭐ Поставьте звезду репозиторию

<p align="center">
  <a href="https://paypal.me/lugaru46"><img src="https://img.shields.io/badge/PayPal-Support-00457C?style=for-the-badge&logo=paypal&logoColor=white" alt="PayPal"></a>
  <a href="https://revolut.me/dmytroa6f7"><img src="https://img.shields.io/badge/Revolut-Support-191C1F?style=for-the-badge&logo=revolut&logoColor=white" alt="Revolut"></a>
</p>

<details>
<summary><b>🪙 Криптовалюта</b> — BTC · ETH · USDT · USDC · SOL · GRAM</summary>

| Актив | Сеть | Адрес |
|:--|:--|:--|
| <img src="https://img.shields.io/badge/BTC-F7931A?style=flat-square&logo=bitcoin&logoColor=white" alt="BTC"> | Bitcoin | `3FFogzCGvtJJN4dpxE9QVh1LXJmfFW76ij` |
| <img src="https://img.shields.io/badge/ETH-627EEA?style=flat-square&logo=ethereum&logoColor=white" alt="ETH"> | Ethereum | `0x7ecB66B9F29919D05f602Ba849AB7fAacbe8787e` |
| <img src="https://img.shields.io/badge/USDT-26A17B?style=flat-square&logo=tether&logoColor=white" alt="USDT"> | TRON · TRC-20 | `TWfAxWvU5MRjm87Qsy8uXep7Z3AFAiATuo` |
| <img src="https://img.shields.io/badge/USDC-2775CA?style=flat-square&logo=circle&logoColor=white" alt="USDC"> | Solana | `Epvu3PZR3AVqKYpJeHzQm1WUnn22uM2bEkgmqePMX6tN` |
| <img src="https://img.shields.io/badge/SOL-9945FF?style=flat-square&logo=solana&logoColor=white" alt="SOL"> | Solana | `Epvu3PZR3AVqKYpJeHzQm1WUnn22uM2bEkgmqePMX6tN` |
| <img src="https://img.shields.io/badge/GRAM-0098EA?style=flat-square&logo=ton&logoColor=white" alt="GRAM"> | TON | `UQBj9WmZLqZA7kVU3prBM9gxrbr8d569RrrFD7qLe6FblONc` |

<sub>Отправляйте только указанный актив в указанной сети — перевод в другой сети не дойдёт.</sub>
</details>

## 📜 Лицензия

Собственный код KRINTEGRITY — **GPL‑3.0** ([LICENSE](LICENSE)). Встроенные сторонние компоненты сохраняют свои лицензии; при распространении обязательно сохранять [NOTICE](NOTICE) и покомпонентные уведомления. См. [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

<p align="center"><sub>KRILIKD FACTORY · один стек: Kernel · KriSUSFS · KriZygisk · KRINTEGRITY · ASB</sub></p>
