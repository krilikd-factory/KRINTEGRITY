# KRINTEGRITY — Changelog

## V2 — HMA-OSS: бережная автонастройка / gentle HMA-OSS auto-config

> Правки по полевому аудиту живого конфига HMA-OSS (configVersion=95, ~540 КБ одной строкой).
> Fixes from a field audit of a live HMA-OSS config.

- **Стратегия scope: «детекторы» вместо «всех подряд».** Новый cfg `hma_scope_mode`
  (`detectors` по умолчанию, `all` — легаси). Раньше автогенерация загоняла в scope ВСЕ
  пользовательские приложения (`pm list packages -3`): сотни записей с активным hiding,
  из-за чего файловые менеджеры (Solid Explorer) не могли сохранять файлы для приложений,
  которые root никогда не проверяют. Теперь цели — только приложения из пресета
  `detector_apps` собственного пресет-кэша HMA-OSS плюс необязательный список владельца
  `$SPECTER_DIR/hma_targets.txt`. Существующий scope (кураторская настройка владельца)
  merge не трогает — меняются только ДОБАВЛЕНИЯ.
- **Опциональная чистка легаси-одеяла.** cfg `hma_prune_non_detectors` (по умолчанию `0` —
  ничего не удаляется). При `1` merge работает в режиме replace: остаются whitelist-записи
  владельца (`useWhitelist=true`) и цели-детекторы, остальные не-whitelist записи
  вычищаются.
- **No-op пропуск записи.** Если итоговый merged-конфиг побайтово совпадает с прошлой
  установленной версией (sha256 в `$SPECTER_DIR/hma_last_installed.sha256`), живой файл
  не перезаписывается: каждая запись дёргает FileObserver HMA и меняет mtime. Прямое
  сравнение с живым файлом невозможно — HMA после нашей записи пересохраняет его,
  возвращая `configVersion`.
- **Переименование бэкапа.** Бэкап перед записью теперь `config.json.krintegrity.bak`
  (ранее `config.json.specter.bak` — Specter, прежнее кодовое имя модуля; это был НЕ
  чужой модуль). Откат при неудачной записи понимает оба имени: сначала
  `.krintegrity.bak`, затем легаси `.specter.bak`.
- **Установщик: нормализация `omkdata`.** `/data/adb/omk` — НЕ хвост, а рабочий
  runtime-каталог движка (pid-файлы демонов, флаги `restart.*`, symlink `omkdata` →
  `/data/misc/keystore/omk`); его сам установщик и пересоздаёт. Но от легаси
  `oh_my_keymint` мог остаться `omkdata` настоящей ДИРЕКТОРИЕЙ — демоны резолвили бы
  протухшие теневые данные вместо `$OMK_DIR`. Теперь установщик приводит `omkdata` к
  symlink: правильный symlink не трогает, битый/чужой перелинковывает, а реальную
  директорию откладывает в `omkdata.legacy` (данные не удаляются).
- **Исправление синтаксиса немецкой строки.** В строке `de` финального экрана закрывающая кавычка „Gerät weihen" гасила строку раньше времени и ломала `case` (syntax error → падение установки). Кавычка заменена на типографскую „…“ — экранирование в shell больше не нужно.
- **«Маскировать StrongBox» — теперь ВКЛ по умолчанию.** Дефолт `toggle_mask_strongbox`
  перевёрнут в `1`: движок рапортует TEE-only, убирая «двойной» вердикт детекторов
  (общий/отсутствующий StrongBox-intermediate, когда один keybox обслуживает TEE и
  StrongBox). Дефолт сидится только если тумблер никогда не трогали — явный выбор
  владельца не затирается; отключить можно там же (Движок → Уровень StrongBox).
  Подпись обновлена: «По умолчанию вкл.»
- **RKP-интроспекция keybox (vb_state / brand донора).** Новый парсер
  `keybox_rkp_provisioning` (lib/keybox.sh) читает Google-подписанное
  RKP-provisioning-расширение (OID 1.3.6.1.4.1.11129.2.1.30) внутри cert[0]
  цепочки: бренд донора и recorded verified-boot state. `keybox_info` публикует
  поля `rkp_brand` / `rkp_vb_state` в JSON WebUI и предупреждает в журнале, когда
  recorded state ≠ green (противоречит attested locked/VERIFIED — детекторы
  помечают это как VB key mismatch) или бренд ≠ `ro.product.manufacturer`;
  `keybox_import` выносит тот же вердикт сразу после установки импортированного
  keybox. Расширение лежит под подписью Google, поэтому отредактировать его
  нельзя — исправление одно: выбрать из каталога keybox, provisioned на
  залоченном доноре своего бренда. Парсер — чистый POSIX awk (CBOR-walker по
  DER-hex), работает на toybox без openssl; если расширения нет, поля пустые
  (unknown — модуль ничего не «угадывает»).
- **Per-chain RKP-отчёт (TEE/StrongBox).** Новый парсер `keybox_rkp_chains`
  (lib/keybox.sh) идёт по ВСЕМ PEM-блокам keybox и печатает строку на цепочку:
  `type|brand|vb_state|intermediate_id`. Тип цепочки — эвристика по subject
  organizationName листа (DER-паттерны `55040a0c/13…` «TEE»/«StrongBox»;
  неизвестное → `unknown`, не угадывается). `intermediate_id` — md5 PEM-блока
  издателя, следующего за листом. `keybox_info` публикует `rkp_chains[]`,
  `rkp_sb_present` и `rkp_distinct_intermediates` (`null`, когда цепочка одна —
  сравнивать нечего, ответ не выдумывается) и предупреждает в журнале, когда TEE
  и SB цепочки делят ОДИН intermediate («single keybox reuse» — Honeypot A2;
  реальные устройства provision'ятся разными батчами); `keybox_import` выносит
  тот же вердикт сразу после установки. Это инструмент охоты за «вариантом A»:
  keybox с раздельными SB-цепочками от донора своего бренда теперь проверяется
  локально за секунды, до установки.
- **WebUI: строка «RKP-донор» на вкладке Keybox.** Показывает `brand · vb_state`
  (+ «SB», когда StrongBox-цепочка есть; + «shared intermediate», когда
  intermediates общие). Строка скрыта, когда provisioning-метаданных нет
  (честный unknown вместо выдуманного статуса). Та же сводка добавлена в дамп
  «Копировать» на вкладке Устройство. Тумблер «Маскировать StrongBox» теперь
  по умолчанию ВКЛ и в WebUI (`cfgBool("toggle_mask_strongbox", true)`), подписи
  ru/en обновлены («По умолчанию вкл.» / «On by default.»).
- **Честное «not exposed»: слой «SB должен быть».** Остаточный сигнал варианта B
  (маска TEE-only) — расхождение «VINTF-манифест/HAL-регистрация вендорского
  keymint объявлена, а keystore2 отвечает „нет StrongBox“». Чистого рычага на
  уровне модуля здесь НЕТ: перекрытие манифеста потребовало бы mount-вмешательства
  в VINTF — новый, более грубый tell, чем сам сигнал. Фиксируем как сознательно
  незакрытое ограничение маски, а не «решённое»: реальное устройство с дохлым
  eSE выглядит так же, поэтому сигнал мягкий, но присутствует.
- **Честные ограничения.** Новые cfg пока не выведены в WebUI (правка через
  `config/val/` или будущий UI); `configVersion` по-прежнему сознательно выбрасывается из
  записываемого файла (issue #158 — HMA принимает и пересохраняет сам); валидация
  merge — структурная (баланс токенов JSON), не семантическая.

## V1 — первый релиз / first release

> **Play Integrity, аппаратная keystore/TEE-аттестация и скрытие рута — одним устанавливаемым модулем.**
> One drop-in module for Play Integrity, hardware keystore/TEE attestation and root hiding.

KRINTEGRITY — это **control plane аттестации**: единственный keystore-движок (**KriKey**) и компонент
отпечатка устройства (**KriPIF**) вендорены внутри одного модуля. Движок сам строит всю цепочку аттестации
из keybox, синхронизирует патч безопасности по всем слоям и однократно переаттестовывает Google Play. Вы
освящаете устройство один раз — дальше DEVICE/STRONG восстанавливается на каждой загрузке автоматически.

KRINTEGRITY is an attestation **control plane**: a single keystore engine (**KriKey**) and the device
fingerprint component (**KriPIF**) are vendored inside one module. The engine builds the whole attestation
chain from the keybox itself, keeps the security patch synchronised across every layer, and re-certifies
Google Play once. You consecrate the device once — DEVICE/STRONG is then restored on every boot by itself.

### Правки после релиза / Post-release fixes
- **Обновление ≠ первая установка.** Установщик взводит флаг первого запуска
  (`.first_boot_pending`) только на СВЕЖЕЙ установке. При обновлении/переустановке всё состояние
  в `/data/adb/krintegrity` сохраняется (менеджер не запускает старый `uninstall.sh` при апдейте:
  keybox, PIF-профиль, конфиг и маркеры на месте), и модуль больше не считает себя
  свежеустановленным — повторное «Освятить» не прогоняет first-run-шаги и не запускает одноразовую
  полную переаттестацию Play, выкидывающую из Google-аккаунтов (она и так под персистентным
  маркером `.gms_firstclear_done`). *(The installer arms the first-boot flag only on a genuinely
  fresh install; an update keeps all state in `/data/adb/krintegrity` and is no longer treated as a
  first run, so a repeat "Consecrate" never redoes first-run work or the one-time Play re-cert that
  signs Google accounts out.)*
- **StrongBox: ручной TEE-only режим.** Новый тумблер (Движок → «Уровень StrongBox») пишет
  `mask_strongbox_feature` в движок: устройство рапортует только TEE, и у детекторов пропадают вердикты
  «общий StrongBox-intermediate» / «нет StrongBox-intermediate», которые возникают, когда один keybox
  обслуживает и TEE, и StrongBox. STRONG держится на TEE. По умолчанию ВЫКЛ — поведение не меняется;
  включается и применяется при ритуале. *(New Engine toggle masks the optional StrongBox level (TEE-only)
  to drop the shared/absent StrongBox-intermediate findings a single reused keybox produces; STRONG still
  rests on TEE. Off by default, applied on the rite.)*
- **Установщик — на языке системы.** Язык берётся из `settings get system system_locales` (реальный
  выбор пользователя во фреймворке), а не только из prop: на ROM, где `persist.sys.locale` пуст, а
  `ro.product.locale` глобальный (`en-IN`), русский телефон больше не получает английский установщик.
  *(Installer localisation now reads the framework locale provider, not only props.)*
- **Чистка ROM/spoof-свойств — строго по ИМЕНИ.** Раньше фильтр сопоставлял ключевое слово со всей
  строкой `resetprop`, включая ЗНАЧЕНИЕ, и мог обнулить постороннее свойство, в значении которого
  случайно встречалось слово-ROM (тема курсора, рингтон). Теперь имя извлекается первым, grep идёт по
  имени. *(ROM/spoof prop sweeps match the prop NAME only, never the value.)*
- **PIF-fallback подтверждает запись профиля.** Случайный Canary-fallback помечает успех и пишет
  pin-маркер только после валидации итогового `custom.pif.prop` (непустые FINGERPRINT и MODEL) — как и
  основной путь; иначе честно падает, не выдавая пустой профиль за успех. *(Random PIF fallback validates
  the written profile before claiming success.)*
- **Авто-лечение resetprop-дырок в `system_prop` на каждой загрузке.** Новый boot-шаг
  `features/prop_heal.sh` после `boot_completed` перестраивает область `system_prop`
  (`resetprop -c`, только если область «abnormal» — без `--force`, т.е. на чистой no-op).
  Это убирает «empty leaf»/tombstone-дырки от раннего boot-churn (ROM/движок). Подтверждено
  на устройстве: Honeypot D3 `prop_area_integrity` → CLEAN (paEmptyLeaves 2→0, paTombstoneAreas
  1→0), Duck «Custom ROM» → CLEAR, «System Properties» → чисто. Живые свойства сохраняются,
  ребут не нужен; настоящий Play Integrity дырки не проверяет. *(Per-boot heal of resetprop
  tombstones in the system_prop area; verified clean on Honeypot D3 and Duck.)*
- **Иконки верхнего бара — как в KriZygisk (одна семья).** Глифы кнопок темы (месяц/солнце/**капля**)
  и кнопки обновления приведены к точным формам KriZygisk; свой изумрудно-золотой акцент, обводка и
  геометрия бара сохранены. Раньше «стекло» рисовалось прямоугольником-окном — теперь это капля, как
  в KriZygisk. *(Top-bar icon glyphs matched to KriZygisk — moon/sun/droplet/refresh — keeping
  KRINTEGRITY's own emerald accent; the glass theme is now a droplet, not a window.)*
- **Свайпы между вкладками + «Братство» открывается наружу.** Вкладки Обзор · Keybox · Движок ·
  Устройство теперь переключаются свайпом влево/вправо (как в AutoSystemBoost). Ссылки на профили
  в разделе «Братство авторов» открывают GitHub в системном браузере и возвращают назад на
  «Устройство» (а не на «Обзор»): WebUI больше не уходит со своей страницы, а если менеджер его
  перезагрузил на возврате — восстанавливает оставленную вкладку. *(Swipe left/right between the
  Overview · Keybox · Engine · Device tabs; a tap on a Brotherhood author opens GitHub in the system
  browser and returns you to the Device tab — not Overview — right where you left off.)*
- **Привязка keybox к устройству + сверка RootOfTrust.** Новый тумблер (Keybox → «Привязка keybox
  к устройству», ВКЛ по умолчанию) закрепляет один исправный keybox за устройством: его байты
  сохраняются в `backup/keybox.pinned.xml` (и восстанавливаются, если keybox потерян — сброс/AOSP),
  уже установленный исправный keybox закрепляется автоматически при первом запуске (без переустановки),
  а авто-выбор из каталога становится детерминированным
  (устойчивый per-device salt вместо случайного) — модуль больше не «перебирает» keybox от загрузки
  к загрузке, и это убирает заметную детекторам ротацию. Замена происходит ТОЛЬКО при реальном
  событии: отзыв Google, истечение сертификата/RKP или подкладка AOSP-заглушки; при
  оффлайне и статусе «не знаю» закреплённый keybox сохраняется (fail-safe). Карточка Keybox
  показывает статус привязки, а самотест получил проверку «RootOfTrust ↔ профиль»: сверяет
  boot-state / патч / boot-hash, которые модуль отдаёт движку, между собой (green+locked, патч
  system = vendor, `vbmeta.digest` = vb_hash) и честно помечает противоречие — ничего при этом
  не переписывая (verified_boot_state и device_locked остаются за движком). *(New Keybox toggle
  "Pin keybox to this device" (on by default) binds one healthy keybox to the device — its bytes are
  kept in `backup/keybox.pinned.xml` (and restored if the keybox is lost — reset/AOSP), an
  already-installed healthy keybox is adopted automatically on first run (no reinstall), and the
  catalog auto-pick becomes deterministic (a stable
  per-device salt, not random), so the module stops churning keyboxes across boots and removes a
  detectable rotation tell. It rotates ONLY on a real event — Google revocation, cert/RKP expiry
  or an AOSP-placeholder fallback — and keeps the pinned keybox when offline/unknown
  (fail-safe). The Keybox card shows the pin status, and the self-test gained a flag-only
  "RootOfTrust ↔ profile" check that compares the boot-state / patch / boot-hash the module feeds
  the engine against each other and flags a contradiction without rewriting anything.)*

### Движок / Engine
- **Единственный keystore-движок: KriKey, вендорен внутри модуля.** На разлоченном / Android 13+ RKP
  устройстве только он восстанавливает корректный RootOfTrust: keystore-демон ГЕНЕРИРУЕТ полную цепочку
  аттестации из keybox, а инжектор патчит keystore2 (TEE и StrongBox) с `device_boot_locked` /
  `verified_boot_state=Verified`. Это и даёт **MEETS_DEVICE / STRONG**. Движок работает из двух демонов
  (ptrace-инъекция в keystore2) — zygisk ему не нужен, поэтому KriPIF держит единственный zygisk-слот
  модуля под отпечаток. *(Single keystore engine KriKey, vendored inside the module; keystore2 TEE +
  StrongBox injection → DEVICE/STRONG on unlocked / RKP devices. KriPIF keeps the single zygisk slot for
  the fingerprint.)*
- **Конфиг аттестации генерируется на устройстве, не захардкожен.** `config.toml` пишется демоном из живого
  устройства — ни одно значение не выдумывается. *(Attestation config is generated on-device.)*
- **Освящение по выбору владельца.** Загрузка применяет boot-state props, но оставляет движок в покое —
  устройство на базовой аттестации, пока вы не проведёте ритуал «Освятить устройство» (или кнопку Action у
  карточки модуля). Ритуал поднимает демоны KriKey, патчит уровень безопасности, ставит keybox и запускает
  KriPIF; дальше каждый boot сам восстанавливает DEVICE/STRONG (флаг `.consecrated`). *(Consecration-gated
  pipeline; a persistent flag restores DEVICE/STRONG on every later boot.)*
- **🔁 Разовый железный фикс.** После самого первого освящения модуль показывает масонский тост и однократно
  перезагружается (~5 с), чтобы холодная загрузка закрепила инъекцию keystore2 с самого старта — только при
  первой установке, больше никогда. *(One-time reboot after the very first consecration locks the hardware
  fix in; first install only.)*

### Установка / Install
- **🧷 Автоочистка конфликтов при установке.** Удаляет конкурирующие keystore / TEE / Play‑Integrity модули —
  известные id **и** эвристика по id/имени, ловящая переименованные варианты — и чистит их чужие следы в
  `/data/adb`, **никогда** не трогая данные, которые KRINTEGRITY переиспользует (ваш keybox, отпечаток,
  движок). Вручную ничего удалять не нужно. *(On install, auto-purges competing keystore/TEE/PI modules —
  known ids + a name/id heuristic — and cleans their foreign traces, while never touching the data
  KRINTEGRITY reuses.)*
- Переустановка поверх существующего control-plane сохраняет keybox, списки целей и профиль устройства в
  `/data/adb`. *(In-place reinstall preserves your settings.)*
- **🔑 Презентабельный установщик.** Крупная ASCII-ключ-печать (бородка + ушко с замочной скважиной) и подпись
  KRILIKD FACTORY в шапке, а в конце — свиток «дальнейших шагов» с emoji (перезагрузка → WebUI → «Освятить
  устройство») и масонским девизом, на языке устройства (10 языков, английский как запасной). Язык теперь
  определяется надёжно: `getprop` вызывается и по абсолютному пути `/system/bin/getprop` и `/system_ext/bin/getprop`,
  а если в среде прошивки `getprop` вообще не работает (возвращает пусто и по абсолютному пути) — язык читается
  **напрямую из файла персистентных свойств** `/data/property/persistent_properties` (выбор `persist.sys.locale`
  самого пользователя), со страховкой: кривой разбор максимум даёт английский, но не ломается. Раньше из-за
  нерабочего `getprop` свиток молча выпадал в английский даже на русском устройстве (та же защита — в карточке
  модуля и Action-окне). *(Presentable installer: a large ASCII key-seal banner + a localized emoji next-steps
  scroll — 10 languages. Locale detection now also calls getprop by absolute path and, when the flashing shell has
  no working getprop at all, reads persist.sys.locale straight from /data/property/persistent_properties — guarded
  so a bad parse only falls back to English. Previously a broken getprop silently fell back to English on a RU
  device.)*

### Keybox
- Статус, валидность, проверки отзыва Google и RKP-истечения; автозамена нездорового keybox при ритуале.
- Живой репозиторий **TAKR** и список **свежих keybox** (пять самых свежих валидных, новые сверху).
- **⏱️ Свой интервал упреждающей проверки** — пресеты (1 / 6 / 12 / 24 / 48 ч) или любое значение в часах.
  *(Your own proactive-refresh interval: presets or a custom hour value.)*

### Отпечаток и патч / Fingerprint & patch
- Профиль устройства KriPIF (выбор Pixel или ежедневное обновление валидного отпечатка, по умолчанию выкл).
- **🩹 Отпечаток теперь применяется надёжно.** Монолитный PIF-стеш идёт без `module.prop`, из-за чего
  определение варианта срывалось и ритуал прерывался **до записи профиля** — DEVICE/STRONG были недостижимы.
  Теперь вариант берётся по инструментарию (Play Integrity Fork), и профиль действительно пишется. Если
  выбранный Pixel не имеет свежей Canary-сборки, применяется валидный случайный профиль (а не «пусто → всё
  красное»), а битый профиль с пустым MODEL отклоняется. Разовый разлогин Google откладывается, пока отпечаток
  реально не применён. *(Fingerprint now applies reliably: variant detected from tooling, graceful random
  fallback for an unavailable pinned Pixel, empty-MODEL profiles rejected, one-time Google sign-out deferred
  until a valid fingerprint exists.)*
- **🔒 Честный исход fallback'а.** Если резервный случайный профиль не удался (сеть есть, но autopif4 не выдал
  MODEL), шаг больше не пишет маркер «fallback применён» и не рапортует успех — он честно падает, как ветка
  «нет сети». Так разовая переаттестация Play не срабатывает на пустом отпечатке и не разлогинивает Google
  впустую. Имя-варианта PIF распознаётся и для голого `KriPIF`, а не только для пустого. *(Failed random
  fallback now fails honestly instead of writing a success marker; plain `KriPIF` module name also resolves to
  the Fork variant.)*
- Редактор флагов KriPIF вживую; `spoofProvider` защищён и держится **выкл**, чтобы движок владел keystore.
- Подмена уровня патча безопасности из WebUI (устройство / последний бюллетень Pixel / синтетика / своя
  дата; по умолчанию выкл — берётся реальный патч). Защищаемые приложения редактируются по каждому приложению.
- **♻️ Безопасное обновление Play/GMS** — чистит только кэш GMS/Play (никогда `pm clear`), аккаунты и часы
  Wear OS сохраняются.
- **🧹 Чистка следов без «дыр» в области свойств.** Нейтрализация чужих spoof/PixelProps/custom-ROM свойств
  идёт правкой значения на месте, а не `resetprop --delete`: удаление оставляло «пустой лист» (tombstone) в
  области `u:object_r:system_prop:s0`, который детекторы ловят как жёсткую подпись resetprop (Duck Detector
  «Custom ROM» и «System Properties», Honeypot `prop_area_integrity`). Теперь узел trie остаётся целым —
  дыр-следов нет, а spoof всё равно обнулён. *(ROM/spoof-prop cleanup now patches values in place instead of
  `resetprop --delete`, so no empty leaf / tombstone is left in the system_prop area for detectors to flag.)*
- **🧩 Дыры закрыты и на уровне boot-очистки (корень проблемы).** Чистка boot-error свойств
  (`ro.boot.verifiedbooterror`, `ro.boot.verifyerrorpart`, `crashrecovery.rescue_boot_count` в `lib/props.sh`)
  выполняется на **каждой** загрузке, поэтому `resetprop --delete` там заново открывал те же 2 дыры даже после
  ритуала и перезагрузки. Теперь — нейтрализация значения на месте и только если свойство реально есть (чистое
  устройство не получает лишней пустой записи). *(Root cause: the every-boot boot-error prop cleanup used
  `--delete` and re-opened the same tombstones each boot; now neutralised in place, guarded by existence.)*
- **🎯 Истинный источник 2 дыр найден по логу движка и закрыт (keymint ↔ KRINTEGRITY).** Движок keymint
  владеет приватным файлом `/data/misc/keystore/omk/data/security_patch_defaults.toml`: записывает туда
  исходные значения security-patch и читает их обратно, чтобы вернуть свойства **на месте** после аттестации.
  KRINTEGRITY же писал в **тот же путь** свой штамп со схемой `[trust]` (гейт `omk_early`), и keymint падал на
  разборе TOML (`unknown field \`trust\``) → не знал исходных значений → **восстанавливал удалением** → ровно
  2 «пустых листа» `@0x560`, `@0xeec` (Duck «Custom ROM»/«System Properties», Honeypot `prop_area_integrity`
  `del_leaf=2 / empty=2`). Штамп KRINTEGRITY перенесён на собственный файл `krintegrity_patch_stamp.toml`,
  `security_patch_defaults.toml` целиком отдан движку, а установщик чистит устаревший `[trust]`-файл. *(Real
  root cause, confirmed by the engine's own log: keymint owns security_patch_defaults.toml for its in-place
  patch restore; KRINTEGRITY wrote a [trust] stamp to that same path, keymint failed to parse it and restored
  by DELETING the two patch props → two holes. The stamp now has its own file; the defaults file is handed back
  to the engine; the installer clears the stale [trust] file.)*
- **🛡️ Профилактика: `omk_early` больше никогда не удаляет/пересоздаёт свойство.** `_oe_resetprop_set` теперь
  строго in-place `-n`, без отката на дефолтный режим resetprop, с пропуском записи если значение уже верное.
  *(Hardening: omk_early is now strictly in-place `-n` with a skip-if-equal guard, so the early replay can
  never leave a tombstone.)*

### WebUI (масонский / masonic)
- Вкладки **Обзор · Keybox · Движок · Устройство**; тёмный AMOLED, светлый и Liquid Glass; **RU / EN**.
- **📐 Обзор помещается на один экран без скролла при любом DPI и размере экрана.** *(Overview fits on one
  screen with no scroll at any DPI / screen size.)*
- **⚡ Вкладка «Движок» открывается быстрее** (отрисовка вне экрана откладывается, загрузки движка — после
  первого кадра). *(Engine tab opens faster.)*
- На вкладке «Устройство» порядок: Устройство → **Братство авторов** → Диагностика; имя **KRILIKD** в
  Братстве кликабельно и ведёт на личный GitHub-профиль. *(KRILIKD in the credits links to the GitHub profile.)*
- Ритуал «Освятить устройство» играет масонскую анимацию освящения с пятиступенчатым прогрессом.
- **📜 Презентабельный «свиток обряда» в окне Action.** Текстовый вывод ритуала (нативное окно «Действие»
  рут-менеджера) оформлен как масонский свиток KRILIKD FACTORY: шапка с ключом-печатью, секции с emoji
  (🕯 движок, 🔑 keybox, 🧬 отпечаток, ♻️ сервисы Google, 🏛 Google Play), честный статус STRONG и подвод
  «Печать наложена», а шум от перезапусков/версий свёрнут. Текст — на языке устройства (10 языков, английский
  как запасной). *(The rite's Action-window output is rendered as a masonic KRILIKD FACTORY scroll — emoji
  sections, an honest STRONG line, collapsed noise — localized to the device language.)*
- **🔎 Честный вердикт «Обзора».** Пока устройство не освящено, баннер показывает «ОЖИДАЕТ ОСВЯЩЕНИЯ», а девиз
  скрыт — никакой «полной целостности» до запуска движка. Плитка **BASIC** при этом отражает реальность
  (базовая целостность держится на boot-props ещё до ритуала), а **DEVICE/STRONG** остаются нейтральными до
  освящения. Предупреждения о keybox (срок действия, отзыв, AOSP) на «Обзоре» появляются только после
  освящения — до ритуала движок keybox ещё не задействует. После освящения вердикт отражает реальное
  состояние. *(Overview verdict honours the consecration gate: "awaiting consecration" with the BASIC pill
  honest from boot while DEVICE/STRONG stay neutral, and keybox health warnings held back until the rite
  brings the engine up.)*
- **🩺 Самодиагностика** в один тап — read-only проверка всего стека с копируемым отчётом (серийники маскируются).

### Карточка модуля / Module card
- **🌐 Адаптивная карточка статуса:** масонский статус пишется на языке устройства (10 языков: RU, EN, UK,
  DE, ES, FR, PT, IT, TR, ZH; английский как запасной) — настраивать ничего не нужно. *(Adaptive module-card
  status in the device language, English fallback.)*
- Карточка отражает реальное состояние целостности сама — при загрузке и после любого изменения; показывает
  `🏅 STRONG-ready`, когда keybox strong-способен (готовность, не утверждение, что STRONG уже пройден).
- Аккуратные переносы: каждый статусный emoji привязан к своему слову неразрывным пробелом, поэтому значок и
  текст не разрываются на разные строки. *(Status emoji bound to their words so they never wrap apart.)*

### Совместимость / Compatibility
- Root-менеджеры: **KernelSU** и форки, **APatch/FolkPatch**, **Magisk**. Вендоренный движок — **arm64‑v8a**.

### Документация / Docs
- README на **английском и русском** с простыми инструкциями по установке и использованию.

### Атрибуция / Credits
- Построено на открытом коде (KriKey ← CustomMyKeymint; KriPIF ← PlayIntegrityFork; control plane ← Specter).
  Полная атрибуция — в [CREDITS.md](CREDITS.md), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), [NOTICE](NOTICE)
  и [`LICENSES/`](LICENSES/). Собственный код — **GPL‑3.0**.

### Проверено / Verified on
- OnePlus (ColorOS), Android 17, GKI android16‑6.12, KernelSU‑Next 3.4.2, SUSFS v2.4.0 + KriSUSFS:
  Play Integrity **MEETS_STRONG_INTEGRITY**; самый жёсткий нативный детектор (`com.scdetector.app`) — **PASS**
  с активным движком; удаление KRINTEGRITY переводит его в Risk 100/100.
