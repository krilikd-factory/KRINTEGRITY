# KRINTEGRITY — Changelog

## V8 — глубинная read-only диагностика / deeper read-only diagnostics

### Keybox
- **Умный выбор keybox при автозамене (по умолчанию включён, переключатель на вкладке Keybox).**
  Раньше автозамена брала первый рабочий keybox из каталога. Теперь она скачивает несколько
  кандидатов и ставит лучший по подписанным RKP-данным: `green` verified boot (+4), марка донора
  совпадает с устройством (+2), раздельные цепочки TEE и StrongBox (+1). Идеальный (7 из 7)
  ставится сразу, иначе — лучший из просмотренных. Число скачиваний ограничено
  (`KEYBOX_SMART_SCAN`, по умолчанию 6), порядок детерминированный, так что устройство не мечется
  между keybox. Ручной выбор, привязка и импорт из TAKR не меняются. Сгенерировать keybox через
  RKP модуль по-прежнему не может и не выдумывает — закрытый ключ не покидает TEE.

### Диагностика
- **«Проверить всё» теперь показывает requested/active/pending/running состояние движка.**
  Отложенный выбор не принимается за второй запущенный backend, а неизвестная живость процесса
  не превращается в успешную проверку.
- Добавлены сигналы, которые раньше уже собирал `keybox_info.sh`, но не попадали в самопроверку:
  подписанное RKP `vb_state`, соответствие марки донора производителю и разделение промежуточных
  сертификатов TEE/StrongBox. `orange`, чужая марка и общий intermediate без подтверждённого
  mitigation получают явные рекомендации. Действующие independent SB-keybox и owner-enabled
  StrongBox mask учитываются отдельно; применение маски после перезагрузки проверяется своей строкой.
- **Локальный baseline стабильности keybox** сравнивает активный файл между запусками и хранит
  только fingerprint в diagnostic cache. Первый запуск создаёт baseline, повторный подтверждает
  неизменность и pin, ротация файла помечается сбоем. Fingerprint в WebUI и копируемый отчёт не
  попадает. Это не воспроизведение app-scoped persistent sentinel probe.
- SOTER-проверка различает наличие общего OMK payload/process и недоказуемое из shell здоровье
  ASK/vendor TA. HMA-проверка видит оба известных расположения конфига — service-каталог и
  app-private `files/config.json` — но не выдаёт наличие файла за межAPI-скрытие:
  PackageManager/PackageInstaller consistency требует app-scoped отчёта. Списки пакетов не
  экспортируются, ASK не сбрасывается и не подделывается.
- **Строка «Маска StrongBox» больше не зелёная, если маска выключена, а признака StrongBox в
  PackageManager нет.** Прошивка его объявляет — предупреждение и имя XML-файла, который его скрывает,
  если такой найден. На телефоне без StrongBox строка получает серую отметку «не применимо»
  и в счёт не входит.
- Копируемая диагностика включает requested/active/pending/running и доступные RKP/SB override
  сведения. Для новых строк добавлены RU/EN-подписи; остальные языки используют прежний fallback.

### Интерфейс
- **Отдельный SB-keybox выбирается в обзоре папок телефона**, путь больше не вводится вручную. Видны
  папки и XML-файлы, файлы с keybox внутри отмечены. Список читает `features/file_browse.sh`, он
  ничего не записывает; проверка при импорте прежняя.
- Убраны пять золотистых пояснений: под движком аттестации, под выбором движка, у Play/GMS, у патча
  безопасности и у интервала проверки keybox. Предупреждение о перезагрузке после смены движка осталось.
- Три повторяющиеся строки «Движок аттестации / Движок» скрыты на Обзоре, в селекторе движка и
  на вкладке Устройства. Существующие HTML-ID сохранены, поэтому логика рендера не менялась.
  Основной селектор KriKey/CMK ↔ TEESimulator-RS и его текущее/pending состояние остаются видимыми.

### Стек KRILIKD FACTORY
- На вкладке «Устройство» появилась карточка «KRILIKD FACTORY»: какие части стека установлены, их версии,
  состояние и конфликты. Те же данные входят в копируемую диагностику. Соседние модули не обязательны.
- Сводка устройства видит KriZygisk под его собственным id; раньше она искала только `zygisksu` и
  любую найденную там реализацию называла Zygisk Next.

### Надёжность
- **Данные Pixel для KriPIF качаются с проверкой сертификата сервера.** Раньше проверка была выключена во всех
  восьми запросах, и подменённый ответ был бы принят. Если curl отказал, повтора без проверки нет. Без проверки
  качает только телефон, где curl отсутствует, и об этом пишется предупреждение.
- **Упавший движок перезапускается не больше пяти раз подряд.** Раньше планировщик поднимал его каждые 15 минут
  без конца. После пятой неудачи карточка честно говорит, что движок не держится. Счёт начинается заново
  после перезагрузки, обряда или успешной работы.
- **Установщик сверяет файлы модуля со списком SHA-256 из ZIP** до первых изменений на телефоне. Повреждённый
  архив не ставится, испорченные файлы названы. Это защита от битой загрузки, а не подпись.
- **«Сверить с Google» понимает второй чекер, SPIC.** Он спрашивается, если Play Integrity API Checker не
  установлен или не дал ответа, например исчерпал свой лимит запросов.
- «Проверить всё» показывает, умеет ли `resetprop` менеджера убирать следы изменённых свойств
  (в Magisk с 31.0). Раньше это было видно только в журнале.

### Проверки
- `tests/selftest_advanced.sh` покрывает green/orange/unknown RKP, match/mismatch марки,
  shared/distinct intermediates, valid/invalid SB override, mask, baseline/unchanged/changed keybox,
  pending/stopped/unknown engine, SOTER/HMA unknown-состояния и отсутствие synthetic serial,
  package token и fingerprint в JSON. Матрица запускается под sh/dash/mksh/BusyBox ash.

### English
- Pixel data for KriPIF is downloaded with the server certificate checked; there is no retry without the check.
  Only a phone without curl downloads unchecked, with a warning.
- A dead engine is restarted at most five times in a row, then the card says so. A reboot, the rite or a working
  engine starts the count again.
- The installer compares the module files with a SHA-256 list from the ZIP before it changes anything. This
  catches a damaged download; it is not a signature.
- Ask Google also understands SPIC, used when Play Integrity API Checker is missing or gives no answer. Run all
  checks shows whether resetprop can clean up property traces (Magisk 31.0 or newer).
- The dedicated SB keybox is picked in a folder browser instead of typing its path; XML files that hold
  a keybox are marked. Five golden explanatory notes are gone from the WebUI.
- Run all checks now exposes requested/active/pending/running engine state, signed RKP boot/brand
  metadata, TEE–StrongBox intermediate separation, valid SB override/mask mitigations, and a local
  keybox-stability baseline. Shell-invisible ASK/TA and cross-API HMA results remain unknown.
- Duplicate engine labels are hidden without removing their HTML IDs. The copied report contains
  explicit engine and RKP details; no package list or keybox fingerprint is exported.
- The Device tab shows the KRILIKD FACTORY stack: installed parts, versions, states and conflicts. The
  setup summary finds KriZygisk by its own id and no longer calls every `zygisksu` module Zygisk Next.

### Что сознательно не реализовано / не утверждается
- Подписанные RKP/DER-сертификаты и поле `O=TEE` не редактируются: это сломало бы подпись издателя.
  Подходящий green/matching donor выбирается вместо текстовой правки сертификата.
- Не заявляется автоматическое исправление Duck/Honeypot, восстановление SOTER ASK/TA, чистый
  HMA verdict или app-scoped sentinel результат. Host fixtures не являются физической проверкой
  OnePlus/ColorOS WebView; установка, перезагрузка и device-тесты в этом изменении не выполнялись.

## V7 — два KeyMint-движка, строго один активный / two KeyMint engines, exactly one active

### Движки
- **KriKey/CMK остаётся основным движком.** `auto` и `omk` выбирают прежний CMK v1.4.6;
  обновление существующей установки не меняет движок само.
- **TEESimulator-RS v6.1.0-321 добавлен как явная альтернатива.** На вкладке «Движок»
  выбирается `tee`; применение происходит после полной перезагрузки. До неё WebUI,
  keybox, таргеты и патч продолжают работать с текущим backend’ом.
- **Singleton на уровне жизненного цикла.** CMK запускает свои два демона ранним этапом;
  TEESimulator-RS использует отдельный `supervisor → daemon → app_process` после
  `boot_completed`. Повторный Action/scheduler не создаёт второй supervisor. Если мягкая
  перезагрузка сохранила прежний процесс, выбор откладывается до полной перезагрузки.
- **Данные не затираются.** При первом переходе недостающие keybox и target-list
  переносятся между OMK TOML/scoop и TEESimulator txt/target.txt. Существующие
  backend-файлы, режимы `!`/`?`, ручной импорт и pin не перезаписываются.
- Статус процесса и WebUI различают **текущий** и **ожидающий перезагрузки** движки.
  OMK trust/patch early-replay выполняется только для CMK; у TEESimulator свой txt-контракт.

### Совместимость и атрибуция
- Единый OMK Zygisk payload сохраняется для PIF, Soter/EngineerMode и связанных функций
  при любом KeyMint-backend. Поэтому выбор TEESimulator-RS **не обещает** исчезновения
  надписи «OMK или аналогичный модуль».
- Встроены только engine-файлы TEESimulator-RS: демонстрационный upstream keybox,
  стандартный target-list и debug-диагностика не копируются. Добавлены GPL-3.0,
  upstream NOTICE, атрибуция AlwaysStrong/Enginex0/JingMatrix и corresponding-source patch.
- `tests/multi_engine.sh` проверяет default, отложенный выбор, миграцию без перезаписи,
  soft-reboot singleton, поздний запуск и engine-neutral статус.

### English
- **KriKey/CMK remains the default.** TEESimulator-RS v6.1.0-321 is an explicit alternative
  applied after a full reboot, with separate late startup and runtime state.
- Exactly one KeyMint backend is active. A soft reboot keeps a live previous engine rather
  than starting its replacement alongside it.
- Missing keybox/target files are migrated between TOML and txt contracts; existing files,
  per-app modes and pins are preserved.
- The shared OMK Zygisk payload remains required for PIF and related features, so removal
  of an OMK-family detector label is not claimed. Physical OnePlus/ColorOS validation was
  not performed.

## V6 — настоящие марки у keybox и точная проверка / real phone brands and a check that keeps its data

### Keybox
- **Логотип марки у каждого keybox в списке.** Модуль берёт из открытого каталога производителя, который
  записан внутри keybox, и показывает его знак в цветах модуля: Xiaomi, OnePlus, Google, Samsung и другие. Ответ запоминается.
  Если каталог производителя не назвал, остаётся ключ.
- **«Проверить» больше не стирает данные.** После нажатия пропадали срок действия и строка «RKP-донор»:
  оболочка Android иначе разбирала строки, чем та, что работает при загрузке.
- **Отзыв keybox виден и при проверке из приложения:** по той же причине он мог остаться незамеченным.
- **Без сети** проверка пользуется последним скачанным каталогом и списком отзыва: источник, версия и
  состояние keybox не сбрасываются.
- Знак марки есть и у установленного keybox, в строке «RKP-донор».

### Движок
- **Инженерное меню не падает.** Мост движка мог принять за код ART копию `libart.so`, открытую только для
  чтения, и приложение `engineermode` закрывалось с ошибкой памяти. Теперь учитывается только настоящая
  загруженная библиотека.

### English
- **A brand logo next to every keybox in the list.** The maker is recorded inside the keybox and shown by the
  open catalog; the module reads it once and remembers it. The marks use the module's own colours. If the catalog names none, the key stays.
- **"Check" no longer wipes data.** The expiry date and the "RKP donor" row disappeared after a tap: Android's
  shell parsed these strings differently from the one used at boot.
- **A revoked keybox is noticed when checked from the app too:** the same fault could hide it.
- **Without a network** the check uses the last downloaded catalog and revocation list.
- The installed keybox shows its brand as well, in the "RKP donor" row.
- **The engineer app no longer crashes.** The engine bridge could take a read-only shared copy of `libart.so`
  for ART itself, and `engineermode` died with a memory error. Only the loaded library counts now.

## V5 — кнопка «Google» сама нажимает Check / the Google button presses Check by itself

### Кнопка «Google»
- **Check нажимается сам.** Checker уводит менеджер в фон, а Android замораживает фоновые
  приложения вместе с запущенными из них скриптами: приложение открывалось, до нажатия не доходило.
  Проверка теперь выходит из группы процессов менеджера.
- **Без зависаний:** у внешних команд есть предел времени. Медленное открытие Checker больше не
  обрывает проверку.
- **Кнопка находится разными способами:** дерево View приложения, uiautomator, известное расположение
  (только если на экране видны три значка). Отклонённое системой нажатие повторяется под root.
- **Жёлтый знак вопроса** не читается как «Fail».

### Интерфейс
- После проверки видно каждую галочку: BASIC, DEVICE, STRONG.
- При ошибке названа причина: лимит Google, нет сети, экран заблокирован, нет ответа.
- Ход проверки виден на главной карточке и не теряется, если менеджер перезагрузил страницу.
- **Понятный статус:** «ЗАЩИТА РАБОТАЕТ» — keybox, движок и отпечаток действуют; «STRONG РАБОТАЕТ» —
  три галочки подтвердил Google. Раньше писалось «STRONG ГОТОВ» и «ПОЛНАЯ ЦЕЛОСТНОСТЬ».
- Длинные сообщения дольше остаются на экране.
- **Значок марки у keybox в списке.** Каталог не сообщает, с какого телефона keybox; производитель
  записан внутри и читается после установки. Модуль запоминает его и дальше показывает логотип
  слева, у остальных нейтральный ключ. Рядом со сроком виден остаток дней.

### Прочее
- Переключатели PIF не зависают, когда блокировку нельзя создать (например, диск заполнен).
- `scripts/make-check-script.sh` собирает отдельный скрипт проверки для запуска без модуля.

### English
- The Google button presses Check by itself: the check leaves the manager's process group, which
  Android freezes in the background; every outside command has a time limit; the button is found
  through the View tree, uiautomator or the known layout; a refused tap is repeated as root.
- The page shows each mark, names the reason of a failure, and keeps the progress after a reload.
- The keybox list shows the maker of every keybox you have installed and the days left.
- PIF switches no longer hang when their lock cannot be created.

## V4 — данные Google не сбрасываются, карточка показывает правду / Google data is kept, the card tells the truth

### Данные Google
- **Автоматического сброса больше нет.** Раньше первый обряд выполнял
  `pm clear com.google.android.gms`: выход из аккаунтов, карты Wallet и сопряжение
  часов терялись без предупреждения. Шаг и его переключатель удалены; сохранённое
  раньше значение ни на что не влияет.
- **Обряд чистит только кэш** GMS и Play Store. Данные Play Store очищаются, лишь если
  Google сам ответил, что аттестация неполная с текущими keybox и отпечатком.
- **Сброс вручную:** Движок → «Сбросить данные Play services» (`features/gms_reset.sh`).
  Предупреждает о последствиях, отказывает при подтверждённых трёх галочках и просит
  сначала устранить местную причину, если она известна.

### Главная карточка
- **Живая проверка** (`features/live_status.sh`, `lib/integrity.sh`): процессы движка,
  внедрение в keystore2, keybox, список отзыва, отпечаток. При открытии, при возврате,
  раз в минуту на экране и раз в 15 минут планировщиком. Остановленный движок
  планировщик запускает снова.
- **«STRONG ГОТОВ» и «ПОЛНАЯ ЦЕЛОСТНОСТЬ» разделены.** Второе появляется только после
  ответа Google. Ответ действует 12 часов и только для тех же keybox, отпечатка и патча.
- **Кнопка «Google»** (`features/google_check.sh`) получает настоящий вердикт через
  приложение Play Integrity API Checker. Если ответ не прочитан, вердикт не выдумывается.
- Карточка называет причину: движок остановлен, keybox отозван, приостановлен или истёк,
  нет отпечатка, Google не дал STRONG. Карточка модуля в менеджере следует тому же.
- Содержимое главной страницы больше не обрезается на невысоких экранах.

### Анимация
- Обряд раскрывает на весь экран ложу: шахматный пол, колонны B и J, кольцо с девизами,
  пирамида, наугольник и циркуль, всевидящее око, пять степеней и печать в конце.
  Движутся целые слои (transform и opacity), сцену можно свернуть.

### Проверки
- `tests/live_status.sh`: все состояния карточки, срок и привязка вердикта Google, запуск
  остановленного движка, отсутствие автоматического сброса данных Google.

### English
- Play services data is never cleared automatically any more; the rite clears caches only.
  A manual reset with a clear warning is in the Engine tab.
- The main card measures the state live and separates “STRONG READY” (local) from
  “FULL INTEGRITY” (confirmed by Google through Play Integrity API Checker).
- The rite opens a full-screen Masonic lodge scene.

## V3 — маска StrongBox без побочки на цвета / StrongBox mask without the colour side effect

> В V2 включённая маска StrongBox меняла цветопередачу экрана на ColorOS/OxygenOS.
> Владелец подтвердил: побочка появляется именно с этим переключателем. В V3 маска
> работает другим путём и system_server больше не трогает.

### Маска StrongBox
- **Причина.** В V2 Zygisk-помощник в момент специализации system_server вызывал
  `SystemConfig.getInstance()` (до `SystemServer.main`) и удалял
  `android.hardware.strongbox_keystore` прямо из уже созданной Map. Singleton строился
  раньше фреймворка, и на ColorOS/OxygenOS вместе с этим менялись оттенки экрана.
- **Новый путь для PackageManager.** При включённой маске модуль кладёт штатную
  запись Android `<unavailable-feature name="android.hardware.strongbox_keystore"/>`
  в `system/etc/permissions/krintegrity-strongbox-mask.xml`. SystemConfig сам
  применяет её после чтения всех permissions XML, в своё обычное время
  (`mUnavailableFeatures` → `removeFeature` в AOSP `SystemConfig.java`). При
  выключенной маске каталог `system/` модуля удаляется, и монтировать нечего.
- **Zygisk payload больше не трогает system_server.** В `zygisk/arm64-v8a.so` два
  встроенных сравнения ключа `[main].mask_strongbox_feature` (файловые смещения
  `0x33004` и `0x33068`, `cset w20, eq` → `mov w20, wzr`) больше не срабатывают, и
  DEX-помощник не запускается. OMK keymint по-прежнему читает это поле для
  Keystore (TEE-only). SHA-256 payload: было
  `5631cd5af6f4b83a0b917b719219bafc33dd32e860ff37aee8b290d2f0e889c0`, стало
  `a63eb5468744a4e42f047a38b58f17ebc5258b3e89297a3879074a4bf6cb90dc`.
- **Применяется до zygote.** `features/omk_early.sh` на каждой загрузке приводит
  обе половины к переключателю до монтирования модулей и старта zygote, поэтому
  изменение в WebUI срабатывает после обычной перезагрузки.
- **Значение V2 сбрасывается один раз** (метка `/data/adb/krintegrity/.sbmask_v3_off`);
  по умолчанию маска выключена, включённая владельцем остаётся включённой.

### Самопроверка и WebUI
- Проверка **«Маска StrongBox»** сверяет переключатель, `config.toml`, XML и живой
  `pm list features`; расхождение до перезагрузки показывается как warn.
- Раздел «Уровень StrongBox» без длинных пояснений: короткая подпись
  «PackageManager + Keystore · после перезагрузки».

### Проверки
- `tests/omk_runtime.sh`: одноразовый сброс, синхронизация обеих половин, отсутствие
  `system/` при выключенной маске, байты патча в payload.

### English
- The StrongBox mask no longer touches system_server. V2's Zygisk DEX helper built
  `SystemConfig` at specialization, ahead of the framework, and changed the screen
  colour rendering on ColorOS/OxygenOS; the owner confirmed the switch as the trigger.
- PackageManager now drops the feature through Android's own
  `<unavailable-feature>` entry in the module's `system/etc/permissions`, applied
  by SystemConfig at its normal time; with the mask off the module's `system/` tree
  is removed.
- The bundled payload's two inlined `[main].mask_strongbox_feature` matches
  (file offsets `0x33004`, `0x33068`) are disabled; OMK keymint still reads the
  field for the Keystore half (TEE-only).
- Both halves follow the WebUI switch before zygote on every boot; V2's seeded value
  is reset once; the long StrongBox notes are gone from the WebUI.

## V2 — Android 17, StrongBox и стабильный OMK / Android 17, StrongBox and OMK reliability

> Публичный V2 объединяет бережную HMA-настройку, полевые исправления OMK и новую
> StrongBox-архитектуру. Внутренние тестовые обозначения V3–V3.3 больше не
> используются как отдельные релизы.

### StrongBox
- **PackageManager mask без ART hooks.** Единый Zygisk payload загружает
  in-memory DEX и удаляет `android.hardware.strongbox_keystore` напрямую из
  singleton-Map `SystemConfig.getAvailableFeatures()` до передачи той же Map в
  PackageManagerService. На этом пути LSPlant, Dobby, разбор `libart.so` и
  перехват Java-методов не вызываются — включая Android 17/API 37. При ошибке
  reflection или загрузки класса исходный список функций сохраняется.
- **Две согласованные поверхности вместо одной.** `[main].mask_strongbox_feature`
  по-прежнему отключает StrongBox security level в OMK Keystore, а PackageManager
  больше не объявляет соответствующий feature. Переключатель владельца и его
  сохранённое значение не перезаписываются. VINTF XML и vendor ServiceManager
  сознательно не изменяются: полное согласование всех четырёх поверхностей Duck и
  полное отсутствие StrongBox findings не обещаются.
- **Настоящий отдельный SB-keybox.** WebUI умеет импортировать и удалять
  `/data/misc/keystore/omk/keybox_strongbox.xml` независимо от основного
  `/data/misc/keystore/omk/keybox.xml`. Нативный импорт проверяет приватный ключ,
  StrongBox-метаданные листа и связанную подписями цепочку минимум из листа и
  издателя; TEE-цепочка, сломанная цепочка и одиночный self-signed сертификат
  отклоняются до атомарной записи. Прежний override, TEE-keybox, pin и catalog
  state при ошибке не меняются. SB-keybox не генерируется и не подделывается.
- **Отдельная телеметрия.** Карточка Engine показывает наличие, уровень,
  validity, expiry и размер SB override. Factory `O=StrongBox`/legacy title и RKP
  распознаются независимо; срок TEE не присваивается StrongBox. Cache freshness
  учитывает создание, замену и удаление override. Для использования отдельной
  идентичности маску нужно отключить и перезагрузить устройство.

### OMK, Keystore2 и Android 17
- **Rust Keystore2 fixes.** Finalized/отсутствующий operation получает
  `INVALID_OPERATION_HANDLE` с AOSP-контекстом
  `KeystoreOperation::with_locked_operation`; `importWrappedKey` использует
  стандартный `KeyDescriptor` без внутренних диагностических полей. Это
  исправления движка, а не новые TOML-обходы.
- **Восстановление после повреждённого config.** Writer целиком заменяет
  многострочные TA delay arrays и узко убирает только известные bare-integer
  хвосты прежней ошибки. Миграция выполняется из `post-fs-data` и перед
  освящением, проверяется read-back и идемпотентность; `[crypto]`, keybox и
  владельческие настройки не пересоздаются. TA delays мигрируются в `[0, 0]`.
- **Загрузка bundled engine восстановлена.** Installer и daemon применяют
  `u:object_r:system_file:s0` и к `keymint`, и к `inject`. Daemon, injector и
  management-команды выбирают binaries текущего модуля; `/data/adb/omk` остаётся
  только legacy fallback, поэтому старый hot-update не перекрывает исправления.
- **Source-verified VBMeta public-key digest.** Для Android 17 используется
  существующий bootloader digest либо SHA-256 публичного ключа активного
  top-level vbmeta. Принимаются только 64 hex-символа; `vb_hash`, donor key и
  random/persisted fallback не подставляются. Непроверенное значение остаётся
  `unknown`/незаполненным.
- **Единый OMK Zygisk.** Один payload обслуживает PIF, Soter, EngineerMode и
  StrongBox mask. Профиль импортируется через `--webui-import-pif-fingerprint` с
  hash/read-back guard; `spoofVendingFinger` переносится в `spoofVendingBuild`.
  Неподдерживаемые signature/Vending-SDK контролы удалены из WebUI без
  собственного JSON converter и без очистки данных GMS. Устаревшая дублирующая
  копия Engineer bridge удалена из backend-каталога: остаётся один рабочий binary
  в `libs/arm64-v8a/`.

- **Флаги PIF без потерянных обновлений.** `features/pif_flags.sh` берёт
  блокировку поколениями через link(2): одновременные писатели (WebUI, daemon)
  выстраиваются в очередь, поколение мёртвого или убитого владельца не держит
  следующий запуск, живой владелец не вытесняется. `flock` больше не нужен,
  проверено под dash, mksh и uutils.

### HMA-OSS, keybox и WebUI
- **Бережный scope.** `hma_scope_mode=detectors` нацеливает автонастройку на
  detector presets и `$SPECTER_DIR/hma_targets.txt`, а не на все пользовательские
  приложения. Существующий scope сохраняется; опциональная чистка legacy-одеяла
  выключена по умолчанию. No-op не перезаписывает живой конфиг, backup называется
  `config.json.krintegrity.bak`, а чтение после записи проверяет scope, presets и
  blacklist mode Duck. KriSUSFS использует того же единственного HMA owner.
- **RKP-интроспекция.** WebUI показывает brand/vb_state донора, per-chain
  TEE/StrongBox отчёт и shared-intermediate anomaly. Google-signed extension не
  изменяется; при отсутствии данных отображается `unknown`.
- **Установочные исправления.** `omkdata` нормализуется в symlink без удаления
  legacy-директории; немецкая кавычка больше не ломает installer. Обновление
  сохраняет keybox, профиль и настройки. Проверки StrongBox, TOML, HMA, PIF,
  digest и binary selection добавлены в headless CI.

### Проверка выпуска
- ARM64 `keymint`, unified Zygisk и Engineer bridge собраны из исходников;
  форматирование, Clippy `-D warnings`, compile-test gate, shell/JS/JSON checks,
  headless regressions и ZIP integrity проходят в release workflow. Новый V2
  StrongBox-путь требует перезагрузки и отдельной проверки на устройстве; VINTF,
  ServiceManager, неисправный eSE и получение genuine SB-keybox этим выпуском не
  «исправляются».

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
