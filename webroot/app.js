/* KRINTEGRITY WebUI — control logic
 * Talks to the on-device scripts through the root-manager bridge (kernelsu.js).
 * Reads the combined webroot/json/state.json snapshot, drives the integrity
 * pipeline and keystore/engine/keybox/KriPIF features, writes config via cfg.sh. */
(function () {
  "use strict";

  var exec = window.__ksu_exec || function () {
    return Promise.resolve({ code: 127, stdout: "", stderr: "no bridge" });
  };

  var MOD = "/data/adb/modules/krintegrity";
  var DATA = "/data/adb/krintegrity";
  var CFG_SH = MOD + "/webroot/common/cfg.sh";
  var JSON_DIR = MOD + "/webroot/json";

  var S = { info: null, keybox: null, keystore: null, modules: null, config: {}, setup: null };
  var BRIDGE_OK = true;

  var $ = function (id) { return document.getElementById(id); };
  var $$ = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };

  /* ------------------------------------------------------------------ i18n */
  var LANGS = [
    { code: "ru", label: "Русский" },
    { code: "en", label: "English" },
    { code: "uk", label: "Українська" },
    { code: "de", label: "Deutsch" },
    { code: "es", label: "Español" },
    { code: "fr", label: "Français" },
    { code: "it", label: "Italiano" },
    { code: "pt", label: "Português" },
    { code: "tr", label: "Türkçe" },
    { code: "id", label: "Indonesia" },
    { code: "vi", label: "Tiếng Việt" },
    { code: "ja", label: "日本語" },
    { code: "ko", label: "한국어" },
    { code: "zh-Hans", label: "简体中文" },
    { code: "zh-Hant", label: "繁體中文" }
  ];
  var I18N = {
    ru: {
      brand_sub: "Ложа аттестации",
      tab_overview: "Обзор", tab_keybox: "Keybox", tab_engine: "Движок", tab_device: "Устройство",
      rite: "Освятить устройство",
      rite_sub: "Полный ритуал целостности: таргеты · keybox · отпечаток · патч",
      rite_running: "Проводим ритуал…",
      rite_done: "Ритуал завершён — целостность восстановлена",
      rite_bg: "Ритуал продолжается в фоне — обновите через минуту",
      rite_stages: ["Освящение: таргеты…", "Освящение: keybox…", "Освящение: отпечаток…", "Освящение: патч…", "Освящение: сверка…"],
      v_ready: "ЗАЩИТА РАБОТАЕТ", v_wait: "ДВИЖОК ЗАПУСКАЕТСЯ", v_google_fail: "GOOGLE НЕ ДАЛ STRONG", v_google_none: "GOOGLE ОТКЛОНИЛ",
      d_confirmed: "Google подтвердил три галочки", d_ready: "Keybox, движок и отпечаток работают. Нажмите «Google», чтобы подтвердить STRONG",
      d_wait: "Движок подключается к keystore, проверю снова через несколько секунд",
      r_engine_down: "Движок аттестации остановлен: DEVICE и STRONG сейчас не проходят. Нажмите «Освятить устройство»",
      r_engine_unstable: "Движок аттестации не держится: 5 запусков подряд не помогли, до перезагрузки новых не будет. Нажмите «Освятить устройство» или перезагрузите телефон",
      r_no_keybox: "Keybox не установлен: DEVICE и STRONG не пройдут", r_revoked: "Google отозвал keybox: нужен другой",
      r_suspended: "Google приостановил keybox: нужен другой", r_expired: "Срок keybox истёк: нужен другой",
      r_aosp: "Стоит программный keybox AOSP: только BASIC", r_keybox_bad: "Сертификат keybox не распознан",
      r_no_pif: "Нет отпечатка устройства: примените профиль во вкладке «Движок»",
      r_google_no_strong: "DEVICE проходит, STRONG нет. Попробуйте другой keybox", r_google_no_device: "Проходит только BASIC. Проверьте keybox и отпечаток",
      r_google_none: "Google не засчитал ни одной галочки", r_fp_old: "Отпечаток, вероятно, устарел: обновите его и сверьте с Google",
      r_crl_old: "Список отзыва Google старше суток: нужна сеть", 
      gc_btn: "Сверить с Google", gc_sub: "Живой ответ Google через приложение Play Integrity API Checker или SPIC. Настройки не меняются",
      gc_confirm: "Откроется приложение-чекер, модуль сам нажмёт кнопку проверки и прочитает ответ. Обычно это меньше минуты: не гасите экран и ничего не нажимайте. Потом вернитесь сюда.",
      gc_no_app: "Установите Play Integrity API Checker или SPIC из Play Store и повторите", gc_running: "Спрашиваю Google…", gc_error: "Ответ не прочитан. Повторите позже",
      gc_e_limit: "Google просит паузу: слишком много проверок. Повторите позже", gc_e_net: "Нет связи с Google. Проверьте интернет",
      gc_e_window: "Checker не удержался на экране. Разблокируйте телефон и повторите", gc_e_time: "Google не ответил вовремя. Повторите ещё раз",
      gr_btn: "Сбросить данные Play services", gr_sub: "Крайняя мера. Обычно Google обновляет статус сам за несколько дней. Сам модуль данные не сбрасывает",
      gr_confirm: "Внимание: удалятся ВСЕ данные Google Play services, а не только кэш.\n\n• выход из всех аккаунтов Google\n• карты Wallet придётся добавить заново\n• часы придётся сопрягать заново, иногда со сбросом\n• слетят настройки Google\n\nЧаще достаточно подождать 3–4 дня или нажать «Обновить Play/GMS». Продолжать, только если статус так и не вернулся.",
      gr_go: "Сбросить данные", gr_not_needed: "Google подтверждает полную аттестацию, сброс не нужен", gr_fix_first: "Сначала устраните причину на главной карточке: сброс её не исправит",
      gr_done: "Данные Play services сброшены", lodge_hide: "Свернуть", lodge_done: "Печать наложена",
      hero_loading: "Чтение состояния…",
      hero_nobridge: "Откройте WebUI через менеджер root (KernelSU/Magisk/APatch)",
      v_strong: "STRONG РАБОТАЕТ", v_device: "ЦЕЛОСТНОСТЬ УСТРОЙСТВА",
      v_basic: "БАЗОВАЯ ЦЕЛОСТНОСТЬ", v_none: "ЦЕЛОСТНОСТЬ НЕ ГОТОВА",
      v_await: "ОЖИДАЕТ ОСВЯЩЕНИЯ",
      d_strong: "STRONG достижим — keybox здоров, движок активен",
      d_device: "DEVICE готов — для STRONG нужен здоровый keybox",
      d_basic: "Базовый уровень; настройте keybox и отпечаток",
      d_need_pif: "BASIC — keybox здоров, но нет отпечатка. Примени профиль устройства для DEVICE/STRONG",
      d_none: "Проведите ритуал, чтобы настроить защиту",
      d_await: "Движок аттестации ещё не активен. Нажмите «Освятить устройство», чтобы запустить защиту",
      motto: "Печать Великого Архитектора верна — KRINTEGRITY свидетельствует",
      ov_status: "Состояние защиты", ov_keybox: "Keybox", ov_engine: "Движок аттестации",
      ov_pif: "Отпечаток (KriPIF)", ov_patch: "Патч безопасности", ov_updated: "обновлено",
      kb_title: "Keybox аттестации", kb_state: "Статус", kb_source: "Источник", kb_version: "Версия",
      kb_validity: "Сертификат", kb_expires: "Истекает", kb_serial: "Серийный №",
      kb_pinned: "Привязка", kb_pin_on: "Закреплён", kb_pin_off: "Выкл", kb_pin_none: "Не закреплён",
      kb_pin_title: "Привязка keybox к устройству", kb_pin_sub: "Держать один keybox; менять только при реальном отзыве/истечении",
      kb_smart_title: "Умный выбор keybox", kb_smart_sub: "При автозамене брать green, марку устройства и раздельные цепочки TEE/StrongBox",
      rt_now: "только что", rt_m: " мин назад", rt_h: " ч назад", rt_d: " дн. назад", kb_left_d: "%s дн. · до", kb_left_h: "%s ч · до", kb_check: "Проверить", kb_update: "Обновить keybox", kb_rkp: "RKP-донор",
      kb_auto_title: "Автоматика keybox",
      kb_auto_replace: "Автозамена нездорового keybox",
      kb_auto_replace_sub: "Менять AOSP/отозванный/просроченный при ритуале",
      kb_proactive: "Упреждающее обновление",
      kb_proactive_sub: "Планировщик проверяет свежесть keybox по таймеру",
      kb_interval_title: "Интервал проверки", kb_hr: "ч",
      kb_interval_custom: "Свой интервал (часы)", kb_interval_apply: "Задать",
      toast_hw_reboot: "Целостность закреплена Печатью — устройство перезагрузится для железного фикса",
      kb_store_title: "Хранилище keybox", kb_store_search: "Поиск по источнику…",
      kb_store_hint: "Нажмите «обновить», чтобы загрузить каталог.",
      kb_store_empty: "Ничего не найдено", kb_store_offline: "Каталог недоступен (нет сети?)",
      kb_store_apply: "Применить", kb_store_current: "Активен",
      kb_get: "Установить", takr_pick: "Выберите keybox %s в каталоге",
      takr_title: "Свежий keybox",
      takr_sub: "Каталог самых свежих hardware-кейбоксов. Встроенная страница проходит проверку Cloudflare; выбранный keybox скачивается и устанавливается автоматически.",
      takr_open: "Репозиторий", takr_loading: "Загрузка репозитория…",
      takr_installing: "Устанавливаю keybox…", takr_done: "Keybox из каталога установлен",
      takr_err: "Не удалось получить keybox", takr_offline: "Нет сети",
      takr_hint: "Ссылка одноразовая — переоткрой репозиторий и выбери keybox заново.",
      takr_hint_engine: "Keybox получен, но движок keystore его отклонил. Открой Диагностику → «Проверить всё» и пришли отчёт.",
      takr_hint_write: "Сбой записи во временный файл — попробуй ещё раз.",
      en_pif_device: "Устройство Pixel", en_pif_device_apply: "Применить устройство",
      en_pif_device_reload: "Обновить список", pif_device_auto: "Авто (случайный Pixel)",
      pif_device_hint: "Обновите список, затем выберите модель",
      pif_sheet_title: "Устройство Pixel", pif_sheet_sub: "KriPIF подставит профиль выбранного Pixel. «Авто» берёт случайный свежий Pixel при каждом ритуале.",
      toast_kb_applied: "Keybox выбран — применяется", toast_pif_device: "Профиль устройства применяется",
      toast_loading: "Загрузка…",
      en_title: "Движок аттестации", en_auto: "Авто", en_auto_sub: "рекоменд.",
      en_teesim_sub: "программный TEE", en_ts_sub: "аппаратный",
      en_engine_name: "Движок keystore",
      en_current_backend: "Сейчас: %s",
      en_pending_backend: "После полной перезагрузки: %s. До неё управление keybox и таргетами продолжает использовать текущий движок.",
      sb_title: "Уровень StrongBox", sb_mask: "Маскировать StrongBox", sb_mask_sub: "PackageManager + Keystore · после перезагрузки",
      fb_choose: "Выбрать файл keybox", fb_up: "На уровень выше", fb_empty: "Здесь нет папок и XML-файлов", fb_denied: "Папка не открывается",
      sb_keybox_title: "Отдельный SB-keybox", sb_keybox_import: "Импортировать", sb_keybox_remove: "Удалить override", sb_keybox_mask_warning: "Для использования SB-keybox отключите маску и перезагрузитесь.",
      sb_keybox_missing: "Не установлен — используется TEE", sb_keybox_installed: "Установлен · StrongBox", sb_keybox_unknown: "Уровень неизвестен", sb_keybox_imported: "SB-keybox проверен и установлен", sb_keybox_removed: "SB override удалён", sb_keybox_remove_confirm: "Удалить отдельный SB-keybox? StrongBox снова будет использовать основной TEE-keybox. TEE-файл не изменится.",
      lodge_engine: "KRILIKD FACTORY", en_lodge_caption: "Аттестация KRILIKD FACTORY",
      en_active_on: "активна", en_active_off: "не активна",
      en_pif_title: "Отпечаток устройства", en_pif_tag: "KriPIF", en_pif_list: "Список Pixel", takr_tag: "Каталог",
      cr_master_title: "Великий Мастер · главный разработчик", cr_keybox: "Хранитель кейбоксов", cr_inspire: "Вдохновители", cr_full: "Полная атрибуция — CREDITS.md / LICENSES",
      en_pif_model: "Профиль устройства", en_pif_update: "Обновить отпечаток",
      en_auto_title: "Автоматика",
      en_auto_target: "Авто-таргетинг приложений",
      en_auto_target_sub: "Новые приложения берутся под защиту автоматически",
      en_autopif: "Авто-обновление отпечатка", en_autopif_sub: "Свежий профиль Pixel раз в сутки",
      en_scheduler: "Фоновый планировщик", en_scheduler_sub: "Следит за keybox, таргетами и отпечатком",
      en_targets_title: "Защищаемые приложения",
      en_targets_sub: "Кому движок аттестации выдаёт keystore-аттестацию. Проверь, что твои банк/кошелёк в списке.",
      en_targets_show: "Показать список",
      en_targets_none: "Список пуст — запусти «Освятить устройство».",
      dv_title: "Устройство", dv_android: "Android", dv_kernel: "Ядро", dv_root: "Root",
      dv_patch: "Патч безопасности", dv_profile: "Профиль KriPIF", dv_engine: "Движок", dv_module: "KRINTEGRITY",
      dv_diag: "Диагностика", dv_copy: "Копировать", dv_logs: "Журнал", dv_credits: "Братство авторов",
      dv_run: "Проверить всё", st_pass: "ок", st_warn: "вним.", st_fail: "сбой", st_na: "не применимо",
      st_module: "Модуль", st_data: "Данные и конфиг", st_engine: "Движок keystore", st_keybox: "Keybox",
      st_patch: "Патч безопасности", st_pif: "Профиль KriPIF", st_net_takr: "Сеть · каталог", st_net_rawbin: "Сеть · rawbin", st_rite: "Обряд целостности",
      st_rot_pif: "RootOfTrust ↔ профиль", st_sb_mask: "Маска StrongBox",
      st_engine_mode: "Выбранный и активный движок", st_rkp_boot: "RKP · verified boot",
      st_rkp_brand: "RKP · марка донора", st_rkp_levels: "RKP · TEE и StrongBox",
      st_keybox_stability: "Стабильность keybox", st_soter_payload: "SOTER · payload и TA",
      st_hma_visibility: "HMA · межAPI-видимость", st_prop_compact: "Уборка следов в свойствах",
      st_timeout: "Проверка не завершилась — нажмите ещё раз",
      cancel: "Отмена", confirm: "Подтвердить", close: "Закрыть", run: "Запустить",
      foot_by: "Скреплено Печатью Великого Архитектора · KRILIKD FACTORY",
      st_installed: "установлен", st_missing: "не установлен", st_aosp: "AOSP (заменить)",
      kb_expires_soon: "Keybox скоро истекает —",
      hw_revoked: "Keybox отозван — DEVICE и STRONG не пройдут. Поставь валидный keybox.",
      hw_expired: "Keybox просрочен — DEVICE и STRONG не пройдут. Обнови keybox.",
      hw_aosp: "Keybox AOSP/софтовый — только BASIC. Нужен аппаратный keybox.",
      st_revoked: "отозван", st_expired: "просрочен", st_softban: "soft-ban", st_valid: "здоров",
      st_on: "вкл", st_off: "выкл", st_none: "нет", st_valid_cert: "действителен", st_invalid_cert: "недействителен",
      e_auto: "Авто", e_teesim: "KriKey", e_trickystore: "KriKey",
      toast_saved: "Сохранено", toast_reboot: "Применится после перезагрузки",
      toast_copied: "Скопировано в буфер", toast_copyfail: "Не удалось скопировать",
      toast_err: "Ошибка — см. журнал", toast_done: "Готово", toast_nonet: "Нет сети",
      logs_title: "Журнал ритуала",
      kb_fresh_title: "Свежие keybox", kb_fresh_sub: "До 5 самых свежих hardware-кейбоксов — нажмите, чтобы применить.",
      patch_title: "Патч безопасности", patch_spoof: "Подменять патч безопасности",
      patch_spoof_sub: "Иначе — реальный патч устройства",
      patch_src: "Источник даты", patch_device: "Устройство", patch_device_sub: "build.prop",
      patch_bulletin: "Бюллетень", patch_bulletin_sub: "свежий Pixel",
      patch_synth: "Синтетика", patch_synth_sub: "тек. месяц",
      patch_manual: "Своя дата (ГГГГ-ММ-ДД)", patch_apply: "Задать",
      toast_patch_set: "Патч задан — применяется", toast_patch_bad: "Неверная дата (нужно ГГГГ-ММ-ДД)",
      en_gms_refresh: "Обновить Play/GMS",
      gms_confirm: "Перезапустить Play/GMS? Остановит сервисы Google и очистит только их кэш (не данные). Аккаунты и пара с часами сохранятся.",
      toast_gms_done: "Play/GMS перезапущен",
      en_flags_title: "Флаги KriPIF",
      en_flags_sub: "Флаги единого OMK payload. Изменения импортируются через OMK и применяются без очистки данных GMS.",
      flags_on: "активно",
      flag_spoofBuild: "Подмена build-полей", flag_spoofBuild_sub: "MODEL/BRAND/FINGERPRINT профиля Pixel",
      flag_spoofProps: "Подмена system props", flag_spoofProps_sub: "Свойства через Zygisk",
      flag_spoofProvider: "Свой keystore-провайдер", flag_spoofProvider_sub: "⚠️ Держи ВЫКЛ — иначе перебьёт аппаратную цепочку движка (DEVICE/STRONG упадут)",
      flag_spoofVendingBuild: "Vending build", flag_spoofVendingBuild_sub: "Build-поля профиля для Play Store (старый spoofVendingFinger переносится сюда)",
      toast_flag_set: "Флаг применён (перезапуск GMS)",
      en_targets_edit: "Редактировать список", te_search_ph: "Поиск приложения…",
      te_all: "Все", te_none: "Снять", te_apply: "Применить",
      te_count: "Выбрано %s из %s", te_fixed: "%s базовых всегда",
      te_always: "всегда", te_empty: "Приложения не найдены",
      toast_targets_saved: "Список защиты обновлён", toast_te_err: "Не удалось загрузить приложения"
    },
    en: {
      brand_sub: "Attestation Lodge",
      tab_overview: "Overview", tab_keybox: "Keybox", tab_engine: "Engine", tab_device: "Device",
      rite: "Consecrate device",
      rite_sub: "Full integrity rite: targets · keybox · fingerprint · patch",
      rite_running: "Performing the rite…",
      rite_done: "Rite complete — integrity restored",
      rite_bg: "Rite continues in background — refresh in a minute",
      rite_stages: ["Rite: targets…", "Rite: keybox…", "Rite: fingerprint…", "Rite: patch…", "Rite: verify…"],
      v_ready: "PROTECTION IS ON", v_wait: "ENGINE IS STARTING", v_google_fail: "NO STRONG FROM GOOGLE", v_google_none: "REJECTED BY GOOGLE",
      d_confirmed: "Google confirmed all three checks", d_ready: "Keybox, engine and fingerprint work. Tap “Google” to confirm STRONG",
      d_wait: "The engine is attaching to keystore, checking again in a few seconds",
      r_engine_down: "The attestation engine is stopped: DEVICE and STRONG do not pass now. Tap “Consecrate device”",
      r_engine_unstable: "The attestation engine does not stay up: 5 starts in a row did not help, no more until a reboot. Tap “Consecrate device” or reboot the phone",
      r_no_keybox: "No keybox installed: DEVICE and STRONG will not pass", r_revoked: "Google revoked the keybox: use another one",
      r_suspended: "Google suspended the keybox: use another one", r_expired: "The keybox has expired: use another one",
      r_aosp: "AOSP software keybox: BASIC only", r_keybox_bad: "The keybox certificate is not recognized",
      r_no_pif: "No device fingerprint: apply a profile in the Engine tab",
      r_google_no_strong: "DEVICE passes, STRONG does not. Try another keybox", r_google_no_device: "Only BASIC passes. Check the keybox and the fingerprint",
      r_google_none: "Google granted none of the checks", r_fp_old: "The fingerprint has probably expired: update it and ask Google",
      r_crl_old: "Google's revocation list is older than a day: network needed",
      gc_btn: "Ask Google", gc_sub: "Google's live answer through the Play Integrity API Checker or SPIC app. No setting is changed",
      gc_confirm: "The checker app will open; the module taps its button by itself and reads the answer. It usually takes under a minute: keep the screen on and do not touch it. Then come back here.",
      gc_no_app: "Install Play Integrity API Checker or SPIC from the Play Store and try again", gc_running: "Asking Google…", gc_error: "No answer was read. Try again later",
      gc_e_limit: "Google asks for a pause: too many checks. Try again later", gc_e_net: "No connection to Google. Check the internet",
      gc_e_window: "The checker did not stay on screen. Unlock the phone and try again", gc_e_time: "Google did not answer in time. Try once more",
      gr_btn: "Reset Play services data", gr_sub: "Last resort. Google usually refreshes the status by itself in a few days. The module never resets data on its own",
      gr_confirm: "Warning: this deletes ALL data of Google Play services, not just the cache.\n\n• every Google account is signed out\n• Wallet cards have to be added again\n• a watch has to be paired again, sometimes after a wipe\n• Google settings are lost\n\nWaiting 3–4 days or “Refresh Play/GMS” is usually enough. Continue only if the status never came back.",
      gr_go: "Reset data", gr_not_needed: "Google confirms full attestation, no reset is needed", gr_fix_first: "Fix the cause shown on the main card first: a reset will not help",
      gr_done: "Play services data has been reset", lodge_hide: "Hide", lodge_done: "The seal is set",
      hero_loading: "Reading state…",
      hero_nobridge: "Open this WebUI from a root manager (KernelSU/Magisk/APatch)",
      v_strong: "STRONG IS WORKING", v_device: "DEVICE INTEGRITY",
      v_basic: "BASIC INTEGRITY", v_none: "INTEGRITY NOT READY",
      v_await: "AWAITING CONSECRATION",
      d_strong: "STRONG reachable — keybox healthy, engine active",
      d_device: "DEVICE ready — a healthy keybox unlocks STRONG",
      d_basic: "Basic level; set up keybox and fingerprint",
      d_need_pif: "BASIC — keybox healthy, but no fingerprint. Apply a device profile for DEVICE/STRONG",
      d_none: "Run the rite to configure protection",
      d_await: "The attestation engine is not active yet. Tap “Consecrate device” to start protection",
      motto: "The Seal of the Great Architect holds true — KRINTEGRITY bears witness",
      ov_status: "Protection status", ov_keybox: "Keybox", ov_engine: "Attestation engine",
      ov_pif: "Fingerprint (KriPIF)", ov_patch: "Security patch", ov_updated: "updated",
      kb_title: "Attestation keybox", kb_state: "Status", kb_source: "Source", kb_version: "Version",
      kb_validity: "Certificate", kb_expires: "Expires", kb_serial: "Serial №",
      kb_pinned: "Pinning", kb_pin_on: "Pinned", kb_pin_off: "Off", kb_pin_none: "Not pinned",
      kb_pin_title: "Pin keybox to this device", kb_pin_sub: "Keep one keybox; rotate only on a real revocation/expiry",
      kb_smart_title: "Smart keybox selection", kb_smart_sub: "On auto-replace prefer green, the device brand and separate TEE/StrongBox chains",
      rt_now: "just now", rt_m: " min ago", rt_h: " h ago", rt_d: " d ago", kb_left_d: "%s days · until", kb_left_h: "%s h · until", kb_check: "Check", kb_update: "Update keybox", kb_rkp: "RKP donor",
      kb_auto_title: "Keybox automation",
      kb_auto_replace: "Auto-replace unhealthy keybox",
      kb_auto_replace_sub: "Swap AOSP/revoked/expired during the rite",
      kb_proactive: "Proactive refresh",
      kb_proactive_sub: "The scheduler checks keybox freshness on a timer",
      kb_interval_title: "Check interval", kb_hr: "h",
      kb_interval_custom: "Custom interval (hours)", kb_interval_apply: "Set",
      toast_hw_reboot: "Integrity sealed — the device will reboot to lock in the hardware fix",
      kb_store_title: "Keybox storage", kb_store_search: "Search by source…",
      kb_store_hint: "Press refresh to load the catalog.",
      kb_store_empty: "Nothing found", kb_store_offline: "Catalog unavailable (offline?)",
      kb_store_apply: "Apply", kb_store_current: "Active",
      kb_get: "Install", takr_pick: "Pick keybox %s in the catalog",
      takr_title: "Fresh keybox",
      takr_sub: "A catalog of the freshest hardware keyboxes. The embedded page clears the Cloudflare check; the keybox you pick is downloaded and installed automatically.",
      takr_open: "Repository", takr_loading: "Loading repository…",
      takr_installing: "Installing keybox…", takr_done: "Keybox installed from the catalog",
      takr_err: "Could not fetch the keybox", takr_offline: "No network",
      takr_hint: "The link is single-use — reopen the repository and pick a keybox again.",
      takr_hint_engine: "The keybox was fetched but the keystore engine rejected it. Open Diagnostics → “Check all” and send the report.",
      takr_hint_write: "Failed to write the temp file — try again.",
      en_pif_device: "Pixel device", en_pif_device_apply: "Apply device",
      en_pif_device_reload: "Refresh list", pif_device_auto: "Auto (random Pixel)",
      pif_device_hint: "Refresh the list, then pick a model",
      pif_sheet_title: "Pixel device", pif_sheet_sub: "KriPIF spoofs the chosen Pixel's profile. \u201cAuto\u201d picks a random fresh Pixel on every rite.",
      toast_kb_applied: "Keybox selected — applying", toast_pif_device: "Device profile applying",
      toast_loading: "Loading…",
      en_title: "Attestation engine", en_auto: "Auto", en_auto_sub: "recommended",
      en_teesim_sub: "software TEE", en_ts_sub: "hardware",
      en_engine_name: "Keystore engine",
      en_current_backend: "Active now: %s",
      en_pending_backend: "After a full reboot: %s. Until then keybox and target management keep using the current engine.",
      sb_title: "StrongBox level", sb_mask: "Mask StrongBox", sb_mask_sub: "PackageManager + Keystore · after a reboot",
      fb_choose: "Choose a keybox file", fb_up: "Up one level", fb_empty: "No folders or XML files here", fb_denied: "This folder cannot be opened",
      sb_keybox_title: "Dedicated SB keybox", sb_keybox_import: "Import", sb_keybox_remove: "Remove override", sb_keybox_mask_warning: "To use the SB keybox, disable the mask and reboot.",
      sb_keybox_missing: "Not installed — TEE fallback", sb_keybox_installed: "Installed · StrongBox", sb_keybox_unknown: "Unknown level", sb_keybox_imported: "SB keybox validated and installed", sb_keybox_removed: "SB override removed", sb_keybox_remove_confirm: "Remove the dedicated SB keybox? StrongBox will follow the main TEE keybox again. The TEE file is not changed.",
      lodge_engine: "KRILIKD FACTORY", en_lodge_caption: "KRILIKD FACTORY attestation",
      en_active_on: "active", en_active_off: "inactive",
      en_pif_title: "Device fingerprint", en_pif_tag: "KriPIF", en_pif_list: "Pixel list", takr_tag: "Catalog",
      cr_master_title: "Grand Master · lead developer", cr_keybox: "Keybox keeper", cr_inspire: "Inspiration", cr_full: "Full attribution — CREDITS.md / LICENSES",
      en_pif_model: "Device profile", en_pif_update: "Update fingerprint",
      en_auto_title: "Automation",
      en_auto_target: "App auto-targeting",
      en_auto_target_sub: "New apps are protected automatically",
      en_autopif: "Auto fingerprint refresh", en_autopif_sub: "Fresh Pixel profile once a day",
      en_scheduler: "Background scheduler", en_scheduler_sub: "Watches keybox, targets and fingerprint",
      en_targets_title: "Protected apps",
      en_targets_sub: "Apps the attestation engine serves keystore attestation to. Check your bank/wallet are listed.",
      en_targets_show: "Show list",
      en_targets_none: "List is empty — run \"Consecrate device\".",
      dv_title: "Device", dv_android: "Android", dv_kernel: "Kernel", dv_root: "Root",
      dv_patch: "Security patch", dv_profile: "KriPIF profile", dv_engine: "Engine", dv_module: "KRINTEGRITY",
      dv_diag: "Diagnostics", dv_copy: "Copy", dv_logs: "Logs", dv_credits: "Fellowship of authors",
      dv_run: "Run all checks", st_pass: "ok", st_warn: "warn", st_fail: "fail", st_na: "n/a",
      st_module: "Module", st_data: "Data & config", st_engine: "Keystore engine", st_keybox: "Keybox",
      st_patch: "Security patch", st_pif: "KriPIF profile", st_net_takr: "Network · catalog", st_net_rawbin: "Network · rawbin", st_rite: "Integrity rite",
      st_rot_pif: "RootOfTrust ↔ profile", st_sb_mask: "StrongBox mask",
      st_engine_mode: "Requested and active engine", st_rkp_boot: "RKP · verified boot",
      st_rkp_brand: "RKP · donor brand", st_rkp_levels: "RKP · TEE and StrongBox",
      st_keybox_stability: "Keybox stability", st_soter_payload: "SOTER · payload and TA",
      st_hma_visibility: "HMA · cross-API visibility", st_prop_compact: "Property trace cleanup",
      st_timeout: "Check didn't finish — tap again",
      cancel: "Cancel", confirm: "Confirm", close: "Close", run: "Run",
      foot_by: "Sealed by the Great Architect's Seal · KRILIKD FACTORY",
      st_installed: "installed", st_missing: "missing", st_aosp: "AOSP (replace)",
      kb_expires_soon: "Keybox expires soon —",
      hw_revoked: "Keybox revoked — DEVICE and STRONG will fail. Install a valid keybox.",
      hw_expired: "Keybox expired — DEVICE and STRONG will fail. Refresh the keybox.",
      hw_aosp: "AOSP/software keybox — BASIC only. Install a hardware keybox.",
      st_revoked: "revoked", st_expired: "expired", st_softban: "soft-ban", st_valid: "healthy",
      st_on: "on", st_off: "off", st_none: "none", st_valid_cert: "valid", st_invalid_cert: "invalid",
      e_auto: "Auto", e_teesim: "KriKey", e_trickystore: "KriKey",
      toast_saved: "Saved", toast_reboot: "Applied after reboot",
      toast_copied: "Copied to clipboard", toast_copyfail: "Copy failed",
      toast_err: "Error — see logs", toast_done: "Done", toast_nonet: "No network",
      logs_title: "Rite log",
      kb_fresh_title: "Fresh keyboxes", kb_fresh_sub: "Up to 5 of the freshest hardware keyboxes — tap to apply.",
      patch_title: "Security patch", patch_spoof: "Spoof the security patch",
      patch_spoof_sub: "Otherwise the device's real patch is used",
      patch_src: "Date source", patch_device: "Device", patch_device_sub: "build.prop",
      patch_bulletin: "Bulletin", patch_bulletin_sub: "latest Pixel",
      patch_synth: "Synthetic", patch_synth_sub: "current month",
      patch_manual: "Custom date (YYYY-MM-DD)", patch_apply: "Set",
      toast_patch_set: "Patch set — applying", toast_patch_bad: "Invalid date (need YYYY-MM-DD)",
      en_gms_refresh: "Refresh Play/GMS",
      gms_confirm: "Restart Play/GMS? Force-stops Google services and clears only their cache (not data). Accounts and watch pairing are preserved.",
      toast_gms_done: "Play/GMS restarted",
      en_flags_title: "KriPIF flags",
      en_flags_sub: "Flags of the unified OMK payload. Changes are imported through OMK without clearing GMS data.",
      flags_on: "active",
      flag_spoofBuild: "Spoof build fields", flag_spoofBuild_sub: "MODEL/BRAND/FINGERPRINT of the Pixel profile",
      flag_spoofProps: "Spoof system props", flag_spoofProps_sub: "Properties via Zygisk",
      flag_spoofProvider: "Own keystore provider", flag_spoofProvider_sub: "⚠️ Keep OFF — it overrides the engine's hardware chain (DEVICE/STRONG will fail)",
      flag_spoofVendingBuild: "Vending build", flag_spoofVendingBuild_sub: "Profile Build fields for Play Store (legacy spoofVendingFinger migrates here)",
      toast_flag_set: "Flag applied (GMS restart)",
      en_targets_edit: "Edit list", te_search_ph: "Search an app…",
      te_all: "All", te_none: "Clear", te_apply: "Apply",
      te_count: "%s of %s selected", te_fixed: "%s core always",
      te_always: "always", te_empty: "No apps found",
      toast_targets_saved: "Protected list updated", toast_te_err: "Failed to load apps"
    },
    "uk": {"brand_sub":"Ложа атестації","tab_overview":"Огляд","tab_keybox":"Keybox","tab_engine":"Рушій","tab_device":"Пристрій","rite":"Освятити пристрій","rite_sub":"Повний обряд цілісності: цілі · keybox · відбиток · патч","rite_running":"Виконується обряд…","rite_done":"Обряд завершено — цілісність відновлено","rite_bg":"Обряд триває у фоні — оновіть за хвилину","rite_stages":["Обряд: цілі…","Обряд: keybox…","Обряд: відбиток…","Обряд: патч…","Обряд: перевірка…"],"hero_loading":"Зчитування стану…","hero_nobridge":"Відкрийте цей WebUI з root-менеджера (KernelSU/Magisk/APatch)","v_strong":"ПОВНА ЦІЛІСНІСТЬ","v_device":"ЦІЛІСНІСТЬ DEVICE","v_basic":"ЦІЛІСНІСТЬ BASIC","v_none":"ЦІЛІСНІСТЬ НЕ ГОТОВА","d_strong":"STRONG досяжний — keybox справний, рушій активний","d_device":"DEVICE готовий — справний keybox відкриє STRONG","d_basic":"Базовий рівень; налаштуйте keybox і відбиток","d_need_pif":"BASIC — keybox справний, але без відбитка. Застосуйте профіль пристрою для DEVICE/STRONG","d_none":"Виконайте обряд, щоб налаштувати захист","motto":"Печать Великого Архітектора істинна — KRINTEGRITY свідчить","ov_status":"Стан захисту","ov_keybox":"Keybox","ov_engine":"Рушій атестації","ov_pif":"Відбиток (KriPIF)","ov_patch":"Патч безпеки","ov_updated":"оновлено","kb_title":"Keybox атестації","kb_state":"Статус","kb_source":"Джерело","kb_version":"Версія","kb_validity":"Сертифікат","kb_expires":"Діє до","kb_serial":"Серійний №","kb_check":"Перевірити","kb_update":"Оновити keybox","kb_auto_title":"Автоматизація keybox","kb_auto_replace":"Автозаміна несправного keybox","kb_auto_replace_sub":"Заміна AOSP/відкликаних/прострочених під час обряду","kb_proactive":"Проактивне оновлення","kb_proactive_sub":"Планувальник перевіряє свіжість щогодини","kb_store_title":"Сховище keybox","kb_store_search":"Пошук за джерелом…","kb_store_hint":"Натисніть оновити, щоб завантажити каталог.","kb_store_empty":"Нічого не знайдено","kb_store_offline":"Каталог недоступний (офлайн?)","kb_store_apply":"Застосувати","kb_store_current":"Активний","takr_title":"Свіжий keybox","takr_sub":"Каталог найсвіжіших апаратних keybox. Вбудована сторінка проходить перевірку Cloudflare; обраний keybox завантажується та встановлюється автоматично.","takr_open":"Відкрити каталог","takr_loading":"Завантаження репозиторію…","takr_installing":"Встановлення keybox…","takr_done":"Keybox встановлено з каталогу","takr_err":"Не вдалося отримати keybox","takr_offline":"Немає мережі","takr_hint":"Посилання одноразове — відкрийте репозиторій знову й виберіть keybox ще раз.","en_pif_device":"Пристрій Pixel","en_pif_device_apply":"Застосувати пристрій","en_pif_device_reload":"Оновити список","pif_device_auto":"Авто (випадковий Pixel)","pif_device_hint":"Оновіть список, потім виберіть модель","pif_sheet_title":"Пристрій Pixel","pif_sheet_sub":"KriPIF підміняє профіль обраного Pixel. “Авто” вибирає випадковий свіжий Pixel під час кожного обряду.","toast_kb_applied":"Keybox обрано — застосування","toast_pif_device":"Застосування профілю пристрою","toast_loading":"Завантаження…","en_title":"Рушій атестації","en_auto":"Авто","en_auto_sub":"рекомендовано","en_teesim_sub":"програмний TEE","en_ts_sub":"апаратний","en_pif_title":"KriPIF","en_pif_model":"Профіль пристрою","en_pif_update":"Оновити відбиток","en_auto_title":"Автоматизація","en_auto_target":"Автонацілювання застосунків","en_auto_target_sub":"Нові застосунки захищаються автоматично","en_autopif":"Автооновлення відбитка","en_autopif_sub":"Свіжий профіль Pixel раз на день","en_scheduler":"Фоновий планувальник","en_scheduler_sub":"Стежить за keybox, цілями та відбитком","dv_title":"Пристрій","dv_android":"Android","dv_kernel":"Ядро","dv_root":"Root","dv_patch":"Патч безпеки","dv_profile":"Профіль KriPIF","dv_engine":"Рушій","dv_module":"KRINTEGRITY","dv_diag":"Діагностика","dv_copy":"Копіювати","dv_logs":"Журнали","dv_credits":"Братство авторів","cancel":"Скасувати","confirm":"Підтвердити","close":"Закрити","run":"Запустити","st_installed":"встановлено","st_missing":"відсутній","st_aosp":"AOSP (замінити)","kb_expires_soon":"Keybox скоро спливає —","st_revoked":"відкликано","st_expired":"прострочено","st_softban":"софт-бан","st_valid":"справний","st_on":"увімк.","st_off":"вимк.","st_none":"немає","st_valid_cert":"дійсний","st_invalid_cert":"недійсний","e_auto":"Авто","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Збережено","toast_reboot":"Застосується після перезавантаження","toast_copied":"Скопійовано в буфер","toast_copyfail":"Не вдалося скопіювати","toast_err":"Помилка — див. журнал","toast_done":"Готово","toast_nonet":"Немає мережі","logs_title":"Журнал обряду","kb_fresh_title":"Свіжі keybox","kb_fresh_sub":"До 5 найсвіжіших — торкніться, щоб застосувати.","patch_title":"Патч безпеки","patch_spoof":"Підміняти патч безпеки","patch_spoof_sub":"Інакше — справжній патч пристрою","patch_src":"Джерело дати","patch_device":"Пристрій","patch_device_sub":"build.prop","patch_bulletin":"Бюлетень","patch_bulletin_sub":"свіжий Pixel","patch_synth":"Синтетика","patch_synth_sub":"пот. місяць","patch_manual":"Своя дата (РРРР-ММ-ДД)","patch_apply":"Задати","toast_patch_set":"Патч задано — застосовується","toast_patch_bad":"Неправильна дата (потрібно РРРР-ММ-ДД)"},
    "de": {"brand_sub":"Attestierungsloge","tab_overview":"Übersicht","tab_keybox":"Keybox","tab_engine":"Engine","tab_device":"Gerät","rite":"Gerät weihen","rite_sub":"Vollständiger Integritätsritus: Ziele · keybox · Fingerprint · Patch","rite_running":"Ritus wird vollzogen…","rite_done":"Ritus vollendet — Integrität wiederhergestellt","rite_bg":"Ritus läuft im Hintergrund weiter — in einer Minute aktualisieren","rite_stages":["Ritus: Ziele…","Ritus: keybox…","Ritus: Fingerprint…","Ritus: Patch…","Ritus: Prüfung…"],"hero_loading":"Status wird gelesen…","hero_nobridge":"Öffne diese WebUI aus einem Root-Manager (KernelSU/Magisk/APatch)","v_strong":"VOLLE INTEGRITÄT","v_device":"DEVICE-INTEGRITÄT","v_basic":"BASIC-INTEGRITÄT","v_none":"INTEGRITÄT NICHT BEREIT","d_strong":"STRONG erreichbar — Keybox gesund, Engine aktiv","d_device":"DEVICE bereit — eine gesunde Keybox schaltet STRONG frei","d_basic":"Basis-Stufe; Keybox und Fingerprint einrichten","d_need_pif":"BASIC — Keybox gesund, aber kein Fingerprint. Wende ein Geräteprofil für DEVICE/STRONG an","d_none":"Führe den Ritus aus, um den Schutz einzurichten","motto":"Das Siegel des Großen Architekten ist wahr — KRINTEGRITY bezeugt es","ov_status":"Schutzstatus","ov_keybox":"Keybox","ov_engine":"Attestierungs-Engine","ov_pif":"Fingerprint (KriPIF)","ov_patch":"Sicherheitspatch","ov_updated":"aktualisiert","kb_title":"Attestierungs-Keybox","kb_state":"Status","kb_source":"Quelle","kb_version":"Version","kb_validity":"Zertifikat","kb_expires":"Läuft ab","kb_serial":"Seriennummer №","kb_check":"Prüfen","kb_update":"Keybox aktualisieren","kb_auto_title":"Keybox-Automatisierung","kb_auto_replace":"Ungesunde Keybox automatisch ersetzen","kb_auto_replace_sub":"AOSP/widerrufene/abgelaufene während des Ritus tauschen","kb_proactive":"Proaktive Aktualisierung","kb_proactive_sub":"Planer prüft die Aktualität stündlich","kb_store_title":"Keybox-Speicher","kb_store_search":"Nach Quelle suchen…","kb_store_hint":"Zum Laden des Katalogs auf Aktualisieren drücken.","kb_store_empty":"Nichts gefunden","kb_store_offline":"Katalog nicht verfügbar (offline?)","kb_store_apply":"Anwenden","kb_store_current":"Aktiv","takr_title":"Frische Keybox","takr_sub":"Ein Katalog der frischesten Hardware-Keyboxes. Die eingebettete Seite umgeht die Cloudflare-Prüfung; die gewählte Keybox wird automatisch heruntergeladen und installiert.","takr_open":"Katalog öffnen","takr_loading":"Repository wird geladen…","takr_installing":"Keybox wird installiert…","takr_done":"Keybox aus dem Katalog installiert","takr_err":"Keybox konnte nicht abgerufen werden","takr_offline":"Kein Netzwerk","takr_hint":"Der Link ist einmalig — öffne das Repository erneut und wähle wieder eine Keybox.","en_pif_device":"Pixel-Gerät","en_pif_device_apply":"Gerät anwenden","en_pif_device_reload":"Liste aktualisieren","pif_device_auto":"Auto (zufälliger Pixel)","pif_device_hint":"Liste aktualisieren, dann ein Modell wählen","pif_sheet_title":"Pixel-Gerät","pif_sheet_sub":"KriPIF täuscht das Profil des gewählten Pixel vor. “Auto” wählt bei jedem Ritus einen zufälligen frischen Pixel.","toast_kb_applied":"Keybox gewählt — wird angewendet","toast_pif_device":"Geräteprofil wird angewendet","toast_loading":"Wird geladen…","en_title":"Attestierungs-Engine","en_auto":"Auto","en_auto_sub":"empfohlen","en_teesim_sub":"Software-TEE","en_ts_sub":"Hardware","en_pif_title":"KriPIF","en_pif_model":"Geräteprofil","en_pif_update":"Fingerprint aktualisieren","en_auto_title":"Automatisierung","en_auto_target":"Automatisches App-Targeting","en_auto_target_sub":"Neue Apps werden automatisch geschützt","en_autopif":"Automatische Fingerprint-Aktualisierung","en_autopif_sub":"Frisches Pixel-Profil einmal täglich","en_scheduler":"Hintergrund-Planer","en_scheduler_sub":"Überwacht Keybox, Ziele und Fingerprint","dv_title":"Gerät","dv_android":"Android","dv_kernel":"Kernel","dv_root":"Root","dv_patch":"Sicherheitspatch","dv_profile":"KriPIF-Profil","dv_engine":"Engine","dv_module":"KRINTEGRITY","dv_diag":"Diagnose","dv_copy":"Kopieren","dv_logs":"Protokolle","dv_credits":"Bruderschaft der Autoren","cancel":"Abbrechen","confirm":"Bestätigen","close":"Schließen","run":"Ausführen","st_installed":"installiert","st_missing":"fehlt","st_aosp":"AOSP (ersetzen)","kb_expires_soon":"Keybox läuft bald ab —","st_revoked":"widerrufen","st_expired":"abgelaufen","st_softban":"Soft-Ban","st_valid":"gesund","st_on":"an","st_off":"aus","st_none":"keine","st_valid_cert":"gültig","st_invalid_cert":"ungültig","e_auto":"Auto","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Gespeichert","toast_reboot":"Wird nach Neustart angewendet","toast_copied":"In Zwischenablage kopiert","toast_copyfail":"Kopieren fehlgeschlagen","toast_err":"Fehler — siehe Protokoll","toast_done":"Fertig","toast_nonet":"Kein Netzwerk","logs_title":"Ritus-Protokoll","kb_fresh_title":"Frische keybox","kb_fresh_sub":"Bis zu 5 der frischesten — zum Anwenden tippen.","patch_title":"Sicherheitspatch","patch_spoof":"Sicherheitspatch vortäuschen","patch_spoof_sub":"Sonst der echte Patch des Geräts","patch_src":"Datumsquelle","patch_device":"Gerät","patch_device_sub":"build.prop","patch_bulletin":"Bulletin","patch_bulletin_sub":"aktuelles Pixel","patch_synth":"Synthetisch","patch_synth_sub":"akt. Monat","patch_manual":"Eigenes Datum (JJJJ-MM-TT)","patch_apply":"Setzen","toast_patch_set":"Patch gesetzt — wird angewendet","toast_patch_bad":"Ungültiges Datum (JJJJ-MM-TT nötig)"},
    "es": {"brand_sub":"Logia de atestación","tab_overview":"Resumen","tab_keybox":"Keybox","tab_engine":"Motor","tab_device":"Dispositivo","rite":"Consagrar dispositivo","rite_sub":"Rito de integridad completo: objetivos · keybox · huella · parche","rite_running":"Oficiando el rito…","rite_done":"Rito consumado — integridad restaurada","rite_bg":"El rito prosigue en segundo plano — actualiza en un minuto","rite_stages":["Rito: objetivos…","Rito: keybox…","Rito: huella…","Rito: parche…","Rito: verificación…"],"hero_loading":"Leyendo estado…","hero_nobridge":"Abre esta WebUI desde un gestor de root (KernelSU/Magisk/APatch)","v_strong":"INTEGRIDAD TOTAL","v_device":"INTEGRIDAD DEL DISPOSITIVO","v_basic":"INTEGRIDAD BÁSICA","v_none":"INTEGRIDAD NO LISTA","d_strong":"STRONG alcanzable — keybox íntegro, motor activo","d_device":"DEVICE listo — un keybox íntegro desbloquea STRONG","d_basic":"Nivel básico; configura keybox y huella","d_need_pif":"BASIC — keybox íntegro, pero sin huella. Aplica un perfil de dispositivo para DEVICE/STRONG","d_none":"Ejecuta el rito para configurar la protección","motto":"El Sello del Gran Arquitecto es verdadero — KRINTEGRITY da testimonio","ov_status":"Estado de protección","ov_keybox":"Keybox","ov_engine":"Motor de atestación","ov_pif":"Huella (KriPIF)","ov_patch":"Parche de seguridad","ov_updated":"actualizado","kb_title":"Keybox de atestación","kb_state":"Estado","kb_source":"Origen","kb_version":"Versión","kb_validity":"Certificado","kb_expires":"Caduca","kb_serial":"Serie №","kb_check":"Comprobar","kb_update":"Actualizar keybox","kb_auto_title":"Automatización de keybox","kb_auto_replace":"Reemplazo automático de keybox dañado","kb_auto_replace_sub":"Cambia AOSP/revocado/caducado durante el rito","kb_proactive":"Actualización proactiva","kb_proactive_sub":"El planificador revisa la frescura cada hora","kb_store_title":"Almacén de keybox","kb_store_search":"Buscar por origen…","kb_store_hint":"Pulsa actualizar para cargar el catálogo.","kb_store_empty":"Nada encontrado","kb_store_offline":"Catálogo no disponible (¿sin conexión?)","kb_store_apply":"Aplicar","kb_store_current":"Activo","takr_title":"Keybox fresco","takr_sub":"Un catálogo de los keybox de hardware más frescos. La página integrada supera la verificación de Cloudflare; el keybox que elijas se descarga e instala automáticamente.","takr_open":"Abrir catálogo","takr_loading":"Cargando repositorio…","takr_installing":"Instalando keybox…","takr_done":"Keybox instalado desde el catálogo","takr_err":"No se pudo obtener el keybox","takr_offline":"Sin red","takr_hint":"El enlace es de un solo uso — reabre el repositorio y elige un keybox de nuevo.","en_pif_device":"Dispositivo Pixel","en_pif_device_apply":"Aplicar dispositivo","en_pif_device_reload":"Actualizar lista","pif_device_auto":"Auto (Pixel aleatorio)","pif_device_hint":"Actualiza la lista y elige un modelo","pif_sheet_title":"Dispositivo Pixel","pif_sheet_sub":"KriPIF falsifica el perfil del Pixel elegido. “Auto” escoge un Pixel nuevo al azar en cada rito.","toast_kb_applied":"Keybox seleccionado — aplicando","toast_pif_device":"Aplicando perfil de dispositivo","toast_loading":"Cargando…","en_title":"Motor de atestación","en_auto":"Auto","en_auto_sub":"recomendado","en_teesim_sub":"TEE por software","en_ts_sub":"hardware","en_pif_title":"KriPIF","en_pif_model":"Perfil de dispositivo","en_pif_update":"Actualizar huella","en_auto_title":"Automatización","en_auto_target":"Selección automática de apps","en_auto_target_sub":"Las apps nuevas se protegen automáticamente","en_autopif":"Actualización automática de huella","en_autopif_sub":"Perfil Pixel nuevo una vez al día","en_scheduler":"Planificador en segundo plano","en_scheduler_sub":"Vigila keybox, objetivos y huella","dv_title":"Dispositivo","dv_android":"Android","dv_kernel":"Kernel","dv_root":"Root","dv_patch":"Parche de seguridad","dv_profile":"Perfil KriPIF","dv_engine":"Motor","dv_module":"KRINTEGRITY","dv_diag":"Diagnóstico","dv_copy":"Copiar","dv_logs":"Registros","dv_credits":"Hermandad de autores","cancel":"Cancelar","confirm":"Confirmar","close":"Cerrar","run":"Ejecutar","st_installed":"instalado","st_missing":"ausente","st_aosp":"AOSP (reemplazar)","kb_expires_soon":"El keybox caduca pronto —","st_revoked":"revocado","st_expired":"caducado","st_softban":"soft-ban","st_valid":"íntegro","st_on":"activado","st_off":"desactivado","st_none":"ninguno","st_valid_cert":"válido","st_invalid_cert":"inválido","e_auto":"Auto","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Guardado","toast_reboot":"Se aplicará tras reiniciar","toast_copied":"Copiado al portapapeles","toast_copyfail":"No se pudo copiar","toast_err":"Error — consulta los registros","toast_done":"Hecho","toast_nonet":"Sin red","logs_title":"Registro del rito","kb_fresh_title":"keybox recientes","kb_fresh_sub":"Hasta 5 de los más recientes — toca para aplicar.","patch_title":"Parche de seguridad","patch_spoof":"Falsear el parche de seguridad","patch_spoof_sub":"Si no — el parche real del dispositivo","patch_src":"Origen de la fecha","patch_device":"Dispositivo","patch_device_sub":"build.prop","patch_bulletin":"Boletín","patch_bulletin_sub":"Pixel reciente","patch_synth":"Sintético","patch_synth_sub":"mes actual","patch_manual":"Fecha propia (AAAA-MM-DD)","patch_apply":"Fijar","toast_patch_set":"Parche fijado — aplicando","toast_patch_bad":"Fecha no válida (requiere AAAA-MM-DD)"},
    "fr": {"brand_sub":"Loge d'attestation","tab_overview":"Aperçu","tab_keybox":"Keybox","tab_engine":"Moteur","tab_device":"Appareil","rite":"Consacrer l'appareil","rite_sub":"Rite d'intégrité complet : cibles · keybox · empreinte · correctif","rite_running":"Célébration du rite…","rite_done":"Rite accompli — intégrité restaurée","rite_bg":"Le rite se poursuit en arrière-plan — actualisez dans une minute","rite_stages":["Rite : cibles…","Rite : keybox…","Rite : empreinte…","Rite : correctif…","Rite : vérification…"],"hero_loading":"Lecture de l'état…","hero_nobridge":"Ouvrez cette WebUI depuis un gestionnaire root (KernelSU/Magisk/APatch)","v_strong":"INTÉGRITÉ TOTALE","v_device":"INTÉGRITÉ DE L'APPAREIL","v_basic":"INTÉGRITÉ DE BASE","v_none":"INTÉGRITÉ NON PRÊTE","d_strong":"STRONG atteignable — keybox saine, moteur actif","d_device":"DEVICE prêt — une keybox saine débloque STRONG","d_basic":"Niveau de base ; configurez keybox et empreinte","d_need_pif":"BASIC — keybox saine, mais pas d'empreinte. Appliquez un profil d'appareil pour DEVICE/STRONG","d_none":"Exécutez le rite pour configurer la protection","motto":"Le Sceau du Grand Architecte est vrai — KRINTEGRITY en témoigne","ov_status":"État de protection","ov_keybox":"Keybox","ov_engine":"Moteur d'attestation","ov_pif":"Empreinte (KriPIF)","ov_patch":"Correctif de sécurité","ov_updated":"mis à jour","kb_title":"Keybox d'attestation","kb_state":"État","kb_source":"Source","kb_version":"Version","kb_validity":"Certificat","kb_expires":"Expire","kb_serial":"Série №","kb_check":"Vérifier","kb_update":"Mettre à jour la keybox","kb_auto_title":"Automatisation de la keybox","kb_auto_replace":"Remplacement automatique de keybox défaillante","kb_auto_replace_sub":"Échange AOSP/révoquée/expirée pendant le rite","kb_proactive":"Actualisation proactive","kb_proactive_sub":"Le planificateur vérifie la fraîcheur chaque heure","kb_store_title":"Stockage de keybox","kb_store_search":"Rechercher par source…","kb_store_hint":"Appuyez sur actualiser pour charger le catalogue.","kb_store_empty":"Aucun résultat","kb_store_offline":"Catalogue indisponible (hors ligne ?)","kb_store_apply":"Appliquer","kb_store_current":"Active","takr_title":"Keybox fraîche","takr_sub":"Un catalogue des keybox matérielles les plus fraîches. La page intégrée passe la vérification Cloudflare ; la keybox choisie est téléchargée et installée automatiquement.","takr_open":"Ouvrir le catalogue","takr_loading":"Chargement du dépôt…","takr_installing":"Installation de la keybox…","takr_done":"Keybox installée depuis le catalogue","takr_err":"Impossible de récupérer la keybox","takr_offline":"Pas de réseau","takr_hint":"Le lien est à usage unique — rouvrez le dépôt et choisissez une keybox à nouveau.","en_pif_device":"Appareil Pixel","en_pif_device_apply":"Appliquer l'appareil","en_pif_device_reload":"Actualiser la liste","pif_device_auto":"Auto (Pixel aléatoire)","pif_device_hint":"Actualisez la liste, puis choisissez un modèle","pif_sheet_title":"Appareil Pixel","pif_sheet_sub":"KriPIF usurpe le profil du Pixel choisi. “Auto” prend un Pixel récent au hasard à chaque rite.","toast_kb_applied":"Keybox sélectionnée — application","toast_pif_device":"Application du profil d'appareil","toast_loading":"Chargement…","en_title":"Moteur d'attestation","en_auto":"Auto","en_auto_sub":"recommandé","en_teesim_sub":"TEE logiciel","en_ts_sub":"matériel","en_pif_title":"KriPIF","en_pif_model":"Profil d'appareil","en_pif_update":"Mettre à jour l'empreinte","en_auto_title":"Automatisation","en_auto_target":"Ciblage auto. des apps","en_auto_target_sub":"Les nouvelles apps sont protégées automatiquement","en_autopif":"Actualisation auto. de l'empreinte","en_autopif_sub":"Profil Pixel récent une fois par jour","en_scheduler":"Planificateur en arrière-plan","en_scheduler_sub":"Surveille keybox, cibles et empreinte","dv_title":"Appareil","dv_android":"Android","dv_kernel":"Noyau","dv_root":"Root","dv_patch":"Correctif de sécurité","dv_profile":"Profil KriPIF","dv_engine":"Moteur","dv_module":"KRINTEGRITY","dv_diag":"Diagnostics","dv_copy":"Copier","dv_logs":"Journaux","dv_credits":"Confrérie des auteurs","cancel":"Annuler","confirm":"Confirmer","close":"Fermer","run":"Exécuter","st_installed":"installée","st_missing":"absente","st_aosp":"AOSP (à remplacer)","kb_expires_soon":"La keybox expire bientôt —","st_revoked":"révoquée","st_expired":"expirée","st_softban":"soft-ban","st_valid":"saine","st_on":"activé","st_off":"désactivé","st_none":"aucun","st_valid_cert":"valide","st_invalid_cert":"invalide","e_auto":"Auto","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Enregistré","toast_reboot":"Appliqué après redémarrage","toast_copied":"Copié dans le presse-papiers","toast_copyfail":"Échec de la copie","toast_err":"Erreur — voir les journaux","toast_done":"Terminé","toast_nonet":"Pas de réseau","logs_title":"Journal du rite","kb_fresh_title":"keybox récents","kb_fresh_sub":"Jusqu'à 5 des plus récents — touchez pour appliquer.","patch_title":"Correctif de sécurité","patch_spoof":"Falsifier le correctif de sécurité","patch_spoof_sub":"Sinon — le correctif réel de l'appareil","patch_src":"Source de la date","patch_device":"Appareil","patch_device_sub":"build.prop","patch_bulletin":"Bulletin","patch_bulletin_sub":"Pixel récent","patch_synth":"Synthétique","patch_synth_sub":"mois actuel","patch_manual":"Date personnalisée (AAAA-MM-JJ)","patch_apply":"Définir","toast_patch_set":"Correctif défini — application en cours","toast_patch_bad":"Date invalide (AAAA-MM-JJ requis)"},
    "it": {"brand_sub":"Loggia di attestazione","tab_overview":"Panoramica","tab_keybox":"Keybox","tab_engine":"Motore","tab_device":"Dispositivo","rite":"Consacra dispositivo","rite_sub":"Rito d'integrità completo: target · keybox · impronta · patch","rite_running":"Esecuzione del rito…","rite_done":"Rito completato — integrità ripristinata","rite_bg":"Il rito continua in background — aggiorna tra un minuto","rite_stages":["Rito: target…","Rito: keybox…","Rito: impronta…","Rito: patch…","Rito: verifica…"],"hero_loading":"Lettura dello stato…","hero_nobridge":"Apri questa WebUI da un gestore root (KernelSU/Magisk/APatch)","v_strong":"INTEGRITÀ COMPLETA","v_device":"INTEGRITÀ DISPOSITIVO","v_basic":"INTEGRITÀ DI BASE","v_none":"INTEGRITÀ NON PRONTA","d_strong":"STRONG raggiungibile — keybox integro, motore attivo","d_device":"DEVICE pronto — un keybox integro sblocca STRONG","d_basic":"Livello di base; configura keybox e impronta","d_need_pif":"BASIC — keybox integro, ma nessuna impronta. Applica un profilo dispositivo per DEVICE/STRONG","d_none":"Esegui il rito per configurare la protezione","motto":"Il Sigillo del Grande Architetto è autentico — KRINTEGRITY ne è testimone","ov_status":"Stato della protezione","ov_keybox":"Keybox","ov_engine":"Motore di attestazione","ov_pif":"Impronta (KriPIF)","ov_patch":"Patch di sicurezza","ov_updated":"aggiornato","kb_title":"Keybox di attestazione","kb_state":"Stato","kb_source":"Origine","kb_version":"Versione","kb_validity":"Certificato","kb_expires":"Scade","kb_serial":"Seriale №","kb_check":"Verifica","kb_update":"Aggiorna keybox","kb_auto_title":"Automazione keybox","kb_auto_replace":"Sostituzione automatica keybox non integro","kb_auto_replace_sub":"Sostituisci AOSP/revocati/scaduti durante il rito","kb_proactive":"Aggiornamento proattivo","kb_proactive_sub":"Lo scheduler verifica la freschezza ogni ora","kb_store_title":"Archivio keybox","kb_store_search":"Cerca per origine…","kb_store_hint":"Premi aggiorna per caricare il catalogo.","kb_store_empty":"Nessun risultato","kb_store_offline":"Catalogo non disponibile (offline?)","kb_store_apply":"Applica","kb_store_current":"Attivo","takr_title":"Keybox fresco","takr_sub":"Un catalogo dei keybox hardware più freschi. La pagina incorporata supera il controllo Cloudflare; il keybox che scegli viene scaricato e installato automaticamente.","takr_open":"Apri il catalogo","takr_loading":"Caricamento repository…","takr_installing":"Installazione keybox…","takr_done":"Keybox installato dal catalogo","takr_err":"Impossibile recuperare il keybox","takr_offline":"Nessuna rete","takr_hint":"Il link è monouso — riapri il repository e scegli di nuovo un keybox.","en_pif_device":"Dispositivo Pixel","en_pif_device_apply":"Applica dispositivo","en_pif_device_reload":"Aggiorna elenco","pif_device_auto":"Auto (Pixel casuale)","pif_device_hint":"Aggiorna l'elenco, poi scegli un modello","pif_sheet_title":"Dispositivo Pixel","pif_sheet_sub":"KriPIF falsifica il profilo del Pixel scelto. “Auto” sceglie un Pixel fresco casuale a ogni rito.","toast_kb_applied":"Keybox selezionato — applicazione in corso","toast_pif_device":"Applicazione del profilo dispositivo","toast_loading":"Caricamento…","en_title":"Motore di attestazione","en_auto":"Auto","en_auto_sub":"consigliato","en_teesim_sub":"TEE software","en_ts_sub":"hardware","en_pif_title":"KriPIF","en_pif_model":"Profilo dispositivo","en_pif_update":"Aggiorna impronta","en_auto_title":"Automazione","en_auto_target":"Targeting automatico app","en_auto_target_sub":"Le nuove app vengono protette automaticamente","en_autopif":"Aggiornamento automatico impronta","en_autopif_sub":"Profilo Pixel fresco una volta al giorno","en_scheduler":"Scheduler in background","en_scheduler_sub":"Controlla keybox, target e impronta","dv_title":"Dispositivo","dv_android":"Android","dv_kernel":"Kernel","dv_root":"Root","dv_patch":"Patch di sicurezza","dv_profile":"Profilo KriPIF","dv_engine":"Motore","dv_module":"KRINTEGRITY","dv_diag":"Diagnostica","dv_copy":"Copia","dv_logs":"Log","dv_credits":"Confraternita degli autori","cancel":"Annulla","confirm":"Conferma","close":"Chiudi","run":"Esegui","st_installed":"installato","st_missing":"assente","st_aosp":"AOSP (da sostituire)","kb_expires_soon":"Il keybox scade presto —","st_revoked":"revocato","st_expired":"scaduto","st_softban":"soft-ban","st_valid":"integro","st_on":"attivo","st_off":"inattivo","st_none":"nessuno","st_valid_cert":"valido","st_invalid_cert":"non valido","e_auto":"Auto","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Salvato","toast_reboot":"Applicato dopo il riavvio","toast_copied":"Copiato negli appunti","toast_copyfail":"Copia non riuscita","toast_err":"Errore — consulta i log","toast_done":"Fatto","toast_nonet":"Nessuna rete","logs_title":"Registro del rito","kb_fresh_title":"keybox recenti","kb_fresh_sub":"Fino a 5 tra i più recenti — tocca per applicare.","patch_title":"Patch di sicurezza","patch_spoof":"Falsificare la patch di sicurezza","patch_spoof_sub":"Altrimenti — la patch reale del dispositivo","patch_src":"Origine della data","patch_device":"Dispositivo","patch_device_sub":"build.prop","patch_bulletin":"Bollettino","patch_bulletin_sub":"Pixel recente","patch_synth":"Sintetico","patch_synth_sub":"mese corrente","patch_manual":"Data personalizzata (AAAA-MM-GG)","patch_apply":"Imposta","toast_patch_set":"Patch impostata — applicazione in corso","toast_patch_bad":"Data non valida (serve AAAA-MM-GG)"},
    "pt": {"brand_sub":"Loja de atestação","tab_overview":"Visão geral","tab_keybox":"Keybox","tab_engine":"Motor","tab_device":"Dispositivo","rite":"Consagrar dispositivo","rite_sub":"Rito de integridade completo: alvos · keybox · impressão digital · patch","rite_running":"Executando o rito…","rite_done":"Rito concluído — integridade restaurada","rite_bg":"O rito continua em segundo plano — atualize em um minuto","rite_stages":["Rito: alvos…","Rito: keybox…","Rito: impressão digital…","Rito: patch…","Rito: verificação…"],"hero_loading":"Lendo o estado…","hero_nobridge":"Abra esta WebUI a partir de um gerenciador root (KernelSU/Magisk/APatch)","v_strong":"INTEGRIDADE TOTAL","v_device":"INTEGRIDADE DO DISPOSITIVO","v_basic":"INTEGRIDADE BÁSICA","v_none":"INTEGRIDADE NÃO PRONTA","d_strong":"STRONG acessível — keybox íntegro, motor ativo","d_device":"DEVICE pronto — um keybox íntegro desbloqueia STRONG","d_basic":"Nível básico; configure keybox e impressão digital","d_need_pif":"BASIC — keybox íntegro, mas sem impressão digital. Aplique um perfil de dispositivo para DEVICE/STRONG","d_none":"Execute o rito para configurar a proteção","motto":"O Selo do Grande Arquiteto é verdadeiro — KRINTEGRITY dá testemunho","ov_status":"Estado da proteção","ov_keybox":"Keybox","ov_engine":"Motor de atestação","ov_pif":"Impressão digital (KriPIF)","ov_patch":"Patch de segurança","ov_updated":"atualizado","kb_title":"Keybox de atestação","kb_state":"Estado","kb_source":"Origem","kb_version":"Versão","kb_validity":"Certificado","kb_expires":"Expira","kb_serial":"Série №","kb_check":"Verificar","kb_update":"Atualizar keybox","kb_auto_title":"Automação de keybox","kb_auto_replace":"Substituir keybox não íntegro automaticamente","kb_auto_replace_sub":"Trocar AOSP/revogados/expirados durante o rito","kb_proactive":"Atualização proativa","kb_proactive_sub":"O agendador verifica o frescor a cada hora","kb_store_title":"Armazenamento de keybox","kb_store_search":"Pesquisar por origem…","kb_store_hint":"Pressione atualizar para carregar o catálogo.","kb_store_empty":"Nada encontrado","kb_store_offline":"Catálogo indisponível (offline?)","kb_store_apply":"Aplicar","kb_store_current":"Ativo","takr_title":"Keybox fresco","takr_sub":"Um catálogo dos keybox de hardware mais frescos. A página incorporada supera a verificação do Cloudflare; o keybox que você escolher é baixado e instalado automaticamente.","takr_open":"Abrir catálogo","takr_loading":"Carregando repositório…","takr_installing":"Instalando keybox…","takr_done":"Keybox instalado a partir do catálogo","takr_err":"Não foi possível obter o keybox","takr_offline":"Sem rede","takr_hint":"O link é de uso único — reabra o repositório e escolha um keybox novamente.","en_pif_device":"Dispositivo Pixel","en_pif_device_apply":"Aplicar dispositivo","en_pif_device_reload":"Atualizar lista","pif_device_auto":"Auto (Pixel aleatório)","pif_device_hint":"Atualize a lista e escolha um modelo","pif_sheet_title":"Dispositivo Pixel","pif_sheet_sub":"O KriPIF falsifica o perfil do Pixel escolhido. “Auto” escolhe um Pixel fresco aleatório a cada rito.","toast_kb_applied":"Keybox selecionado — aplicando","toast_pif_device":"Aplicando perfil de dispositivo","toast_loading":"Carregando…","en_title":"Motor de atestação","en_auto":"Auto","en_auto_sub":"recomendado","en_teesim_sub":"TEE de software","en_ts_sub":"hardware","en_pif_title":"KriPIF","en_pif_model":"Perfil de dispositivo","en_pif_update":"Atualizar impressão digital","en_auto_title":"Automação","en_auto_target":"Alvos automáticos de apps","en_auto_target_sub":"Os novos apps são protegidos automaticamente","en_autopif":"Atualização automática de impressão digital","en_autopif_sub":"Perfil Pixel fresco uma vez por dia","en_scheduler":"Agendador em segundo plano","en_scheduler_sub":"Monitora keybox, alvos e impressão digital","dv_title":"Dispositivo","dv_android":"Android","dv_kernel":"Kernel","dv_root":"Root","dv_patch":"Patch de segurança","dv_profile":"Perfil KriPIF","dv_engine":"Motor","dv_module":"KRINTEGRITY","dv_diag":"Diagnóstico","dv_copy":"Copiar","dv_logs":"Registros","dv_credits":"Irmandade dos autores","cancel":"Cancelar","confirm":"Confirmar","close":"Fechar","run":"Executar","st_installed":"instalado","st_missing":"ausente","st_aosp":"AOSP (substituir)","kb_expires_soon":"O keybox expira em breve —","st_revoked":"revogado","st_expired":"expirado","st_softban":"soft-ban","st_valid":"íntegro","st_on":"ativo","st_off":"inativo","st_none":"nenhum","st_valid_cert":"válido","st_invalid_cert":"inválido","e_auto":"Auto","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Salvo","toast_reboot":"Aplicado após o reinício","toast_copied":"Copiado para a área de transferência","toast_copyfail":"Falha ao copiar","toast_err":"Erro — consulte os registros","toast_done":"Concluído","toast_nonet":"Sem rede","logs_title":"Registro do rito","kb_fresh_title":"keybox recentes","kb_fresh_sub":"Até 5 dos mais recentes — toque para aplicar.","patch_title":"Patch de segurança","patch_spoof":"Falsificar o patch de segurança","patch_spoof_sub":"Caso contrário — o patch real do dispositivo","patch_src":"Origem da data","patch_device":"Dispositivo","patch_device_sub":"build.prop","patch_bulletin":"Boletim","patch_bulletin_sub":"Pixel recente","patch_synth":"Sintético","patch_synth_sub":"mês atual","patch_manual":"Data própria (AAAA-MM-DD)","patch_apply":"Definir","toast_patch_set":"Patch definido — aplicando","toast_patch_bad":"Data inválida (requer AAAA-MM-DD)"},
    "tr": {"brand_sub":"Tasdik Locası","tab_overview":"Özet","tab_keybox":"Keybox","tab_engine":"Motor","tab_device":"Cihaz","rite":"Cihazı kutsa","rite_sub":"Tam bütünlük ayini: hedefler · keybox · parmak izi · yama","rite_running":"Ayin yürütülüyor…","rite_done":"Ayin tamam — bütünlük geri yüklendi","rite_bg":"Ayin arka planda sürüyor — bir dakika sonra yenileyin","rite_stages":["Ayin: hedefler…","Ayin: keybox…","Ayin: parmak izi…","Ayin: yama…","Ayin: doğrula…"],"hero_loading":"Durum okunuyor…","hero_nobridge":"Bu WebUI'yi bir root yöneticisinden açın (KernelSU/Magisk/APatch)","v_strong":"TAM BÜTÜNLÜK","v_device":"CİHAZ BÜTÜNLÜĞÜ","v_basic":"TEMEL BÜTÜNLÜK","v_none":"BÜTÜNLÜK HAZIR DEĞİL","d_strong":"STRONG erişilebilir — keybox sağlıklı, motor etkin","d_device":"DEVICE hazır — sağlıklı bir keybox STRONG'u açar","d_basic":"Temel seviye; keybox ve parmak izini ayarlayın","d_need_pif":"BASIC — keybox sağlıklı ama parmak izi yok. DEVICE/STRONG için bir cihaz profili uygulayın","d_none":"Korumayı yapılandırmak için ayini çalıştırın","motto":"Ulu Mimar’ın Mührü gerçektir — KRINTEGRITY tanıklık eder","ov_status":"Koruma durumu","ov_keybox":"Keybox","ov_engine":"Tasdik motoru","ov_pif":"Parmak izi (KriPIF)","ov_patch":"Güvenlik yaması","ov_updated":"güncellendi","kb_title":"Tasdik keybox","kb_state":"Durum","kb_source":"Kaynak","kb_version":"Sürüm","kb_validity":"Sertifika","kb_expires":"Bitiş","kb_serial":"Seri №","kb_check":"Denetle","kb_update":"Keybox'ı güncelle","kb_auto_title":"Keybox otomasyonu","kb_auto_replace":"Sağlıksız keybox'ı otomatik değiştir","kb_auto_replace_sub":"Ayin sırasında AOSP/iptal/süresi dolmuş olanı değiştir","kb_proactive":"Proaktif yenileme","kb_proactive_sub":"Zamanlayıcı tazeliği saatlik denetler","kb_store_title":"Keybox deposu","kb_store_search":"Kaynağa göre ara…","kb_store_hint":"Kataloğu yüklemek için yenileyin.","kb_store_empty":"Bir şey bulunamadı","kb_store_offline":"Katalog kullanılamıyor (çevrimdışı?)","kb_store_apply":"Uygula","kb_store_current":"Etkin","takr_title":"Taze keybox","takr_sub":"En taze donanım keybox'larının kataloğu. Gömülü sayfa Cloudflare kontrolünü geçer; seçtiğiniz keybox otomatik indirilip kurulur.","takr_open":"Kataloğu aç","takr_loading":"Depo yükleniyor…","takr_installing":"Keybox kuruluyor…","takr_done":"Keybox katalogdan kuruldu","takr_err":"Keybox alınamadı","takr_offline":"Ağ yok","takr_hint":"Bağlantı tek kullanımlıktır — depoyu yeniden açıp yeni bir keybox seçin.","en_pif_device":"Pixel cihazı","en_pif_device_apply":"Cihazı uygula","en_pif_device_reload":"Listeyi yenile","pif_device_auto":"Otomatik (rastgele Pixel)","pif_device_hint":"Listeyi yenileyin, sonra bir model seçin","pif_sheet_title":"Pixel cihazı","pif_sheet_sub":"KriPIF, seçilen Pixel'in profilini taklit eder. “Otomatik” her ayinde rastgele taze bir Pixel seçer.","toast_kb_applied":"Keybox seçildi — uygulanıyor","toast_pif_device":"Cihaz profili uygulanıyor","toast_loading":"Yükleniyor…","en_title":"Tasdik motoru","en_auto":"Otomatik","en_auto_sub":"önerilir","en_teesim_sub":"yazılım TEE","en_ts_sub":"donanım","en_pif_title":"KriPIF","en_pif_model":"Cihaz profili","en_pif_update":"Parmak izini güncelle","en_auto_title":"Otomasyon","en_auto_target":"Otomatik uygulama hedefleme","en_auto_target_sub":"Yeni uygulamalar otomatik korunur","en_autopif":"Otomatik parmak izi yenileme","en_autopif_sub":"Günde bir taze Pixel profili","en_scheduler":"Arka plan zamanlayıcı","en_scheduler_sub":"Keybox, hedefler ve parmak izini izler","dv_title":"Cihaz","dv_android":"Android","dv_kernel":"Çekirdek","dv_root":"Root","dv_patch":"Güvenlik yaması","dv_profile":"KriPIF profili","dv_engine":"Motor","dv_module":"KRINTEGRITY","dv_diag":"Tanılama","dv_copy":"Kopyala","dv_logs":"Günlükler","dv_credits":"Yazarlar kardeşliği","cancel":"İptal","confirm":"Onayla","close":"Kapat","run":"Çalıştır","st_installed":"kurulu","st_missing":"yok","st_aosp":"AOSP (değiştir)","kb_expires_soon":"Keybox yakında sona eriyor —","st_revoked":"iptal edildi","st_expired":"süresi doldu","st_softban":"yumuşak yasak","st_valid":"sağlıklı","st_on":"açık","st_off":"kapalı","st_none":"yok","st_valid_cert":"geçerli","st_invalid_cert":"geçersiz","e_auto":"Otomatik","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Kaydedildi","toast_reboot":"Yeniden başlatmadan sonra uygulanır","toast_copied":"Panoya kopyalandı","toast_copyfail":"Kopyalama başarısız","toast_err":"Hata — günlüklere bakın","toast_done":"Tamam","toast_nonet":"Ağ yok","logs_title":"Ayin günlüğü","kb_fresh_title":"Taze keybox","kb_fresh_sub":"En taze 5 tanesi — uygulamak için dokunun.","patch_title":"Güvenlik yaması","patch_spoof":"Güvenlik yamasını taklit et","patch_spoof_sub":"Aksi hâlde cihazın gerçek yaması","patch_src":"Tarih kaynağı","patch_device":"Cihaz","patch_device_sub":"build.prop","patch_bulletin":"Bülten","patch_bulletin_sub":"güncel Pixel","patch_synth":"Sentetik","patch_synth_sub":"geçerli ay","patch_manual":"Özel tarih (YYYY-AA-GG)","patch_apply":"Ayarla","toast_patch_set":"Yama ayarlandı — uygulanıyor","toast_patch_bad":"Geçersiz tarih (YYYY-AA-GG gerekir)"},
    "id": {"brand_sub":"Loji Atestasi","tab_overview":"Ringkasan","tab_keybox":"Keybox","tab_engine":"Mesin","tab_device":"Perangkat","rite":"Sucikan perangkat","rite_sub":"Ritus integritas penuh: target · keybox · sidik jari · patch","rite_running":"Menjalankan ritus…","rite_done":"Ritus selesai — integritas dipulihkan","rite_bg":"Ritus berlanjut di latar — segarkan satu menit lagi","rite_stages":["Ritus: target…","Ritus: keybox…","Ritus: sidik jari…","Ritus: patch…","Ritus: verifikasi…"],"hero_loading":"Membaca status…","hero_nobridge":"Buka WebUI ini dari pengelola root (KernelSU/Magisk/APatch)","v_strong":"INTEGRITAS PENUH","v_device":"INTEGRITAS PERANGKAT","v_basic":"INTEGRITAS DASAR","v_none":"INTEGRITAS BELUM SIAP","d_strong":"STRONG terjangkau — keybox sehat, mesin aktif","d_device":"DEVICE siap — keybox sehat membuka STRONG","d_basic":"Tingkat dasar; siapkan keybox dan sidik jari","d_need_pif":"BASIC — keybox sehat, tapi tanpa sidik jari. Terapkan profil perangkat untuk DEVICE/STRONG","d_none":"Jalankan ritus untuk mengatur perlindungan","motto":"Segel Sang Arsitek Agung sejati — KRINTEGRITY menjadi saksi","ov_status":"Status perlindungan","ov_keybox":"Keybox","ov_engine":"Mesin atestasi","ov_pif":"Sidik jari (KriPIF)","ov_patch":"Patch keamanan","ov_updated":"diperbarui","kb_title":"Keybox atestasi","kb_state":"Status","kb_source":"Sumber","kb_version":"Versi","kb_validity":"Sertifikat","kb_expires":"Kedaluwarsa","kb_serial":"Seri №","kb_check":"Periksa","kb_update":"Perbarui keybox","kb_auto_title":"Otomatisasi keybox","kb_auto_replace":"Ganti otomatis keybox tak sehat","kb_auto_replace_sub":"Tukar AOSP/dicabut/kedaluwarsa saat ritus","kb_proactive":"Penyegaran proaktif","kb_proactive_sub":"Penjadwal memeriksa kesegaran tiap jam","kb_store_title":"Penyimpanan keybox","kb_store_search":"Cari berdasarkan sumber…","kb_store_hint":"Tekan segarkan untuk memuat katalog.","kb_store_empty":"Tidak ada yang ditemukan","kb_store_offline":"Katalog tak tersedia (luring?)","kb_store_apply":"Terapkan","kb_store_current":"Aktif","takr_title":"Keybox segar","takr_sub":"Katalog keybox perangkat keras tersegar. Halaman tertanam melewati pemeriksaan Cloudflare; keybox yang Anda pilih diunduh dan dipasang otomatis.","takr_open":"Buka katalog","takr_loading":"Memuat repositori…","takr_installing":"Memasang keybox…","takr_done":"Keybox dipasang dari katalog","takr_err":"Gagal mengambil keybox","takr_offline":"Tak ada jaringan","takr_hint":"Tautan sekali pakai — buka ulang repositori dan pilih keybox lagi.","en_pif_device":"Perangkat Pixel","en_pif_device_apply":"Terapkan perangkat","en_pif_device_reload":"Segarkan daftar","pif_device_auto":"Otomatis (Pixel acak)","pif_device_hint":"Segarkan daftar, lalu pilih model","pif_sheet_title":"Perangkat Pixel","pif_sheet_sub":"KriPIF memalsukan profil Pixel terpilih. “Otomatis” memilih Pixel segar acak di tiap ritus.","toast_kb_applied":"Keybox dipilih — menerapkan","toast_pif_device":"Menerapkan profil perangkat","toast_loading":"Memuat…","en_title":"Mesin atestasi","en_auto":"Otomatis","en_auto_sub":"disarankan","en_teesim_sub":"TEE perangkat lunak","en_ts_sub":"perangkat keras","en_pif_title":"KriPIF","en_pif_model":"Profil perangkat","en_pif_update":"Perbarui sidik jari","en_auto_title":"Otomatisasi","en_auto_target":"Penargetan aplikasi otomatis","en_auto_target_sub":"Aplikasi baru dilindungi otomatis","en_autopif":"Penyegaran sidik jari otomatis","en_autopif_sub":"Profil Pixel segar sekali sehari","en_scheduler":"Penjadwal latar","en_scheduler_sub":"Mengawasi keybox, target, dan sidik jari","dv_title":"Perangkat","dv_android":"Android","dv_kernel":"Kernel","dv_root":"Root","dv_patch":"Patch keamanan","dv_profile":"Profil KriPIF","dv_engine":"Mesin","dv_module":"KRINTEGRITY","dv_diag":"Diagnostik","dv_copy":"Salin","dv_logs":"Log","dv_credits":"Persaudaraan penulis","cancel":"Batal","confirm":"Konfirmasi","close":"Tutup","run":"Jalankan","st_installed":"terpasang","st_missing":"hilang","st_aosp":"AOSP (ganti)","kb_expires_soon":"Keybox segera kedaluwarsa —","st_revoked":"dicabut","st_expired":"kedaluwarsa","st_softban":"larangan lunak","st_valid":"sehat","st_on":"nyala","st_off":"mati","st_none":"tidak ada","st_valid_cert":"valid","st_invalid_cert":"tidak valid","e_auto":"Otomatis","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Tersimpan","toast_reboot":"Diterapkan setelah boot ulang","toast_copied":"Disalin ke papan klip","toast_copyfail":"Gagal menyalin","toast_err":"Kesalahan — lihat log","toast_done":"Selesai","toast_nonet":"Tak ada jaringan","logs_title":"Log ritus","kb_fresh_title":"Keybox terbaru","kb_fresh_sub":"Hingga 5 yang terbaru — ketuk untuk menerapkan.","patch_title":"Patch keamanan","patch_spoof":"Palsukan patch keamanan","patch_spoof_sub":"Jika tidak, pakai patch asli perangkat","patch_src":"Sumber tanggal","patch_device":"Perangkat","patch_device_sub":"build.prop","patch_bulletin":"Buletin","patch_bulletin_sub":"Pixel terbaru","patch_synth":"Sintetis","patch_synth_sub":"bulan ini","patch_manual":"Tanggal khusus (YYYY-MM-DD)","patch_apply":"Atur","toast_patch_set":"Patch diatur — menerapkan","toast_patch_bad":"Tanggal tidak valid (perlu YYYY-MM-DD)"},
    "vi": {"brand_sub":"Hội quán Chứng thực","tab_overview":"Tổng quan","tab_keybox":"Keybox","tab_engine":"Động cơ","tab_device":"Thiết bị","rite":"Thánh hiến thiết bị","rite_sub":"Nghi lễ toàn vẹn đầy đủ: mục tiêu · keybox · vân tay · bản vá","rite_running":"Đang thực hiện nghi lễ…","rite_done":"Hoàn tất nghi lễ — đã khôi phục toàn vẹn","rite_bg":"Nghi lễ tiếp tục chạy nền — làm mới sau một phút","rite_stages":["Nghi lễ: mục tiêu…","Nghi lễ: keybox…","Nghi lễ: vân tay…","Nghi lễ: bản vá…","Nghi lễ: xác minh…"],"hero_loading":"Đang đọc trạng thái…","hero_nobridge":"Hãy mở WebUI này từ trình quản lý root (KernelSU/Magisk/APatch)","v_strong":"TOÀN VẸN ĐẦY ĐỦ","v_device":"TOÀN VẸN DEVICE","v_basic":"TOÀN VẸN BASIC","v_none":"TOÀN VẸN CHƯA SẴN SÀNG","d_strong":"Đạt được STRONG — keybox khỏe mạnh, động cơ hoạt động","d_device":"DEVICE sẵn sàng — keybox khỏe mạnh sẽ mở khóa STRONG","d_basic":"Mức cơ bản; hãy thiết lập keybox và vân tay","d_need_pif":"BASIC — keybox khỏe mạnh, nhưng chưa có vân tay. Hãy áp dụng hồ sơ thiết bị để đạt DEVICE/STRONG","d_none":"Hãy chạy nghi lễ để cấu hình bảo vệ","motto":"Ấn của Vị Kiến Trúc Sư Vĩ Đại là chân thật — KRINTEGRITY chứng thực","ov_status":"Trạng thái bảo vệ","ov_keybox":"Keybox","ov_engine":"Động cơ chứng thực","ov_pif":"Vân tay (KriPIF)","ov_patch":"Bản vá bảo mật","ov_updated":"đã cập nhật","kb_title":"Keybox chứng thực","kb_state":"Trạng thái","kb_source":"Nguồn","kb_version":"Phiên bản","kb_validity":"Chứng chỉ","kb_expires":"Hết hạn","kb_serial":"Số sê-ri №","kb_check":"Kiểm tra","kb_update":"Cập nhật keybox","kb_auto_title":"Tự động hóa keybox","kb_auto_replace":"Tự thay keybox lỗi","kb_auto_replace_sub":"Thay loại AOSP/bị thu hồi/hết hạn khi làm nghi lễ","kb_proactive":"Làm mới chủ động","kb_proactive_sub":"Bộ lập lịch kiểm tra độ mới mỗi giờ","kb_store_title":"Kho keybox","kb_store_search":"Tìm theo nguồn…","kb_store_hint":"Nhấn làm mới để tải danh mục.","kb_store_empty":"Không tìm thấy gì","kb_store_offline":"Danh mục không khả dụng (ngoại tuyến?)","kb_store_apply":"Áp dụng","kb_store_current":"Đang dùng","takr_title":"Keybox mới","takr_sub":"Danh mục những keybox phần cứng mới nhất. Trang nhúng tự vượt kiểm tra Cloudflare; keybox bạn chọn sẽ được tự động tải về và cài đặt.","takr_open":"Mở danh mục","takr_loading":"Đang tải kho…","takr_installing":"Đang cài keybox…","takr_done":"Đã cài keybox từ danh mục","takr_err":"Không thể tải keybox","takr_offline":"Không có mạng","takr_hint":"Liên kết chỉ dùng một lần — hãy mở lại kho và chọn keybox lần nữa.","en_pif_device":"Thiết bị Pixel","en_pif_device_apply":"Áp dụng thiết bị","en_pif_device_reload":"Làm mới danh sách","pif_device_auto":"Tự động (Pixel ngẫu nhiên)","pif_device_hint":"Làm mới danh sách rồi chọn một mẫu","pif_sheet_title":"Thiết bị Pixel","pif_sheet_sub":"KriPIF giả lập hồ sơ của Pixel đã chọn. “Tự động” chọn một Pixel mới ngẫu nhiên trong mỗi nghi lễ.","toast_kb_applied":"Đã chọn keybox — đang áp dụng","toast_pif_device":"Đang áp dụng hồ sơ thiết bị","toast_loading":"Đang tải…","en_title":"Động cơ chứng thực","en_auto":"Tự động","en_auto_sub":"khuyên dùng","en_teesim_sub":"TEE phần mềm","en_ts_sub":"phần cứng","en_pif_title":"KriPIF","en_pif_model":"Hồ sơ thiết bị","en_pif_update":"Cập nhật vân tay","en_auto_title":"Tự động hóa","en_auto_target":"Tự nhắm ứng dụng","en_auto_target_sub":"Ứng dụng mới được bảo vệ tự động","en_autopif":"Tự làm mới vân tay","en_autopif_sub":"Hồ sơ Pixel mới mỗi ngày một lần","en_scheduler":"Bộ lập lịch chạy nền","en_scheduler_sub":"Theo dõi keybox, mục tiêu và vân tay","dv_title":"Thiết bị","dv_android":"Android","dv_kernel":"Nhân","dv_root":"Root","dv_patch":"Bản vá bảo mật","dv_profile":"Hồ sơ KriPIF","dv_engine":"Động cơ","dv_module":"KRINTEGRITY","dv_diag":"Chẩn đoán","dv_copy":"Sao chép","dv_logs":"Nhật ký","dv_credits":"Hội huynh đệ tác giả","cancel":"Hủy","confirm":"Xác nhận","close":"Đóng","run":"Chạy","st_installed":"đã cài","st_missing":"thiếu","st_aosp":"AOSP (thay)","kb_expires_soon":"Keybox sắp hết hạn —","st_revoked":"bị thu hồi","st_expired":"hết hạn","st_softban":"cấm mềm","st_valid":"khỏe mạnh","st_on":"bật","st_off":"tắt","st_none":"không","st_valid_cert":"hợp lệ","st_invalid_cert":"không hợp lệ","e_auto":"Tự động","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"Đã lưu","toast_reboot":"Áp dụng sau khi khởi động lại","toast_copied":"Đã sao chép vào bộ nhớ tạm","toast_copyfail":"Sao chép thất bại","toast_err":"Lỗi — xem nhật ký","toast_done":"Xong","toast_nonet":"Không có mạng","logs_title":"Nhật ký nghi lễ","kb_fresh_title":"Keybox mới nhất","kb_fresh_sub":"Tối đa 5 cái mới nhất — nhấn để áp dụng.","patch_title":"Bản vá bảo mật","patch_spoof":"Giả mạo bản vá bảo mật","patch_spoof_sub":"Nếu không, dùng bản vá thật của thiết bị","patch_src":"Nguồn ngày","patch_device":"Thiết bị","patch_device_sub":"build.prop","patch_bulletin":"Bản tin","patch_bulletin_sub":"Pixel mới nhất","patch_synth":"Tổng hợp","patch_synth_sub":"tháng này","patch_manual":"Ngày tùy chỉnh (YYYY-MM-DD)","patch_apply":"Đặt","toast_patch_set":"Đã đặt bản vá — đang áp dụng","toast_patch_bad":"Ngày không hợp lệ (cần YYYY-MM-DD)"},
    "ja": {"brand_sub":"認証ロッジ","tab_overview":"概要","tab_keybox":"Keybox","tab_engine":"エンジン","tab_device":"デバイス","rite":"デバイスを聖別","rite_sub":"完全な整合性の儀式：対象 · keybox · 指紋 · パッチ","rite_running":"儀式を実行中…","rite_done":"儀式完了 — 整合性を回復","rite_bg":"儀式はバックグラウンドで継続中 — 1分後に更新","rite_stages":["儀式：対象…","儀式：keybox…","儀式：指紋…","儀式：パッチ…","儀式：検証…"],"hero_loading":"状態を読み込み中…","hero_nobridge":"このWebUIをroot管理ツール（KernelSU/Magisk/APatch）から開いてください","v_strong":"完全整合性","v_device":"DEVICE 整合性","v_basic":"BASIC 整合性","v_none":"整合性 未準備","d_strong":"STRONG 到達可能 — keybox 正常、エンジン稼働中","d_device":"DEVICE 準備完了 — 正常な keybox で STRONG を解放","d_basic":"基本レベル。keybox と指紋を設定してください","d_need_pif":"BASIC — keybox は正常ですが指紋がありません。DEVICE/STRONG にはデバイスプロファイルを適用","d_none":"儀式を実行して保護を設定","motto":"大いなる建築家の印は真なり — KRINTEGRITY が証す","ov_status":"保護の状態","ov_keybox":"Keybox","ov_engine":"認証エンジン","ov_pif":"指紋（KriPIF）","ov_patch":"セキュリティパッチ","ov_updated":"更新済み","kb_title":"認証 keybox","kb_state":"状態","kb_source":"ソース","kb_version":"バージョン","kb_validity":"証明書","kb_expires":"有効期限","kb_serial":"シリアル №","kb_check":"確認","kb_update":"keybox を更新","kb_auto_title":"keybox の自動化","kb_auto_replace":"異常な keybox を自動交換","kb_auto_replace_sub":"儀式中に AOSP/失効/期限切れを交換","kb_proactive":"予防的更新","kb_proactive_sub":"スケジューラが毎時鮮度を確認","kb_store_title":"keybox ストレージ","kb_store_search":"ソースで検索…","kb_store_hint":"更新を押してカタログを読み込みます。","kb_store_empty":"見つかりません","kb_store_offline":"カタログを利用できません（オフライン？）","kb_store_apply":"適用","kb_store_current":"使用中","takr_title":"新しい keybox","takr_sub":"最も新しいハードウェア keybox のカタログ。埋め込みページが Cloudflare チェックを突破し、選んだ keybox が自動でダウンロード・インストールされます。","takr_open":"カタログを開く","takr_loading":"リポジトリを読み込み中…","takr_installing":"keybox をインストール中…","takr_done":"カタログから keybox をインストールしました","takr_err":"keybox を取得できませんでした","takr_offline":"ネットワークなし","takr_hint":"リンクは一度限り — リポジトリを開き直して keybox を選び直してください。","en_pif_device":"Pixel デバイス","en_pif_device_apply":"デバイスを適用","en_pif_device_reload":"一覧を更新","pif_device_auto":"自動（ランダムな Pixel）","pif_device_hint":"一覧を更新してからモデルを選択","pif_sheet_title":"Pixel デバイス","pif_sheet_sub":"KriPIF は選んだ Pixel のプロファイルを偽装します。“自動” は儀式ごとにランダムで新しい Pixel を選びます。","toast_kb_applied":"keybox を選択 — 適用中","toast_pif_device":"デバイスプロファイルを適用中","toast_loading":"読み込み中…","en_title":"認証エンジン","en_auto":"自動","en_auto_sub":"推奨","en_teesim_sub":"ソフトウェア TEE","en_ts_sub":"ハードウェア","en_pif_title":"KriPIF","en_pif_model":"デバイスプロファイル","en_pif_update":"指紋を更新","en_auto_title":"自動化","en_auto_target":"アプリの自動ターゲット","en_auto_target_sub":"新しいアプリを自動で保護","en_autopif":"指紋を自動更新","en_autopif_sub":"1日1回、新しい Pixel プロファイル","en_scheduler":"バックグラウンドスケジューラ","en_scheduler_sub":"keybox・対象・指紋を監視","dv_title":"デバイス","dv_android":"Android","dv_kernel":"カーネル","dv_root":"Root","dv_patch":"セキュリティパッチ","dv_profile":"KriPIF プロファイル","dv_engine":"エンジン","dv_module":"KRINTEGRITY","dv_diag":"診断","dv_copy":"コピー","dv_logs":"ログ","dv_credits":"著者の同胞団","cancel":"キャンセル","confirm":"確認","close":"閉じる","run":"実行","st_installed":"インストール済み","st_missing":"欠落","st_aosp":"AOSP（要交換）","kb_expires_soon":"keybox はまもなく期限切れ —","st_revoked":"失効","st_expired":"期限切れ","st_softban":"ソフトバン","st_valid":"正常","st_on":"オン","st_off":"オフ","st_none":"なし","st_valid_cert":"有効","st_invalid_cert":"無効","e_auto":"自動","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"保存しました","toast_reboot":"再起動後に適用","toast_copied":"クリップボードにコピーしました","toast_copyfail":"コピーに失敗しました","toast_err":"エラー — ログを確認","toast_done":"完了","toast_nonet":"ネットワークなし","logs_title":"儀式のログ","kb_fresh_title":"最新の keybox","kb_fresh_sub":"最新5件まで — タップで適用。","patch_title":"セキュリティパッチ","patch_spoof":"セキュリティパッチを偽装","patch_spoof_sub":"無効時は端末の実際のパッチを使用","patch_src":"日付のソース","patch_device":"端末","patch_device_sub":"build.prop","patch_bulletin":"公報","patch_bulletin_sub":"最新 Pixel","patch_synth":"合成","patch_synth_sub":"今月","patch_manual":"任意の日付 (YYYY-MM-DD)","patch_apply":"設定","toast_patch_set":"パッチを設定 — 適用中","toast_patch_bad":"無効な日付（YYYY-MM-DD が必要）"},
    "ko": {"brand_sub":"증명 롯지","tab_overview":"개요","tab_keybox":"keybox","tab_engine":"엔진","tab_device":"기기","rite":"기기 봉헌","rite_sub":"전체 무결성 의식: 대상 · keybox · 지문 · 패치","rite_running":"의식 진행 중…","rite_done":"의식 완료 — 무결성 복원됨","rite_bg":"의식이 백그라운드에서 계속됩니다 — 잠시 후 새로고침","rite_stages":["의식: 대상…","의식: keybox…","의식: 지문…","의식: 패치…","의식: 검증…"],"hero_loading":"상태 읽는 중…","hero_nobridge":"루트 관리자(KernelSU/Magisk/APatch)에서 이 WebUI를 여세요","v_strong":"완전 무결성","v_device":"DEVICE 무결성","v_basic":"BASIC 무결성","v_none":"무결성 준비 안 됨","d_strong":"STRONG 도달 가능 — keybox 정상, 엔진 활성","d_device":"DEVICE 준비됨 — 정상 keybox가 STRONG을 엽니다","d_basic":"기본 단계; keybox와 지문을 설정하세요","d_need_pif":"BASIC — keybox 정상, 지문 없음. DEVICE/STRONG을 위해 기기 프로필을 적용하세요","d_none":"보호를 설정하려면 의식을 실행하세요","motto":"위대한 건축가의 인장은 참되다 — KRINTEGRITY가 증언한다","ov_status":"보호 상태","ov_keybox":"keybox","ov_engine":"증명 엔진","ov_pif":"지문 (KriPIF)","ov_patch":"보안 패치","ov_updated":"업데이트됨","kb_title":"증명 keybox","kb_state":"상태","kb_source":"출처","kb_version":"버전","kb_validity":"인증서","kb_expires":"만료","kb_serial":"일련번호 №","kb_check":"확인","kb_update":"keybox 업데이트","kb_auto_title":"keybox 자동화","kb_auto_replace":"비정상 keybox 자동 교체","kb_auto_replace_sub":"의식 중 AOSP/폐기/만료 교체","kb_proactive":"선제적 갱신","kb_proactive_sub":"스케줄러가 매시간 최신성 확인","kb_store_title":"keybox 저장소","kb_store_search":"출처로 검색…","kb_store_hint":"새로고침을 눌러 카탈로그를 불러오세요.","kb_store_empty":"결과 없음","kb_store_offline":"카탈로그 사용 불가 (오프라인?)","kb_store_apply":"적용","kb_store_current":"활성","takr_title":"최신 keybox","takr_sub":"가장 최신의 하드웨어 keybox 카탈로그. 내장 페이지가 Cloudflare 검사를 통과하고, 선택한 keybox가 자동으로 다운로드·설치됩니다.","takr_open":"카탈로그 열기","takr_loading":"저장소 불러오는 중…","takr_installing":"keybox 설치 중…","takr_done":"카탈로그에서 keybox 설치됨","takr_err":"keybox를 가져올 수 없음","takr_offline":"네트워크 없음","takr_hint":"링크는 일회용입니다 — 저장소를 다시 열어 keybox를 다시 선택하세요.","en_pif_device":"Pixel 기기","en_pif_device_apply":"기기 적용","en_pif_device_reload":"목록 새로고침","pif_device_auto":"자동 (무작위 Pixel)","pif_device_hint":"목록을 새로고침한 뒤 모델을 선택하세요","pif_sheet_title":"Pixel 기기","pif_sheet_sub":"KriPIF가 선택한 Pixel의 프로필을 위장합니다. “자동”은 의식마다 무작위 최신 Pixel을 선택합니다.","toast_kb_applied":"keybox 선택됨 — 적용 중","toast_pif_device":"기기 프로필 적용 중","toast_loading":"불러오는 중…","en_title":"증명 엔진","en_auto":"자동","en_auto_sub":"권장","en_teesim_sub":"소프트웨어 TEE","en_ts_sub":"하드웨어","en_pif_title":"KriPIF","en_pif_model":"기기 프로필","en_pif_update":"지문 업데이트","en_auto_title":"자동화","en_auto_target":"앱 자동 타겟팅","en_auto_target_sub":"새 앱이 자동으로 보호됩니다","en_autopif":"지문 자동 갱신","en_autopif_sub":"하루에 한 번 최신 Pixel 프로필","en_scheduler":"백그라운드 스케줄러","en_scheduler_sub":"keybox, 대상, 지문 감시","dv_title":"기기","dv_android":"Android","dv_kernel":"커널","dv_root":"루트","dv_patch":"보안 패치","dv_profile":"KriPIF 프로필","dv_engine":"엔진","dv_module":"KRINTEGRITY","dv_diag":"진단","dv_copy":"복사","dv_logs":"로그","dv_credits":"제작자 결사","cancel":"취소","confirm":"확인","close":"닫기","run":"실행","st_installed":"설치됨","st_missing":"없음","st_aosp":"AOSP (교체)","kb_expires_soon":"keybox 곧 만료 —","st_revoked":"폐기됨","st_expired":"만료됨","st_softban":"소프트밴","st_valid":"정상","st_on":"켜짐","st_off":"꺼짐","st_none":"없음","st_valid_cert":"유효","st_invalid_cert":"무효","e_auto":"자동","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"저장됨","toast_reboot":"재부팅 후 적용됨","toast_copied":"클립보드에 복사됨","toast_copyfail":"복사 실패","toast_err":"오류 — 로그 확인","toast_done":"완료","toast_nonet":"네트워크 없음","logs_title":"의식 로그","kb_fresh_title":"최신 keybox","kb_fresh_sub":"최신 5개까지 — 탭하여 적용.","patch_title":"보안 패치","patch_spoof":"보안 패치 위장","patch_spoof_sub":"끄면 기기의 실제 패치 사용","patch_src":"날짜 소스","patch_device":"기기","patch_device_sub":"build.prop","patch_bulletin":"공지","patch_bulletin_sub":"최신 Pixel","patch_synth":"합성","patch_synth_sub":"이번 달","patch_manual":"사용자 지정 날짜 (YYYY-MM-DD)","patch_apply":"설정","toast_patch_set":"패치 설정됨 — 적용 중","toast_patch_bad":"잘못된 날짜 (YYYY-MM-DD 필요)"},
    "zh-Hans": {"brand_sub":"证明会所","tab_overview":"概览","tab_keybox":"keybox","tab_engine":"引擎","tab_device":"设备","rite":"敬献设备","rite_sub":"完整性仪式：目标 · keybox · 指纹 · 补丁","rite_running":"正在举行仪式…","rite_done":"仪式完成 — 完整性已恢复","rite_bg":"仪式在后台继续 — 稍后刷新","rite_stages":["仪式：目标…","仪式：keybox…","仪式：指纹…","仪式：补丁…","仪式：验证…"],"hero_loading":"正在读取状态…","hero_nobridge":"请从 root 管理器（KernelSU/Magisk/APatch）打开此 WebUI","v_strong":"完全完整性","v_device":"DEVICE 完整性","v_basic":"BASIC 完整性","v_none":"完整性未就绪","d_strong":"可达 STRONG — keybox 正常，引擎已激活","d_device":"DEVICE 就绪 — 正常的 keybox 可解锁 STRONG","d_basic":"基础级别；请设置 keybox 和指纹","d_need_pif":"BASIC — keybox 正常，但无指纹。应用设备配置以获得 DEVICE/STRONG","d_none":"运行仪式以配置保护","motto":"伟大建筑师之印为真 — KRINTEGRITY 作证","ov_status":"保护状态","ov_keybox":"keybox","ov_engine":"证明引擎","ov_pif":"指纹 (KriPIF)","ov_patch":"安全补丁","ov_updated":"已更新","kb_title":"证明 keybox","kb_state":"状态","kb_source":"来源","kb_version":"版本","kb_validity":"证书","kb_expires":"到期","kb_serial":"序列号 №","kb_check":"检查","kb_update":"更新 keybox","kb_auto_title":"keybox 自动化","kb_auto_replace":"自动替换异常 keybox","kb_auto_replace_sub":"仪式期间替换 AOSP/已吊销/已过期","kb_proactive":"主动刷新","kb_proactive_sub":"调度器每小时检查新鲜度","kb_store_title":"keybox 仓库","kb_store_search":"按来源搜索…","kb_store_hint":"点击刷新以加载目录。","kb_store_empty":"未找到","kb_store_offline":"目录不可用（离线？）","kb_store_apply":"应用","kb_store_current":"使用中","takr_title":"最新 keybox","takr_sub":"最新硬件 keybox 的目录。内嵌页面会通过 Cloudflare 校验；你选择的 keybox 将自动下载并安装。","takr_open":"打开目录","takr_loading":"正在加载仓库…","takr_installing":"正在安装 keybox…","takr_done":"已从目录安装 keybox","takr_err":"无法获取 keybox","takr_offline":"无网络","takr_hint":"链接为一次性 — 请重新打开仓库并再次选择 keybox。","en_pif_device":"Pixel 设备","en_pif_device_apply":"应用设备","en_pif_device_reload":"刷新列表","pif_device_auto":"自动（随机 Pixel）","pif_device_hint":"刷新列表，然后选择型号","pif_sheet_title":"Pixel 设备","pif_sheet_sub":"KriPIF 会伪装所选 Pixel 的配置。“自动”会在每次仪式时随机选取一台最新 Pixel。","toast_kb_applied":"已选择 keybox — 正在应用","toast_pif_device":"正在应用设备配置","toast_loading":"加载中…","en_title":"证明引擎","en_auto":"自动","en_auto_sub":"推荐","en_teesim_sub":"软件 TEE","en_ts_sub":"硬件","en_pif_title":"KriPIF","en_pif_model":"设备配置","en_pif_update":"更新指纹","en_auto_title":"自动化","en_auto_target":"应用自动定向","en_auto_target_sub":"新应用自动受保护","en_autopif":"指纹自动刷新","en_autopif_sub":"每天一次最新 Pixel 配置","en_scheduler":"后台调度器","en_scheduler_sub":"监视 keybox、目标与指纹","dv_title":"设备","dv_android":"Android","dv_kernel":"内核","dv_root":"Root","dv_patch":"安全补丁","dv_profile":"KriPIF 配置","dv_engine":"引擎","dv_module":"KRINTEGRITY","dv_diag":"诊断","dv_copy":"复制","dv_logs":"日志","dv_credits":"作者结社","cancel":"取消","confirm":"确认","close":"关闭","run":"运行","st_installed":"已安装","st_missing":"缺失","st_aosp":"AOSP（替换）","kb_expires_soon":"keybox 即将到期 —","st_revoked":"已吊销","st_expired":"已过期","st_softban":"软封禁","st_valid":"正常","st_on":"开","st_off":"关","st_none":"无","st_valid_cert":"有效","st_invalid_cert":"无效","e_auto":"自动","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"已保存","toast_reboot":"重启后生效","toast_copied":"已复制到剪贴板","toast_copyfail":"复制失败","toast_err":"错误 — 请查看日志","toast_done":"完成","toast_nonet":"无网络","logs_title":"仪式日志","kb_fresh_title":"最新 keybox","kb_fresh_sub":"最多 5 个最新的 — 点按应用。","patch_title":"安全补丁","patch_spoof":"伪装安全补丁","patch_spoof_sub":"否则使用设备真实补丁","patch_src":"日期来源","patch_device":"设备","patch_device_sub":"build.prop","patch_bulletin":"公告","patch_bulletin_sub":"最新 Pixel","patch_synth":"合成","patch_synth_sub":"本月","patch_manual":"自定义日期 (YYYY-MM-DD)","patch_apply":"设置","toast_patch_set":"补丁已设置 — 正在应用","toast_patch_bad":"日期无效（需 YYYY-MM-DD）"},
    "zh-Hant": {"brand_sub":"認證會所","tab_overview":"總覽","tab_keybox":"Keybox","tab_engine":"引擎","tab_device":"裝置","rite":"祝聖裝置","rite_sub":"全面完整性儀式：目標 · keybox · 指紋 · 修補","rite_running":"正在舉行儀式…","rite_done":"儀式完成 — 完整性已復原","rite_bg":"儀式於背景繼續 — 請於一分鐘後重新整理","rite_stages":["儀式：目標…","儀式：keybox…","儀式：指紋…","儀式：修補…","儀式：驗證…"],"hero_loading":"正在讀取狀態…","hero_nobridge":"請從 Root 管理器（KernelSU/Magisk/APatch）開啟此 WebUI","v_strong":"完全完整性","v_device":"DEVICE 完整性","v_basic":"BASIC 完整性","v_none":"完整性尚未就緒","d_strong":"STRONG 可達成 — keybox 健康、引擎運作中","d_device":"DEVICE 已就緒 — 健康的 keybox 可解鎖 STRONG","d_basic":"基本層級；請設定 keybox 與指紋","d_need_pif":"BASIC — keybox 健康，但缺少指紋。套用裝置設定檔以取得 DEVICE/STRONG","d_none":"舉行儀式以設定防護","motto":"偉大建築師之印為真 — KRINTEGRITY 作證","ov_status":"防護狀態","ov_keybox":"Keybox","ov_engine":"認證引擎","ov_pif":"指紋（KriPIF）","ov_patch":"安全性修補","ov_updated":"已更新","kb_title":"認證 keybox","kb_state":"狀態","kb_source":"來源","kb_version":"版本","kb_validity":"憑證","kb_expires":"到期","kb_serial":"序號 №","kb_check":"檢查","kb_update":"更新 keybox","kb_auto_title":"Keybox 自動化","kb_auto_replace":"自動替換不健康的 keybox","kb_auto_replace_sub":"於儀式期間替換 AOSP／已撤銷／已到期者","kb_proactive":"主動更新","kb_proactive_sub":"排程器每小時檢查新鮮度","kb_store_title":"Keybox 儲存庫","kb_store_search":"依來源搜尋…","kb_store_hint":"按重新整理以載入目錄。","kb_store_empty":"找不到任何項目","kb_store_offline":"目錄無法使用（離線？）","kb_store_apply":"套用","kb_store_current":"使用中","takr_title":"全新 keybox","takr_sub":"最新鮮硬體 keybox 的目錄。內嵌頁面會通過 Cloudflare 檢查；你挑選的 keybox 會自動下載並安裝。","takr_open":"開啟目錄","takr_loading":"正在載入儲存庫…","takr_installing":"正在安裝 keybox…","takr_done":"已從目錄安裝 keybox","takr_err":"無法取得 keybox","takr_offline":"無網路","takr_hint":"連結僅能使用一次 — 請重新開啟儲存庫並再次挑選 keybox。","en_pif_device":"Pixel 裝置","en_pif_device_apply":"套用裝置","en_pif_device_reload":"重新整理清單","pif_device_auto":"自動（隨機 Pixel）","pif_device_hint":"重新整理清單後再挑選機型","pif_sheet_title":"Pixel 裝置","pif_sheet_sub":"KriPIF 會偽裝所選 Pixel 的設定檔。“自動”會在每次儀式隨機挑選一台全新的 Pixel。","toast_kb_applied":"已選擇 keybox — 套用中","toast_pif_device":"裝置設定檔套用中","toast_loading":"載入中…","en_title":"認證引擎","en_auto":"自動","en_auto_sub":"建議","en_teesim_sub":"軟體 TEE","en_ts_sub":"硬體","en_pif_title":"KriPIF","en_pif_model":"裝置設定檔","en_pif_update":"更新指紋","en_auto_title":"自動化","en_auto_target":"應用程式自動鎖定","en_auto_target_sub":"新應用程式會自動受保護","en_autopif":"自動更新指紋","en_autopif_sub":"每日一次全新 Pixel 設定檔","en_scheduler":"背景排程器","en_scheduler_sub":"監看 keybox、目標與指紋","dv_title":"裝置","dv_android":"Android","dv_kernel":"核心","dv_root":"Root","dv_patch":"安全性修補","dv_profile":"KriPIF 設定檔","dv_engine":"引擎","dv_module":"KRINTEGRITY","dv_diag":"診斷","dv_copy":"複製","dv_logs":"日誌","dv_credits":"作者同修會","cancel":"取消","confirm":"確認","close":"關閉","run":"執行","st_installed":"已安裝","st_missing":"缺少","st_aosp":"AOSP（請替換）","kb_expires_soon":"Keybox 即將到期 —","st_revoked":"已撤銷","st_expired":"已到期","st_softban":"軟封鎖","st_valid":"健康","st_on":"開","st_off":"關","st_none":"無","st_valid_cert":"有效","st_invalid_cert":"無效","e_auto":"自動","e_teesim":"KriKey","e_trickystore":"KriKey","toast_saved":"已儲存","toast_reboot":"重新開機後套用","toast_copied":"已複製到剪貼簿","toast_copyfail":"複製失敗","toast_err":"錯誤 — 請查看日誌","toast_done":"完成","toast_nonet":"無網路","logs_title":"儀式日誌","kb_fresh_title":"最新 keybox","kb_fresh_sub":"最多 5 個最新的 — 點按套用。","patch_title":"安全性修補程式","patch_spoof":"偽裝安全性修補程式","patch_spoof_sub":"否則使用裝置的真實修補程式","patch_src":"日期來源","patch_device":"裝置","patch_device_sub":"build.prop","patch_bulletin":"公告","patch_bulletin_sub":"最新 Pixel","patch_synth":"合成","patch_synth_sub":"本月","patch_manual":"自訂日期 (YYYY-MM-DD)","patch_apply":"設定","toast_patch_set":"修補程式已設定 — 套用中","toast_patch_bad":"日期無效（需 YYYY-MM-DD）"}
  };
  var LANG = "ru";
  function t(k) { return (I18N[LANG] && I18N[LANG][k]) || I18N.en[k] || I18N.ru[k] || k; }
  function applyI18n() {
    document.documentElement.lang = LANG;
    $$("[data-i18n]").forEach(function (el) {
      var k = el.getAttribute("data-i18n");
      if (I18N[LANG] && I18N[LANG][k] != null) el.textContent = I18N[LANG][k];
      else if (I18N.en[k] != null) el.textContent = I18N.en[k];
    });
    $$("[data-i18n-ph]").forEach(function (el) {
      var k = el.getAttribute("data-i18n-ph");
      if (I18N[LANG] && I18N[LANG][k] != null) el.setAttribute("placeholder", I18N[LANG][k]);
    });
    render();
    paintStack();
    fitBrand();
  }

  /* ------------------------------------------------------------- bridge I/O */
  function run(cmd) { return exec(cmd); }
  // A tap on a "Brotherhood" profile opens the system browser, which can make some root
  // managers reload this WebUI on resume. Leave a short-lived hint so init restores the tab
  // the user left (Device) instead of the default overview; any deliberate tab change clears it.
  function rememberTab(v) { try { localStorage.setItem("krintegrity.returnTab", JSON.stringify({ v: v, t: Date.now() })); } catch (e) {} }
  function clearTab() { try { localStorage.removeItem("krintegrity.returnTab"); } catch (e) {} }
  // The root-manager WebUI bridge runs exec() synchronously on the UI thread, so a
  // spinner or animation set right before a long command is never painted until the
  // command returns (it "flashes at the end"). Yield two frames + a macrotask first so
  // the browser commits the busy/animation state to the compositor; compositor-driven
  // CSS animations (transform/opacity) then keep running through the blocking call.
  function nextPaint() {
    return new Promise(function (r) {
      var done = false; function go() { if (!done) { done = true; r(); } }
      requestAnimationFrame(function () { requestAnimationFrame(function () { setTimeout(go, 0); }); });
      window.setTimeout(go, 120);   // fallback: a throttled rAF (hidden WebView) must never hang the busy state
    });
  }
  // Fit the brand title to the room beside it: the largest size at which the FULL word still
  // fits the slot (actions cluster → brand-text left edge). On a narrow phone it floors so
  // nothing is clipped ("буквы не хватает"); on a wide screen (Pixel Fold, tablet) it grows to
  // fill the empty space instead of sitting tiny. The sub-line tracks it at ~0.56×.
  function fitBrand() {
    var n = document.querySelector(".brand-name");
    var bt = document.querySelector(".brand-text");
    var ha = document.querySelector(".header-actions");
    if (!n || !bt || !ha) return;
    var avail = ha.getBoundingClientRect().left - bt.getBoundingClientRect().left - 12;
    if (avail < 30) return;
    var cs = window.getComputedStyle(n);
    var probe = document.createElement("span");
    probe.style.cssText = "position:absolute;left:-9999px;top:-9999px;white-space:nowrap;" +
      "visibility:hidden;font-size:100px;font-weight:" + cs.fontWeight +
      ";letter-spacing:" + cs.letterSpacing + ";text-transform:" + cs.textTransform +
      ";font-family:" + cs.fontFamily;
    probe.textContent = n.textContent;
    document.body.appendChild(probe);
    var perPx = probe.getBoundingClientRect().width / 100;
    document.body.removeChild(probe);
    if (!perPx) return;
    var size = Math.floor(avail / perPx);
    if (size < 11) size = 11; else if (size > 26) size = 26;
    n.style.fontSize = size + "px";
    var sub = document.querySelector(".brand-sub");
    if (sub) {
      var ss = Math.round(size * 0.56);
      if (ss < 8) ss = 8; else if (ss > 14) ss = 14;
      sub.style.fontSize = ss + "px";
    }
  }
  function readFile(path) {
    return run("cat " + path + " 2>/dev/null").then(function (r) {
      return (r && r.code === 0) ? r.stdout : "";
    });
  }
  function readJSON(path) {
    return readFile(path).then(function (s) {
      if (!s) return null;
      try { return JSON.parse(s); } catch (e) { return null; }
    });
  }

  // Probe the root-manager bridge itself (independent of whether the state
  // snapshot exists yet): distinguishes "no bridge" from "bridge, no data".
  function probeBridge() {
    return run("echo __k_ok__").then(function (r) {
      BRIDGE_OK = !!(r && r.code === 0 && (r.stdout || "").indexOf("__k_ok__") >= 0);
      return BRIDGE_OK;
    }).catch(function () { BRIDGE_OK = false; return false; });
  }

  function loadState() {
    return readJSON(JSON_DIR + "/state.json").then(function (st) {
      if (st && typeof st === "object") {
        S.info = st.info || null;
        S.keybox = st.keybox || null;
        S.keystore = st.keystore || null;
        S.modules = st.modules || null;
        S.integrity = st.integrity || null;
        S.config = st.config || {};
        S.config_ts = st.config_ts || 0;
        return true;
      }
      // Fallback: read the individual producers (first boot, before snapshot).
      return Promise.all([
        readJSON(JSON_DIR + "/info.json"),
        readJSON(JSON_DIR + "/keybox_info.json"),
        readJSON(JSON_DIR + "/keystore_manager.json")
      ]).then(function (a) {
        S.info = a[0]; S.keybox = a[1]; S.keystore = a[2];
        return !!(a[0] || a[1] || a[2]);
      });
    }).catch(function () { return false; });
  }

  function loadSetup() {
    return readJSON(JSON_DIR + "/setup_info.json").then(function (x) { S.setup = x; });
  }
  // The neighbours of this module (lib/krilikd_stack.sh); without an answer the card stays hidden.
  function paintStack() { window.KrilikdStack.paint($("stack-card"), $("stack-body"), S.stack, LANG); }
  function loadStack() {
    return run("sh " + MOD + "/lib/krilikd_stack.sh 2>/dev/null").then(function (r) {
      S.stack = (r && r.stdout) || ""; paintStack();
    }, function () {});
  }
  function loadCredits() {
    return readJSON(JSON_DIR + "/dev.json").then(function (x) { S.dev = x; });
  }

  function cfg(key, def) {
    var v = S.config ? S.config[key] : undefined;
    if (v === undefined || v === null || v === "") return def;
    return v;
  }
  function cfgBool(key, def) { return String(cfg(key, def ? "1" : "0")) === "1"; }

  function cfgSet(key, val) {
    S.config = S.config || {};
    S.config[key] = String(val);
    return run("sh " + CFG_SH + " set " + key + " " + String(val) + " 2>/dev/null");
  }

  // Proactive keybox refresh interval. The scheduler reads keybox_watch_interval
  // (seconds, default 3600); the UI presents it in hours with presets + a custom
  // field, and is shown only while the proactive-refresh switch is on.
  function kbIntervalHours() {
    var sec = parseInt(cfg("keybox_watch_interval", "3600"), 10);
    if (!(sec > 0)) sec = 3600;
    var h = Math.round(sec / 3600);
    return h < 1 ? 1 : h;
  }
  function renderKbInterval() {
    var box = $("kb-watch-timer"); if (!box) return;
    var on = cfgBool("toggle_keybox_info", true);
    box.hidden = !on;
    if (!on) return;
    var h = kbIntervalHours();
    var cur = $("kb-interval-cur"); if (cur) cur.textContent = h + " " + t("kb_hr");
    var matched = false;
    $$("#seg-kb-interval button").forEach(function (b) {
      var sel = parseInt(b.getAttribute("data-hours"), 10) === h;
      if (sel) matched = true;
      b.setAttribute("aria-pressed", String(sel));
    });
    var inp = $("kb-interval-input"); if (inp) inp.value = matched ? "" : String(h);
  }
  function applyKbInterval(hours) {
    var h = parseInt(hours, 10);
    if (!(h >= 1)) { toast(t("toast_err"), "err"); return; }
    if (h > 720) h = 720;
    cfgSet("keybox_watch_interval", h * 3600).then(function () {
      renderKbInterval();
      toast(t("toast_saved"));
    });
  }

  /* ------------------------------------------------------------------- UI */
  function toast(msg, kind) {
    var el = $("toast");
    $("toast-text").textContent = msg;
    $("toast-ico").setAttribute("href", kind === "err" ? "#i-warn" : "#i-check");
    el.classList.toggle("err", kind === "err");
    el.classList.remove("hidden");
    clearTimeout(toast._t);
    // Long messages stay long enough to be read.
    toast._t = setTimeout(function () { el.classList.add("hidden"); }, Math.min(6500, Math.max(2600, String(msg).length * 75)));
  }

  function setBusy(btn, on) {
    if (!btn) return;
    btn.classList.toggle("busy", on);
    if (on) btn.setAttribute("aria-busy", "true"); else btn.removeAttribute("aria-busy");
  }

  // sheet-based confirm; resolves true/false
  function confirmSheet(title, text, okLabel) {
    return new Promise(function (resolve) {
      var dlg = $("sheet");
      $("sheet-title").textContent = title;
      $("sheet-text").textContent = text;
      $("sheet-text").hidden = !text;
      $("sheet-slot").innerHTML = "";
      var ok = $("sheet-ok"), cancel = $("sheet-cancel");
      ok.hidden = false; cancel.hidden = false;
      ok.textContent = okLabel || t("confirm");
      cancel.textContent = t("cancel");
      function done(v) { cleanup(); try { dlg.close(); } catch (e) {} resolve(v); }
      function onOk() { done(true); } function onCancel() { done(false); }
      function cleanup() { ok.removeEventListener("click", onOk); cancel.removeEventListener("click", onCancel); }
      ok.addEventListener("click", onOk); cancel.addEventListener("click", onCancel);
      try { dlg.showModal(); } catch (e) { resolve(window.confirm(title)); }
    });
  }

  function showLog(title, text) {
    var dlg = $("sheet");
    $("sheet-title").textContent = title;
    $("sheet-text").hidden = true;
    var slot = $("sheet-slot");
    slot.innerHTML = "";
    var pre = document.createElement("div");
    pre.className = "log";
    pre.textContent = text || "—";
    slot.appendChild(pre);
    $("sheet-ok").hidden = true;
    var cancel = $("sheet-cancel");
    cancel.hidden = false;
    cancel.textContent = t("close");
    function onC() { cancel.removeEventListener("click", onC); try { dlg.close(); } catch (e) {} }
    cancel.addEventListener("click", onC);
    try { dlg.showModal(); } catch (e) {}
    // scroll to bottom of log
    requestAnimationFrame(function () { pre.scrollTop = pre.scrollHeight; });
  }

  /* --------------------------------------------------------- verdict logic */
  function computeVerdict() {
    var kb = S.keybox || {};
    var ks = S.keystore || {};
    var info = S.info || {};
    var keystoreActive = ks.id && ks.id !== "none";
    // The engine only ATTESTS once the device is consecrated — the rite writes
    // $SPECTER_DIR/.consecrated and starts the KriKey daemons (service.sh restores
    // them every later boot). A seeded keybox + fingerprint + engine id are NOT
    // integrity until then, so the honest snapshot flags gate the verdict. Older
    // snapshots that predate these fields (undefined) are treated as ready so an
    // upgrade never regresses to "awaiting" before the producer re-runs.
    var consecrated = ks.consecrated !== false;
    var engineActive = !!keystoreActive && consecrated && ks.running !== false;
    var pif = !!(info.pif_model && String(info.pif_model).trim());
    var kbInstalled = kb.installed === true;
    var kbHealthy = kbInstalled && kb.aosp !== true && kb.revoked !== true &&
      kb.expired !== true && kb.softbanned !== true &&
      (kb.cert_validity === "valid" || kb.cert_validity === undefined);

    var basic = (keystoreActive || kbInstalled) ? "ok" : "warn";
    // DEVICE integrity needs a valid hardware attestation (a HEALTHY keybox) plus
    // a device fingerprint. A KriPIF profile ALONE never passes DEVICE — without a
    // keybox the real Play Integrity verdict is DEVICE ✗, so show it red (not
    // green) instead of contradicting the on-device checker.
    var device;
    if (kbHealthy && pif) device = "ok";
    else if (kbInstalled) device = "warn";
    else device = "off";
    // STRONG implies DEVICE implies BASIC: STRONG is never "ok" without a live
    // fingerprint (DEVICE). A healthy keybox with no KriPIF profile is "reachable",
    // not ready — this mirrors the real Play Integrity verdict (BASIC only).
    var strong;
    if (kbHealthy && pif) strong = "ok";
    else if (kbInstalled && pif) strong = "warn";
    else if (kbHealthy || kbInstalled) strong = "warn";
    else strong = "off";
    return { basic: basic, device: device, strong: strong, kbHealthy: kbHealthy, kbInstalled: kbInstalled, pif: pif, consecrated: consecrated, engineActive: engineActive };
  }

  /* --------------------------------------------------------------- render */
  function setText(id, val, cls) {
    var el = $(id); if (!el) return;
    el.classList.remove("sk");
    el.textContent = (val === undefined || val === null || val === "") ? "—" : val;
    if (cls !== undefined) { el.className = el.className.replace(/\b(good|warn|bad)\b/g, "").trim(); if (cls) el.classList.add(cls); }
  }

  function engineLabel(id) {
    if (id === "tee" || id === "trickystore") return "TEESimulator-RS";
    return "KriKey/CMK";
  }

  // The attestation engine is presented to the user as the lodge, not by any
  // upstream engine name. One brand across Overview / Engine / Device.
  function lodgeName() { return t("lodge_engine"); }

  function render() {
    var info = S.info || {}, kb = S.keybox || {}, ks = S.keystore || {};
    var ver = computeVerdict();

    // ---- hero
    var hero = $("hero"), live = S.integrity;
    hero.classList.remove("tone-ok", "tone-warn", "tone-down", "tone-neutral", "tone-ready");
    var verdictKey, descKey, tone;
    if (!BRIDGE_OK) {
      verdictKey = "v_none"; descKey = "hero_nobridge"; tone = "tone-warn";
    } else if (!ver.consecrated) {
      // Fresh install (or never consecrated): the keystore daemons are not up, so
      // the engine is NOT attesting yet. Never claim an integrity tier before the
      // rite — show "awaiting consecration" and keep the three pills neutral.
      verdictKey = "v_await"; descKey = "d_await"; tone = "tone-neutral";
    } else if (ver.strong === "ok") {
      verdictKey = "v_strong"; descKey = "d_strong"; tone = "tone-ok";
    } else if (ver.device === "ok" && ver.strong === "warn") {
      verdictKey = "v_device"; descKey = "d_device"; tone = "tone-warn";
    } else if (ver.basic === "ok" && ver.kbHealthy && !ver.pif) {
      // keybox healthy but no fingerprint applied: STRONG becomes reachable the
      // moment a device profile is applied — say so instead of over-claiming.
      verdictKey = "v_basic"; descKey = "d_need_pif"; tone = "tone-warn";
    } else if (ver.basic === "ok") {
      verdictKey = "v_basic"; descKey = "d_basic"; tone = (ver.strong === "off") ? "tone-down" : "tone-warn";
    } else {
      verdictKey = "v_none"; descKey = "d_none"; tone = "tone-down";
    }
    // The live state (features/live_status.sh) decides once it exists: it knows whether the
    // engine works right now and what Google itself answered. The snapshot above is the fallback.
    var chips = null, descText = t(descKey), G = (live && live.google) || {};
    if (BRIDGE_OK && !live && verdictKey === "v_strong") { verdictKey = "v_ready"; tone = "tone-ready"; descText = t("d_ready"); chips = ["ready", "ready", "ready"]; }
    if (BRIDGE_OK && live && live.level) {
      var why = live.reason ? t("r_" + live.reason) : "";
      if (live.level === "strong") { verdictKey = "v_strong"; tone = "tone-ok"; descText = t("d_confirmed"); chips = ["ok", "ok", "ok"]; }
      else if (live.level === "ready") { verdictKey = "v_ready"; tone = "tone-ready"; descText = why || t("d_ready"); chips = ["ready", "ready", "ready"]; }
      else if (live.level === "wait") { verdictKey = "v_wait"; tone = "tone-neutral"; descText = t("d_wait"); chips = ["ready", "warn", "warn"]; }
      else if (live.level === "await") { verdictKey = "v_await"; tone = "tone-neutral"; descText = t("d_await"); chips = ["ready", "off", "off"]; }
      else if (live.confirmed) {
        verdictKey = live.level === "none" ? "v_google_none" : "v_google_fail";
        tone = live.level === "device" ? "tone-warn" : "tone-down"; descText = why;
        chips = [G.basic, G.device, G.strong].map(function (x) { return x === "Pass" ? "ok" : "off"; });
      } else { verdictKey = "v_basic"; tone = "tone-down"; descText = why; chips = ["ready", "off", "off"]; }
      if (live.confirmed && G.ts) descText += " · " + relTime(G.ts);
    }
    if (gcSince) descText = t("gc_running");
    hero.classList.add(tone);
    var hv = $("hero-verdict"); hv.classList.remove("sk"); hv.textContent = t(verdictKey);
    if (!hero.classList.contains("rite-active")) $("hero-desc").textContent = descText;
    // BASIC integrity does not need the attestation engine: boot-state props and
    // root hiding apply from boot, so BASIC can already pass before the rite (the
    // real Play Integrity verdict confirms MEETS_BASIC_INTEGRITY pre-rite). Show it
    // honestly. DEVICE/STRONG need the engine (keystore2 injection), which only
    // comes up on consecration, so keep those two neutral until the rite runs.
    setChip("chip-basic", ver.basic);
    setChip("chip-device", ver.consecrated ? ver.device : "off");
    setChip("chip-strong", ver.consecrated ? ver.strong : "off");
    if (chips) { setChip("chip-basic", chips[0]); setChip("chip-device", chips[1]); setChip("chip-strong", chips[2]); }

    // The masonic creed asserts "the Seal holds true — KRINTEGRITY bears witness".
    // That is a claim of active attestation, so hide it until the device is
    // consecrated; a fresh install shows the awaiting hero and the Rite button.
    var creedEl = document.querySelector(".creed");
    if (creedEl) creedEl.style.display = (live && live.level ? /^(strong|ready)$/.test(live.level) : ver.consecrated) ? "" : "none";

    // ---- keybox health warning on the main page (revoked / expired / AOSP / expiring soon)
    var hwEl = $("hero-warn");
    if (hwEl) {
      var hwMsg = "";
      // The keybox only comes into play once the engine runs, so its health
      // warnings (revoked / expired / AOSP / expiring soon) belong to the
      // consecrated state. Before the rite the Overview stays on the calm
      // "awaiting consecration" hero and raises no keybox alarm.
      if (BRIDGE_OK && kb.installed && ver.consecrated) {
        if (live && live.level) { /* the card itself names the fault */ }
        else if (kb.revoked) hwMsg = t("hw_revoked");
        else if (kb.expired) hwMsg = t("hw_expired");
        else if (kb.aosp) hwMsg = t("hw_aosp");
        if (!hwMsg && !kb.expired && kb.expires_soon && kb.expires_at) hwMsg = t("kb_expires_soon") + " " + fmtDate(kb.expires_at);
      }
      hwEl.hidden = !hwMsg;
      hwEl.textContent = hwMsg;
    }

    // ---- overview card
    setText("ov-keybox", keyboxSummary(kb), kb.installed ? (ver.kbHealthy ? "good" : "warn") : "bad");
    var eng = String(cfg("keystore_manager", "auto"));
    setText("ov-engine", ks.name || engineLabel(eng), (live && live.engine ? live.engine === "running" : ver.engineActive) ? "good" : "warn");
    setText("ov-pif", info.pif_model || t("st_none"), ver.pif ? "good" : "warn");
    setText("ov-patch", info.security_patch || "—");
    var seen = (live && live.checked_at) || S.config_ts;
    if (seen) $("ov-updated").textContent = t("ov_updated") + " " + relTime(seen);

    // ---- keybox view
    kbBrandRemember(kb);
    var kbState = $("kb-state");
    kbState.classList.remove("sk");
    kbState.innerHTML = keyboxBadge(kb, ver);
    setText("kb-source", kb.installed ? (sourceLabel(kb.source) || "—") : t("st_missing"));
    setText("kb-version", kb.installed ? (kb.source_version || kb.text || "—") : "—");
    setText("kb-validity", kb.installed ? certLabel(kb.cert_validity) : "—",
      kb.cert_validity === "valid" ? "good" : (kb.installed ? "bad" : ""));
    var exRow = $("kb-expires-row");
    if (kb.expires_at) { exRow.hidden = false; setText("kb-expires", fmtDate(kb.expires_at), kb.expired ? "bad" : ""); }
    else exRow.hidden = true;
    setText("kb-serial", kb.serial ? maskSerial(kb.serial) : "—");
    // RKP donor row: brand and verified-boot state recorded inside the chain at
    // provisioning (Google-signed). Warn tone on a non-green state or on the
    // shared-intermediate tell; the row hides entirely when the keybox carries
    // no provisioning metadata (honest "unknown", never a guess).
    var rkpRow = $("kb-rkp-row");
    if (rkpRow) {
      var rkpTxt = "";
      if (kb.installed && kb.rkp_vb_state) {
        rkpTxt = (kb.rkp_brand || "?") + " · " + kb.rkp_vb_state;
        if (kb.rkp_sb_present === true) rkpTxt += " · SB";
        if (kb.rkp_distinct_intermediates === false) rkpTxt += " · shared intermediate";
      }
      rkpRow.hidden = !rkpTxt;
      setText("kb-rkp", rkpTxt || "—",
        (kb.rkp_vb_state === "green" && kb.rkp_distinct_intermediates !== false) ? "good" : "warn");
      var rkpMaker = rkpTxt && brandInfo(kb.rkp_brand);
      if (rkpMaker && rkpMaker.d) $("kb-rkp").insertAdjacentHTML("afterbegin", brandTile(rkpMaker).replace('kb-tile brand', 'kb-tile brand mini'));
    }
    var kbPin = $("kb-pinned"); if (kbPin) kbPin.innerHTML = keyboxPinBadge(kb);
    $("kb-source-tail").textContent = kb.up_to_date ? "latest" : (kb.latest_version && kb.source_version && kb.latest_version !== kb.source_version ? "→ " + kb.latest_version : "");
    var kbNote = $("kb-note");
    var noteMsg = keyboxNote(kb, ver);
    kbNote.hidden = !noteMsg; kbNote.textContent = noteMsg || "";
    kbNote.className = "note" + (noteMsg ? " warn" : "");

    // keybox switches
    setSwitch("sw-kb-pin", cfgBool("toggle_keybox_pin", true));
    setSwitch("sw-kb-smart", cfgBool("toggle_keybox_smart", true));
    setSwitch("sw-force-keybox", cfgBool("toggle_keybox_auto_replace", true));
    setSwitch("sw-kb-watch", cfgBool("toggle_keybox_info", true));
    renderKbInterval();

    // ---- engine view: requested and active backends are deliberately separate
    var _enOn = ks.running === true || (live && live.engine === "running");
    var _enActive = $("en-active"); if (_enActive) { _enActive.textContent = _enOn ? t("en_active_on") : t("en_active_off"); _enActive.className = "tail " + (_enOn ? "good" : "warn"); }
    var _enCard = $("card-engine-seal"); if (_enCard) _enCard.classList.toggle("is-dormant", !_enOn);
    var _enRequested = eng === "tee" ? "trickystore" : "omk";
    $$("#seg-engine button").forEach(function (b) {
      var id = b.getAttribute("data-engine");
      b.setAttribute("aria-pressed", String((id === "tee" ? "trickystore" : "omk") === _enRequested));
    });
    setText("en-engine-current", t("en_current_backend").replace("%s", ks.name || engineLabel(ks.id)), _enOn ? "good" : "warn");
    var _enPending = $("en-engine-pending");
    if (_enPending) {
      _enPending.hidden = _enRequested === ks.id;
      _enPending.textContent = t("en_pending_backend").replace("%s", engineLabel(_enRequested));
    }
    setText("pif-model", info.pif_model || t("st_none"), ver.pif ? "good" : "warn");
    setSwitch("sw-auto-target", cfgBool("toggle_auto_target", true));
    setSwitch("sw-autopif", cfgBool("toggle_autopif", false));
    setSwitch("sw-scheduler", cfgBool("toggle_scheduler", true));
    var sbMaskOn = cfgBool("toggle_mask_strongbox", false);
    setSwitch("sw-sb-mask", sbMaskOn);
    var sb = kb.strongbox_override || {};
    var sbInstalled = sb.installed === true;
    setText("sb-keybox-state", !sbInstalled ? t("sb_keybox_missing") :
      (sb.level === "strongbox" ? t("sb_keybox_installed") : t("sb_keybox_unknown")),
      sbInstalled && sb.level === "strongbox" ? "good" : (sbInstalled ? "warn" : ""));
    setText("sb-keybox-validity", sbInstalled ? certLabel(sb.cert_validity) : "—",
      sbInstalled ? (sb.cert_validity === "valid" ? "good" : "warn") : "");
    var sbExpRow = $("sb-keybox-expires-row");
    if (sbExpRow) {
      sbExpRow.hidden = !(sbInstalled && sb.expires_at);
      if (sbInstalled && sb.expires_at) setText("sb-keybox-expires", fmtDate(sb.expires_at), sb.expired ? "bad" : "");
    }
    var sbMaskWarning = $("sb-keybox-mask-warning");
    if (sbMaskWarning) sbMaskWarning.hidden = !(sbInstalled && sbMaskOn);

    // ---- security patch
    setSwitch("sw-patch", cfgBool("toggle_action_security_patch", false));
    var psrc = cfgBool("toggle_action_security_patch_device", true) ? "device"
      : (cfgBool("toggle_action_security_patch_bulletin", true) ? "bulletin"
        : (cfgBool("toggle_action_security_patch_synthetic", true) ? "synthetic" : "device"));
    $$("#seg-patch button").forEach(function (b) {
      b.setAttribute("aria-pressed", String(b.getAttribute("data-patch") === psrc));
    });
    var pcur = $("patch-cur"); if (pcur) pcur.textContent = info.security_patch || "";

    // ---- device view
    setText("dv-android", info.android || "—");
    setText("dv-kernel", info.kernel || "—");
    setText("dv-root", info.root_sol ? (info.root + " · " + info.root_sol) : (info.root || "—"));
    setText("dv-patch", info.security_patch || "—");
    setText("dv-profile", info.pif_model || t("st_none"));
    setText("dv-engine", ks.name || engineLabel(eng));
    setText("dv-module", info.version || readModuleVer());

    // ---- header / footer version
    var mv = info.version || "";
    $("brand-ver").textContent = t("brand_sub");
    $("foot-name").textContent = "KRINTEGRITY";
    $("foot-ver").textContent = mv || "V1";

    // ---- credits
    renderCredits();
  }

  function setChip(id, state) {
    var el = $(id); if (!el) return;
    el.classList.remove("on", "warn", "off", "ready");
    if (state === "ok") el.classList.add("on");
    else if (state === "ready") el.classList.add("ready");
    else if (state === "warn") el.classList.add("warn");
    else el.classList.add("off");
  }
  function setSwitch(id, on) {
    var el = $(id); if (!el) return;
    el.setAttribute("aria-checked", String(!!on));
  }

  function sourceLabel(src) {
    // Display only: a keybox from the catalog carries an internal "TAKR" source tag — show a neutral label.
    return String(src || "").toUpperCase() === "TAKR" ? t("takr_tag") : src;
  }
  function keyboxSummary(kb) {
    if (!kb || kb.installed !== true) return t("st_missing");
    if (kb.revoked) return t("st_revoked");
    if (kb.expired) return t("st_expired");
    if (kb.softbanned) return t("st_softban");
    if (kb.aosp) return t("st_aosp");
    return (sourceLabel(kb.source) || t("st_valid")) + (kb.up_to_date ? "" : "");
  }
  function keyboxBadge(kb, ver) {
    if (!kb || kb.installed !== true) return '<span class="badge bad">' + t("st_missing") + "</span>";
    if (kb.revoked) return '<span class="badge bad">' + t("st_revoked") + "</span>";
    if (kb.expired) return '<span class="badge bad">' + t("st_expired") + "</span>";
    if (kb.softbanned) return '<span class="badge warn">' + t("st_softban") + "</span>";
    if (kb.aosp) return '<span class="badge warn">' + t("st_aosp") + "</span>";
    return '<span class="badge good">' + t("st_valid") + "</span>";
  }
  function keyboxPinBadge(kb) {
    // #46 B: show whether the installed keybox is the one bound to this device.
    if (!kb || kb.installed !== true) return '<span class="badge mute">' + t("st_missing") + "</span>";
    if (kb.pinned === true) return '<span class="badge good">' + t("kb_pin_on") + "</span>";
    if (!cfgBool("toggle_keybox_pin", true)) return '<span class="badge mute">' + t("kb_pin_off") + "</span>";
    return '<span class="badge mute">' + t("kb_pin_none") + "</span>";
  }
  function keyboxNote(kb, ver) {
    if (!kb || kb.installed !== true) return t("d_none");
    if (kb.revoked && kb.revocation_source) return t("st_revoked") + " · " + kb.revocation_source + (kb.revocation_reason ? " (" + kb.revocation_reason + ")" : "");
    if (kb.expired) return t("st_expired") + (kb.expires_at ? " · " + fmtDate(kb.expires_at) : "");
    if (kb.aosp) return t("kb_auto_replace_sub");
    if (kb.expires_soon && kb.expires_at) return t("kb_expires_soon") + " " + fmtDate(kb.expires_at);
    return "";
  }
  function certLabel(v) {
    if (v === "valid") return t("st_valid_cert");
    if (v === "expired") return t("st_expired");
    if (v === "not_yet_valid") return t("st_invalid_cert");
    return v || "—";
  }
  function maskSerial(s) {
    s = String(s);
    if (s.length <= 8) return s.toUpperCase();
    return (s.slice(0, 4) + "…" + s.slice(-4)).toUpperCase();
  }
  function readModuleVer() { return S.info && S.info.version ? S.info.version : "V1"; }

  function renderCredits() {
    // Masonic "Brotherhood": krilikd shown as the Grand Master (prominent, lit),
    // the keybox keeper, and the inspirations (upstream authors). dev.json is an
    // array of { name, tier, role/role_en, note/note_en, github }.
    var body = $("credits-body");
    var ups = Array.isArray(S.dev) ? S.dev : [];
    var en = (LANG === "en");
    var master = null, keybox = [], inspire = [];
    ups.forEach(function (raw) {
      var u = (raw && typeof raw === "object") ? raw : { name: String(raw) };
      if (!u.name) return;
      if (u.tier === "master") master = u;
      else if (u.tier === "keybox") keybox.push(u);
      else inspire.push(u);
    });
    if (!master) master = { name: "KRILIKD" };
    function noteOf(u) { return en ? (u.note_en || u.note || "") : (u.note || ""); }
    function row(u) {
      var inner = '<span class="cr-h">' + escapeHTML(u.name) + "</span>" +
        (noteOf(u) ? '<span class="cr-sub">' + escapeHTML(noteOf(u)) + "</span>" : "");
      return u.github
        ? '<a class="cr-row" href="' + escapeHTML(u.github) + '" target="_blank" rel="noopener">' + inner + "</a>"
        : '<div class="cr-row">' + inner + "</div>";
    }
    var mTitle = en ? (master.role_en || master.role || t("cr_master_title"))
                    : (master.role || t("cr_master_title"));
    // The Grand Master (krilikd) opens the owner's GitHub profile too, like every
    // other name in the brotherhood — same <a target="_blank"> as row() above.
    var mInner =
        '<svg class="cr-sigil" viewBox="0 0 72 72" aria-hidden="true" focusable="false">' +
          '<circle class="crs-ring" cx="36" cy="36" r="31"/>' +
          '<path class="crs-compass" d="M36 16 L50 52 L36 44 L22 52 Z"/>' +
          '<path class="crs-square" d="M22 49 L36 22 L50 49"/>' +
          '<circle class="crs-core" cx="36" cy="37" r="3.4"/>' +
        "</svg>" +
        '<div class="cr-name">' + escapeHTML(master.name) + "</div>" +
        '<div class="cr-master-title">' + escapeHTML(mTitle) + "</div>";
    var html =
      master.github
        ? '<a class="cr-master" href="' + escapeHTML(master.github) + '" target="_blank" rel="noopener">' + mInner + "</a>"
        : '<div class="cr-master">' + mInner + "</div>";
    if (keybox.length) {
      html += '<div class="cr-group"><div class="cr-group-h">' + escapeHTML(t("cr_keybox")) + "</div>" +
        keybox.map(row).join("") + "</div>";
    }
    if (inspire.length) {
      html += '<div class="cr-group"><div class="cr-group-h">' + escapeHTML(t("cr_inspire")) + "</div>" +
        inspire.map(row).join("") + "</div>";
    }
    html += '<div class="cr-attr">' + escapeHTML(t("cr_full")) + "</div>";
    body.innerHTML = html;
  }
  function escapeHTML(s) { return String(s).replace(/[&<>"]/g, function (c) { return ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]; }); }

  function fmtDate(s) {
    if (!s) return "—";
    var d = new Date(s);
    if (isNaN(d.getTime())) return s;
    return d.toISOString().slice(0, 10);
  }
  function relTime(ts) {
    var now = Math.floor(Date.now() / 1000);
    var diff = now - Number(ts);
    if (diff < 0 || !isFinite(diff)) return "";
    if (diff < 60) return t("rt_now");
    if (diff < 3600) return Math.floor(diff / 60) + t("rt_m");
    if (diff < 86400) return Math.floor(diff / 3600) + t("rt_h");
    return Math.floor(diff / 86400) + t("rt_d");
  }

  /* --------------------------------------------------------------- actions */
  function refresh() { return loadState().then(render).then(function () { return liveCheck(true); }); }

  // Re-check the state now instead of trusting the snapshot written at boot: on open, on return
  // to the page and every minute while the overview is visible. The local pass takes no network;
  // the revocation list is refreshed in the background once an hour.
  var waits = 0, liveBusy = false, liveLast = 0, netLast = 0;
  function liveCheck(force) {
    if (!BRIDGE_OK || liveBusy || document.hidden) return Promise.resolve();
    if ($("btn-rite").classList.contains("busy")) return Promise.resolve();
    if (!force && Date.now() - liveLast < 55000) { render(); return Promise.resolve(); }
    liveBusy = true;
    return run("sh " + MOD + "/features/live_status.sh >/dev/null 2>&1").then(loadState).then(render).then(function () {
      liveBusy = false; liveLast = Date.now();
      var live = S.integrity || {};
      waits = live.level === "wait" ? waits + 1 : 0;
      if (waits > 0 && waits < 6) window.setTimeout(function () { liveCheck(true); }, 8000);
      if (Date.now() / 1000 - (live.crl_ts || 0) > 3600 && Date.now() - netLast > 600000) {
        netLast = Date.now();
        run("(setsid sh " + MOD + "/features/live_status.sh --fresh >/dev/null 2>&1 &)");
        [6000, 15000, 30000].forEach(function (ms) { window.setTimeout(function () { loadState().then(render); }, ms); });
      }
    }, function () { liveBusy = false; });
  }

  // The outcome is written by features/google_check.sh; the page is usually hidden meanwhile.
  // The start time is kept: some managers reload this page when it returns to the screen.
  var gcSince = 0;
  function gcSet(v) {
    gcSince = v; setBusy($("btn-google"), v > 0);
    try { if (v) localStorage.setItem("krintegrity.gcSince", String(v)); else localStorage.removeItem("krintegrity.gcSince"); } catch (e) {}
  }
  function gcRestore() {
    var v = 0;
    try { v = parseInt(localStorage.getItem("krintegrity.gcSince"), 10) || 0; } catch (e) {}
    if (!v) return;
    gcSet(Date.now() / 1000 - v < 600 ? v : 0); pollGoogle();
  }
  function gcMarks(detail) {
    var m = String(detail || "").split(" ");
    return "Google: " + ["BASIC", "DEVICE", "STRONG"].map(function (n, i) { return n + (m[i] === "Pass" ? "\u00a0✓" : "\u00a0✗"); }).join(" · ");
  }
  function gcError(code) {
    code = String(code || "");
    if (/TOO_MANY|QUOTA/.test(code)) return "gc_e_limit";
    if (/NETWORK/.test(code)) return "gc_e_net";
    if (/pi_nowin|no_check_btn/.test(code)) return "gc_e_window";
    return code === "timeout" ? "gc_e_time" : "gc_error";
  }
  function pollGoogle() {
    if (!gcSince) return;
    readJSON(JSON_DIR + "/google_check.json").then(function (r) {
      if (!gcSince) return;
      if (r && r.ts >= gcSince && r.state !== "running") {
        gcSet(0);
        if (r.state === "done") toast(gcMarks(r.detail), r.detail === "Pass Pass Pass" ? "" : "err");
        else toast(t(r.state === "no_app" ? "gc_no_app" : gcError(r.detail)), "err");
        loadState().then(render);
      } else if (Date.now() / 1000 - gcSince > 240) {
        gcSet(0); toast(t("gc_error"), "err"); render();
      } else window.setTimeout(pollGoogle, 2500);
    });
  }
  function askGoogle() {
    var btn = $("btn-google");
    if (!BRIDGE_OK || btn.classList.contains("busy")) return;
    run("for p in gr.nikolasspyr.integritycheck com.henrikherzig.playintegritychecker; do pm path $p >/dev/null 2>&1 && echo yes; done").then(function (r) {
      if ((r.stdout || "").indexOf("yes") < 0) { toast(t("gc_no_app"), "err"); return; }
      confirmSheet(t("gc_btn"), t("gc_confirm"), t("gc_btn")).then(function (ok) {
        if (!ok) return;
        gcSet(Math.floor(Date.now() / 1000)); render();
        run("(setsid sh " + MOD + "/features/google_check.sh >/dev/null 2>&1 &)");
        window.setTimeout(pollGoogle, 4000);
      });
    });
  }

  function resetGms(btn) {
    var live = S.integrity || {};
    if (live.confirmed && live.level === "strong") { toast(t("gr_not_needed")); return; }
    if (live.level && live.level !== "ready" && !live.confirmed) { toast(t("gr_fix_first"), "err"); return; }
    confirmSheet(t("gr_btn"), t("gr_confirm"), t("gr_go")).then(function (ok) {
      if (!ok) return;
      featureRun(btn, "sh " + MOD + "/features/gms_reset.sh --confirmed 2>&1", t("gr_done"), {
        okCheck: function (r) { return (r.stdout || "").indexOf("GMS_RESET=done") >= 0; }
      });
    });
  }

  // ---- Masonic rite sound (synthesized, no asset shipped; offline-safe) --------
  // A deep temple bell struck once, then a slowly-swelling open chord (root · fifth
  // · octave) with a faint shimmer — a solemn consecration tone. Pure WebAudio, so
  // nothing is bundled; wrapped so a locked-down webview can never break the rite.
  var _actx = null;
  function _audio() {
    if (_actx) return _actx;
    try { var C = window.AudioContext || window.webkitAudioContext; if (C) _actx = new C(); } catch (e) { _actx = null; }
    return _actx;
  }
  function _tonePeal(ctx, now) {
    // Struck bell: a low fundamental with inharmonic partials, fast attack, long tail.
    var base = 146.83; // D3 — matches the chord root below
    var partials = [[1, 0.5], [2.01, 0.26], [2.76, 0.16], [4.07, 0.09], [5.43, 0.05]];
    var bell = ctx.createGain(); bell.gain.value = 1; bell.connect(ctx.destination);
    partials.forEach(function (p) {
      var o = ctx.createOscillator(), g = ctx.createGain();
      o.type = "sine"; o.frequency.value = base * p[0];
      g.gain.setValueAtTime(0, now);
      g.gain.linearRampToValueAtTime(0.18 * p[1], now + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0008, now + 2.8 + 1.2 * p[1]);
      o.connect(g); g.connect(bell); o.start(now); o.stop(now + 4.2);
    });
  }
  function _toneChord(ctx, now) {
    // Open consecration chord that swells in after the peal: D3 · A3 · D4.
    var freqs = [146.83, 220.0, 293.66];
    freqs.forEach(function (f, i) {
      var o = ctx.createOscillator(), g = ctx.createGain();
      o.type = "triangle"; o.frequency.value = f;
      var t0 = now + 0.5 + i * 0.14;
      g.gain.setValueAtTime(0, t0);
      g.gain.linearRampToValueAtTime(0.07, t0 + 0.9);
      g.gain.linearRampToValueAtTime(0.05, t0 + 2.2);
      g.gain.exponentialRampToValueAtTime(0.0006, t0 + 4.0);
      o.connect(g); g.connect(ctx.destination); o.start(t0); o.stop(t0 + 4.4);
    });
  }
  function playRiteSound() {
    if (cfg && cfgBool("toggle_rite_sound", true) === false) return; // optional opt-out
    try {
      var ctx = _audio(); if (!ctx) return;
      if (ctx.state === "suspended" && ctx.resume) ctx.resume();
      var now = ctx.currentTime + 0.02;
      _tonePeal(ctx, now);
      _toneChord(ctx, now);
    } catch (e) { /* never let sound break the rite */ }
  }

  // The lodge: a full-screen scene over the page while the rite runs. All of its movement is
  // transform and opacity on whole layers, so it keeps running while the bridge is busy.
  var lodgeTimer = 0;
  function lodge(state) {
    var el = $("lodge"); if (!el) return;
    window.clearTimeout(lodgeTimer);
    if (state === "open") { el.hidden = false; el.className = "lodge"; void el.offsetWidth; el.classList.add("in"); return; }
    if (el.hidden) return;
    if (state === "seal") {
      el.classList.add("sealed"); $("lodge-text").textContent = t("lodge_done"); el.setAttribute("data-step", "5");
      lodgeTimer = window.setTimeout(function () { lodge("hide"); }, 2300);
      return;
    }
    el.classList.remove("in");
    lodgeTimer = window.setTimeout(function () { el.hidden = true; el.className = "lodge"; }, 420);
  }
  function lodgeStep(n, text) {
    var el = $("lodge"); if (!el) return;
    el.setAttribute("data-step", String(n)); $("lodge-text").textContent = text;
  }

  function doRite() {
    var btn = $("btn-rite");
    if (btn.classList.contains("busy")) return;
    setBusy(btn, true);
    playRiteSound();   // masonic consecration tone, on the user's tap (gesture-allowed)
    var hd = $("hero-desc"), bar = $("rite-progress"), hero = $("hero");
    if (hero) hero.classList.add("rite-active");   // ignite the consecration aura
    lodge("open");
    if (bar) { bar.hidden = false; bar.setAttribute("data-step", "1"); }
    // The rite is one long shell pipeline with no streamed progress, so cycle
    // the accompanying caption through its real stages and light one masonic
    // degree per stage — this stops the long wait from looking frozen. Hold on
    // the last stage until it returns.
    var stages = t("rite_stages"); if (!stages || !stages.length) stages = [t("rite_running")];
    var si = 0;
    if (hd) hd.textContent = stages[0];
    lodgeStep(1, stages[0]);
    var timer = window.setInterval(function () {
      si = Math.min(si + 1, stages.length - 1);
      if (hd) hd.textContent = stages[si];
      if (bar) bar.setAttribute("data-step", String(Math.min(si + 1, 5)));
      lodgeStep(Math.min(si + 1, 5), stages[si]);
    }, 1500);
    var started = Date.now();
    var MIN_RITE_MS = 7600;                         // every degree of the lodge is shown once
    function stopNow(ok) {
      lodge(ok ? "seal" : "hide");
      window.clearInterval(timer);
      if (bar) { bar.hidden = true; bar.setAttribute("data-step", "0"); }
      if (hero) hero.classList.remove("rite-active");
    }
    function finish(after, ok) {
      var wait = MIN_RITE_MS - (Date.now() - started); if (wait < 0) wait = 0;
      window.setTimeout(function () { stopNow(ok); after(); }, wait);
    }
    // Paint the ignited aura to the compositor BEFORE the synchronous bridge call,
    // so the animation runs through the long exec instead of only flashing at the end.
    nextPaint().then(function () {
    run("sh " + MOD + "/action.sh 2>&1").then(function (r) {
      finish(function () {
        setBusy(btn, false);
        if (r.code === 124) toast(t("rite_bg"));
        else if (r.code === 0 || (r.stdout || "").indexOf("pipeline completed") >= 0) {
          // First-ever consecration asks for ONE clean reboot so the hardware fix
          // (a fresh keystore2 injection from a cold boot) locks DEVICE/STRONG in.
          // action.sh already scheduled it server-side; the WebUI reinforces it so
          // the reboot is reliable from here too. Marker-gated server-side → fires once.
          if ((r.stdout || "").indexOf("RITE_HW_REBOOT=1") >= 0) {
            toast(t("toast_hw_reboot"));
            window.setTimeout(function () {
              try { run("svc power reboot 2>/dev/null || /system/bin/reboot 2>/dev/null || reboot 2>/dev/null"); } catch (e) {}
            }, 5000);
          } else {
            toast(t("rite_done"));
          }
        }
        else toast(t("toast_err"), "err");
        refresh();
      }, r.code === 0 || (r.stdout || "").indexOf("pipeline completed") >= 0);
    }, function () { finish(function () { setBusy(btn, false); toast(t("toast_err"), "err"); }); });
    });
  }

  function featureRun(btn, cmd, okMsg, opts) {
    opts = opts || {};
    if (btn.classList.contains("busy")) return;
    setBusy(btn, true);
    nextPaint().then(function () {
    run(cmd).then(function (r) {
      setBusy(btn, false);
      if (opts.okCheck) { if (opts.okCheck(r)) toast(okMsg); else toast(opts.failMsg || t("toast_err"), "err"); }
      else if (r.code === 0 || r.code === 124) toast(okMsg);
      else toast(t("toast_err"), "err");
      refresh();
      bumpDesc();
      if (typeof opts.then === "function") opts.then(r);
    });
    });
  }

  // Refresh the root-manager module card (its "description" status line) after a
  // WebUI change, so the card is DYNAMIC — it no longer waits for the Action
  // button. refresh_desc.sh re-reads the live keybox/engine/target state via
  // desc.sh (which regenerates keybox_info.json --if-needed). Fire-and-forget.
  function bumpDesc() {
    try { run("sh " + MOD + "/refresh_desc.sh >/dev/null 2>&1 &"); } catch (e) {}
  }

  /* ------------------------------------------------------- keybox storage */
  // The maker is written inside the keybox itself. The open catalog shows it per entry (/rkp); an
  // installed keybox is read on the phone. Both are remembered, so a logo needs one request at most.
  // An unknown maker keeps the neutral key: never a guess.
  function kbBrands() { try { return JSON.parse(localStorage.getItem("krintegrity.kbBrands")) || {}; } catch (e) { return {}; } }
  function kbBrandPut(src, ver, brand) {
    var m = kbBrands(), k = String(src).toUpperCase() + ":" + ver;
    brand = String(brand).trim().slice(0, 32);
    if (!brand || m[k] === brand) return;
    m[k] = brand;
    var keys = Object.keys(m); while (keys.length > 200) delete m[keys.shift()];
    try { localStorage.setItem("krintegrity.kbBrands", JSON.stringify(m)); } catch (e) {}
  }
  function kbBrandRemember(kb) {
    if (kb && kb.installed && kb.rkp_brand && kb.source && kb.source_version) kbBrandPut(kb.source, kb.source_version, kb.rkp_brand);
  }
  var makerAsked = {};
  function takrMakers(entries) {
    Promise.all(entries.map(function (e) {
      var id = String(e.id);
      if (!/^[0-9]+$/.test(id) || makerAsked[id] || kbBrandOf("TAKR", id)) return false;
      makerAsked[id] = true;
      return fetch(TAKR_URL + "/api/keyboxes/" + id + "/rkp").then(function (r) { if (!r.ok) throw new Error("HTTP " + r.status); return r.json(); })
        .then(function (d) {
          var b = d && (d.manufacturer || (d.cbor && d.cbor["3"]));
          if (typeof b !== "string" || !b.trim()) return false;
          kbBrandPut("TAKR", id, b); return true;
        }).catch(function () { delete makerAsked[id]; return false; });
    })).then(function (got) { if (got.indexOf(true) >= 0) renderTakrList(true); });
  }
  function kbBrandOf(src, ver) { return kbBrands()[String(src).toUpperCase() + ":" + ver] || ""; }
  function brandInfo(raw) {
    var k = String(raw || "").trim().toLowerCase(); if (!k) return null;
    var B = window.KRI_BRANDS || {}, A = window.KRI_BRAND_ALIAS || {};
    k = Object.prototype.hasOwnProperty.call(A, k) ? A[k] : k;
    if (Object.prototype.hasOwnProperty.call(B, k)) return B[k];
    return { n: String(raw).trim(), s: String(raw).trim().slice(0, 2).toUpperCase() };
  }
  function brandTile(b) {
    if (!b) return '<span class="kb-tile" aria-hidden="true"><svg viewBox="0 0 24 24"><use href="#i-key"/></svg></span>';
    return '<span class="kb-tile brand" aria-hidden="true">' +
      (b.d ? '<svg viewBox="0 0 24 24"><path fill="currentColor" d="' + b.d + '"/></svg>'
        : '<b' + (b.s.length > 3 ? ' class="long"' : "") + ">" + escapeHTML(b.s) + "</b>") + "</span>";
  }
  function kbExpiry(iso) {
    if (!iso) return "";
    var h = (Date.parse(iso) - Date.now()) / 3600000;
    if (!(h > 0 && h < 24 * 60)) return t("kb_expires") + " " + fmtDate(iso);
    return (h < 48 ? t("kb_left_h").replace("%s", Math.max(1, Math.floor(h))) : t("kb_left_d").replace("%s", Math.floor(h / 24))) + " " + fmtDate(iso);
  }
  function loadCatalogCached() {
    return readJSON(JSON_DIR + "/keybox_catalog.json").then(function (c) {
      S.catalog = c; renderCatalog();
    });
  }
  function loadCatalog(fresh) {
    var box = $("kb-store-list");
    if (box) box.innerHTML = '<div class="note">' + t("toast_loading") + "</div>";
    return run("sh " + MOD + "/features/keybox_catalog.sh" + (fresh ? " --fresh" : "") + " 2>/dev/null")
      .then(function () { return readJSON(JSON_DIR + "/keybox_catalog.json"); })
      .then(function (c) { S.catalog = c; renderCatalog(); });
  }
  function renderCatalog() {
    var box = $("kb-store-list"); if (!box) return;
    var c = S.catalog;
    if (!c) { box.innerHTML = '<div class="note">' + t("kb_store_hint") + "</div>"; return; }
    var entries = (c.catalog && c.catalog.entries) || c.entries || [];
    if (!entries.length) {
      box.innerHTML = '<div class="note">' + t(c.ok === false ? "kb_store_offline" : "kb_store_empty") + "</div>"; return;
    }
    var se = $("kb-store-search");
    var q = ((se && se.value) || "").toLowerCase();
    var kb = S.keybox || {};
    // Newest first: healthy entries before revoked/soft-banned, then by numeric
    // version descending, so the freshest keybox (e.g. the latest TAKR drop) is
    // at the top and selectable instead of buried under older ones.
    function kbNum(e) { var n = parseInt(String(e.version == null ? (e.text || "") : e.version).replace(/[^0-9]/g, ""), 10); return isNaN(n) ? -1 : n; }
    entries = entries.slice().sort(function (a, b) {
      var pa = (a.revoked ? 2 : 0) + (a.softbanned ? 1 : 0);
      var pb = (b.revoked ? 2 : 0) + (b.softbanned ? 1 : 0);
      if (pa !== pb) return pa - pb;
      return kbNum(b) - kbNum(a);
    });
    var html = entries.filter(function (e) {
      if (!e || !e.source) return false;
      if (!q) return true;
      return (e.source + " " + (e.text || e.version || "")).toLowerCase().indexOf(q) >= 0;
    }).slice(0, 5).map(function (e) {
      var ver = String(e.version == null ? "" : e.version);
      var br = brandInfo(kbBrandOf(e.source, ver));
      var label = escapeHTML(e.source) + " · " + escapeHTML(String(e.text || ver)) + (br ? " · " + escapeHTML(br.n) : "");
      var badges = "";
      if (e.rkp) badges += ' <span class="badge mute">RKP</span>';
      if (e.softbanned) badges += ' <span class="badge warn">soft-ban</span>';
      if (e.revoked) badges += ' <span class="badge bad">revoked</span>';
      var sub = kbExpiry(e.expires_at);
      var cur = !!(kb.installed && kb.source === e.source &&
        (String(kb.source_version || "") === ver || (e.text && String(kb.text || "") === String(e.text))));
      return '<div class="row">' + brandTile(br) + '<div class="row-main"><div class="row-title">' + label +
        '</div>' + (badges ? '<div class="kb-badges">' + badges + "</div>" : "") + '<div class="row-sub">' + escapeHTML(sub) + '</div></div>' +
        '<button class="btn' + (cur ? " primary" : "") + '" data-kb-src="' + escapeHTML(e.source) +
        '" data-kb-ver="' + escapeHTML(ver) + '"><span class="spin"></span><span>' +
        t(cur ? "kb_store_current" : "kb_store_apply") + "</span></button></div>";
    }).join("");
    box.innerHTML = html || ('<div class="note">' + t("kb_store_empty") + "</div>");
  }
  function applyKeybox(src, ver, btn) {
    if (!src || (btn && btn.classList.contains("busy"))) return;
    setBusy(btn, true);
    cfgSet("keybox_select_source", src)
      .then(function () { return cfgSet("keybox_select_version", ver); })
      .then(function () { return run("sh " + MOD + "/features/keybox.sh 2>&1"); })
      .then(function (r) {
        setBusy(btn, false);
        if (r && (r.code === 0 || r.code === 124)) toast(t("toast_kb_applied")); else toast(t("toast_err"), "err");
        run("sh " + MOD + "/features/keybox_info.sh --fresh 2>/dev/null").then(function () {
          refresh().then(renderCatalog);
        });
      });
  }

  /* ------------------------------------------- live TAKR fresh list */
  // "Свежие keybox" lists the OPEN TAKR index (keybox.kowx712.cc/api/keyboxes),
  // which is reachable without the Cloudflare gate, so the freshest real keyboxes
  // (e.g. 84) are shown. The per-keybox download IS gated, so tapping an entry
  // opens the TAKR iframe to finish the install through the same validated path.
  // The device shell's network path (check_network pings 1.1.1.1, which many
  // networks block) often fails even when the WebView has connectivity — that is
  // why the keybox INSTALL (WebView fetch) worked but this list refresh (shell
  // fetch) did not. The index sends ACAO:* , so fetch it straight from the WebView
  // like the install does; only fall back to the shell-written cache if that fails.
  function takrNormalize(j) {
    var arr = (j && j.keyboxes) || [];
    var entries = arr.filter(function (e) { return e && e.status === "valid" && e.display !== false; })
      .sort(function (a, b) { return (Number(b.id) || 0) - (Number(a.id) || 0); })
      .map(function (e) {
        return {
          id: e.id,
          root_type: e.root_type || "",
          key_format: e.key_format || "",
          is_rkp: !!e.is_rkp,
          strongbox: /strongbox/i.test(String(e.root_type || "")) || !!e.strongbox,
          expires_at: e.nearest_expiry || ""
        };
      });
    return { ok: true, total: (typeof j.total === "number" ? j.total : arr.length), entries: entries };
  }
  function loadTakrList() {
    var box = $("kb-store-list");
    if (box && !(S.takr && S.takr.entries && S.takr.entries.length)) box.innerHTML = '<div class="note">' + t("toast_loading") + "</div>";
    return fetch(TAKR_URL + "/api/keyboxes", { cache: "no-store" })
      .then(function (r) { if (!r.ok) throw new Error("HTTP " + r.status); return r.json(); })
      .then(function (j) {
        S.takr = takrNormalize(j);
        renderTakrList();
        // Best-effort: persist the fresh list to the shell cache so a later cold
        // open shows it instantly (the JSON is small and single-line, no quotes).
        try { run("printf '%s' '" + JSON.stringify(S.takr).replace(/'/g, "'\\''") + "' > " + JSON_DIR + "/keybox_takr.json 2>/dev/null"); } catch (e) {}
        return S.takr;
      })
      .catch(function () {
        // WebView fetch failed too — fall back to the shell fetch + its cache.
        return run("sh " + MOD + "/features/keybox_takr_list.sh 2>/dev/null")
          .then(function () { return readJSON(JSON_DIR + "/keybox_takr.json"); })
          .then(function (d) { S.takr = d || { ok: false, entries: [] }; renderTakrList(); return S.takr; },
            function () { S.takr = { ok: false, entries: [] }; renderTakrList(); });
      });
  }
  function renderTakrList(again) {
    var box = $("kb-store-list"); if (!box) return;
    var d = S.takr;
    if (!d) { box.innerHTML = '<div class="note">' + t("kb_store_hint") + "</div>"; return; }
    var entries = d.entries || [];
    if (!entries.length) {
      box.innerHTML = '<div class="note">' + t(d.ok === false ? "kb_store_offline" : "kb_store_empty") + "</div>"; return;
    }
    var kb = S.keybox || {};
    box.innerHTML = entries.slice(0, 5).map(function (e) {
      var id = String(e.id);
      var badges = "";
      if (e.key_format) badges += ' <span class="badge mute">' + escapeHTML(String(e.key_format).toUpperCase()) + '</span>';
      if (e.strongbox) badges += ' <span class="badge good">STRONGBOX</span>';
      if (e.is_rkp) badges += ' <span class="badge mute">RKP</span>';
      var sub = kbExpiry(e.expires_at);
      var cur = !!(kb.installed && String(kb.source || "").toUpperCase() === "TAKR" && String(kb.source_version || "") === id);
      var br = brandInfo(kbBrandOf("TAKR", id));
      return '<div class="row">' + brandTile(br) + '<div class="row-main"><div class="row-title">' + (br ? escapeHTML(br.n) : t("takr_tag")) + ' · ' + escapeHTML(id) +
        '</div>' + (badges ? '<div class="kb-badges">' + badges + "</div>" : "") + '<div class="row-sub">' + escapeHTML(sub) + '</div></div>' +
        '<button class="btn' + (cur ? " primary" : "") + '" data-takr-id="' + escapeHTML(id) +
        '"><span class="spin"></span><span>' + t(cur ? "kb_store_current" : "kb_get") + "</span></button></div>";
    }).join("");
    if (!again) takrMakers(entries.slice(0, 5));
  }

  /* ------------------------------------------------ TAKR keybox repo */
  // TAKR (keybox.kowx712.cc) gates downloads behind Cloudflare Turnstile, which is
  // domain-locked to its own origin, so we embed the live site in an iframe (the
  // same design the keybox addon uses): the challenge is solved inside the frame, and
  // a postMessage handshake hands back a one-time download URL we fetch (the
  // service sends ACAO: *) and pipe to features/keybox_import.sh for validation.
  var TAKR_URL = "https://keybox.kowx712.cc";
  var takrPing = null;
  function takrClose() {
    var sh = $("takr-sheet"), fr = $("takr-frame");
    if (takrPing) { clearInterval(takrPing); takrPing = null; }
    if (fr) fr.src = "about:blank";
    if (sh) { if (typeof sh.close === "function") { try { sh.close(); } catch (e) {} } sh.removeAttribute("open"); }
  }
  function takrOpen() {
    var sh = $("takr-sheet"), fr = $("takr-frame"), st = $("takr-status");
    if (!sh || !fr) return;
    if (st) st.textContent = t("takr_loading");
    fr.src = TAKR_URL + "/" + (LANG === "ru" ? "ru" : "en");
    if (typeof sh.showModal === "function") { try { sh.showModal(); } catch (e) { sh.setAttribute("open", ""); } }
    else sh.setAttribute("open", "");
    if (takrPing) clearInterval(takrPing);
    takrPing = setInterval(function () {
      try { if (fr.contentWindow) fr.contentWindow.postMessage({ type: "handshake" }, TAKR_URL); } catch (e) {}
    }, 500);
  }
  // The TAKR download URL is a ONE-TIME token (single-use; GET returns 404 once
  // consumed or expired). The upstream the keybox addon fetches it EXACTLY ONCE with
  // no retry — a retry would re-hit a spent token and fail. We mirror that: one
  // fetch, default options (the token in the URL authorises it; no cookies).
  function takrFetch(url) {
    return fetch(url).then(function (r) {
      if (!r.ok) throw new Error("HTTP " + r.status);
      return r.text();
    });
  }
  // Write the keybox the way the addon does: NEVER as one giant shell argument.
  // Append the base64 in small chunks (no command-size cap, no quoting risk), then
  // decode file->file. Avoids `printf '<~27KB>' | base64 -d` as a single arg, which
  // the WebUI exec bridge can truncate.
  function takrWriteChunks(path, b64, i) {
    if (i >= b64.length) return Promise.resolve({ code: 0 });
    var part = b64.slice(i, i + 4096);
    return run("printf '%s' '" + part + "' >> " + path + " 2>&1").then(function (r) {
      if (r && r.code !== 0) return r;
      return takrWriteChunks(path, b64, i + 4096);
    });
  }
  // hint defaults to the one-time-link note (fetch-stage failures); install/write
  // stages pass their own hint so a real engine error is never masked by it.
  function takrFail(detail, hint) {
    toast(t("takr_err"), "err");
    var h = hint || t("takr_hint");
    if (typeof showLog === "function") showLog(t("takr_err"), String(detail || "") + "\n\n" + h);
  }
  function takrInstall(url, version) {
    var st = $("takr-status");
    if (st) st.textContent = t("takr_installing");
    // Sanitise the version label from the frame before it reaches the shell command.
    var ver = version ? String(version).replace(/[^A-Za-z0-9 ._-]/g, "").slice(0, 32) : "";
    var b64f = DATA + "/tmp/takr_import.b64", xmlf = DATA + "/tmp/takr_import.xml";
    return takrFetch(url).then(function (xml) {
      if (!xml || !xml.trim()) throw new Error("empty response from the catalog");
      if (/<html|cf-browser-verification|Just a moment|challenge-platform/i.test(xml))
        throw new Error("got a Cloudflare page, not a keybox");
      if (xml.indexOf("<") < 0) throw new Error("not XML (" + xml.length + " bytes)");
      var b64;
      try { b64 = btoa(unescape(encodeURIComponent(xml))); } catch (e) { b64 = btoa(xml); }
      return run("mkdir -p " + DATA + "/tmp && chmod 700 " + DATA + "/tmp 2>/dev/null; : > " + b64f)
        .then(function () { return takrWriteChunks(b64f, b64, 0); })
        .then(function (r) {
          if (r && r.code !== 0) { var we = new Error("write failed: " + (r.stderr || r.stdout || r.code)); we.hint = t("takr_hint_write"); throw we; }
          return run("base64 -d " + b64f + " > " + xmlf + " 2>&1 && rm -f " + b64f +
            " && sh " + MOD + "/features/keybox_import.sh " + xmlf + " 'TAKR' '" + ver + "' 2>&1");
        });
    }).then(function (r) {
      if (r && r.code === 0) {
        toast(t("takr_done"));
        return run("sh " + MOD + "/features/keybox_info.sh --fresh 2>/dev/null")
          .then(function () { return refresh(); }).then(function () { return loadTakrList(); });
      }
      // The importer ran but refused the keybox: show ITS message (it now always
      // prints a real reason — no more silent set -e death) with the engine hint,
      // NOT the one-time-link note (that misled us for three releases).
      var out = (r && (r.stderr || r.stdout)) ? String(r.stderr || r.stdout).replace(/\s+$/, "") : "";
      takrFail(out.split("\n").slice(-6).join("\n") || ("exit code " + (r && r.code)), t("takr_hint_engine"));
    }).catch(function (e) {
      // Fetch-stage exceptions (HTTP/CF/empty/not-XML) → default one-time-link hint;
      // write-stage attaches its own e.hint above.
      takrFail((e && e.message) ? e.message : String(e), e && e.hint);
    });
  }
  function onTakrMessage(ev) {
    if (ev.origin !== TAKR_URL) return;
    var msg = ev.data || {};
    if (msg.type === "handshake_ack") {
      if (takrPing) { clearInterval(takrPing); takrPing = null; }
      var st = $("takr-status"); if (st) st.textContent = "";
    } else if (msg.type === "download" && msg.url) {
      takrClose();
      // Prefer a number the frame itself reports; otherwise fall back to the entry
      // the user tapped in our live list. Consume the pick so it never leaks to a
      // later unrelated install.
      var ver = msg.version || msg.name || msg.label || msg.id || S.takrPick || "";
      S.takrPick = "";
      takrInstall(msg.url, ver);
    } else if (msg.type === "error" || msg.error) {
      // The frame reported a problem (e.g. its own 520) instead of a download — show
      // it rather than letting the sheet sit there silently.
      var em = msg.error || msg.message || ("HTTP " + (msg.status || "?"));
      var est = $("takr-status");
      if (est) est.textContent = t("takr_err") + ": " + em;
      toast(t("takr_err") + ": " + em + " — " + t("takr_hint"), "err");
    }
  }
  window.addEventListener("message", onTakrMessage);

  /* --------------------------------------------------- KriPIF device picker */
  function loadDevicesCached() {
    return readJSON(JSON_DIR + "/pif_devices.json").then(function (d) { S.devices = d; renderDevices(); });
  }
  function loadDevices(fresh) {
    var list = $("pif-device-sheet-list");
    if (list) list.innerHTML = '<div class="note">' + t("toast_loading") + "</div>";
    // Paint the loading note before the (blocking) list fetch, so the sheet never looks frozen.
    return nextPaint().then(function () {
      return run("sh " + MOD + "/features/pif_devices.sh list" + (fresh ? " --fresh" : "") + " 2>/dev/null");
    })
      .then(function () { return readJSON(JSON_DIR + "/pif_devices.json"); })
      .then(function (d) { S.devices = d; renderDevices(); return d; });
  }
  function deviceOpt(product, model, selected) {
    return '<button class="picker-opt" type="button" role="option" aria-selected="' + (selected ? "true" : "false") +
      '" data-product="' + escapeHTML(product) + '"><span>' + escapeHTML(model) +
      '</span><span class="dot"></span></button>';
  }
  function renderDevices() {
    var d = S.devices, pinned = (d && d.pinned) || "";
    // Picker button label: the pinned model, or "Auto".
    var cur = $("pif-device-cur");
    if (cur) {
      var name = "";
      if (pinned && d && d.devices) {
        for (var i = 0; i < d.devices.length; i++) { if (d.devices[i].product === pinned) { name = d.devices[i].model; break; } }
      }
      if (name) { cur.textContent = name; cur.removeAttribute("data-i18n"); }
      else { cur.setAttribute("data-i18n", "pif_device_auto"); cur.textContent = t("pif_device_auto"); }
    }
    // Sheet list: Auto + every Pixel, emerald radio rows (no native <select>).
    var list = $("pif-device-sheet-list"); if (!list) return;
    var html = deviceOpt("auto", t("pif_device_auto"), !pinned);
    if (d && d.devices && d.devices.length) {
      html += d.devices.map(function (x) { return deviceOpt(x.product, x.model, x.product === pinned); }).join("");
    }
    list.innerHTML = html;
  }
  function openDeviceSheet() {
    var sh = $("pif-device-sheet"); if (!sh) return;
    if (!S._devSeen) { S._devSeen = 1; }
    // Open the sheet first so it is visible, then load the list (loadDevices paints its own
    // loading note); otherwise the first open sits on a blocking fetch and looks frozen.
    if (typeof sh.showModal === "function") { try { sh.showModal(); } catch (e) { sh.setAttribute("open", ""); } }
    else sh.setAttribute("open", "");
    if (!S.devices) loadDevicesCached().then(function () { if (!(S.devices && S.devices.devices && S.devices.devices.length)) loadDevices(true); }, function () { loadDevices(true); });
  }
  function applyDevice(product) {
    var sh = $("pif-device-sheet");
    if (sh) { if (typeof sh.close === "function") { try { sh.close(); } catch (e) {} } sh.removeAttribute("open"); }
    var btn = $("pif-device-btn");
    featureRun(btn, "sh " + MOD + "/features/pif_devices.sh set " + (product || "auto") + " 2>&1", t("toast_pif_device"), {
      then: function () { loadDevices(false); }
    });
  }

  /* ------------------------------------------- file picker (folders of the phone) */
  function b64(s) { return btoa(unescape(encodeURIComponent(s))); }
  function fileRow(kind, path, name) {
    var ico = kind === "up" ? "i-up" : kind === "d" ? "i-folder" : kind === "k" ? "i-key" : "i-doc";
    return '<button class="picker-opt' + (kind === "k" ? " is-key" : "") + '" type="button" data-kind="' +
      (kind === "up" ? "d" : kind) + '" data-path="' + escapeHTML(path) +
      '"><svg class="btn-ico" viewBox="0 0 24 24" fill="none"><use href="#' + ico + '"/></svg><span>' +
      escapeHTML(name) + "</span>" + (kind === "k" ? '<span class="fb-tag">keybox</span>' : "") + "</button>";
  }
  function browseFiles(dir) {
    var list = $("file-sheet-list"), head = $("file-sheet-path"); if (!list) return;
    var turn = S.fileTurn = (S.fileTurn || 0) + 1;
    head.textContent = dir;
    list.innerHTML = '<div class="note">' + t("toast_loading") + "</div>";
    nextPaint().then(function () {
      return run("FB_DIR=$(printf '%s' '" + b64(dir) + "' | base64 -d) && sh " + MOD + "/features/file_browse.sh \"$FB_DIR\" 2>/dev/null");
    }).then(function (r) {
      if (turn !== S.fileTurn) return;
      var rows = String(r.stdout || "").split("\n").map(function (l) { var i = l.indexOf("\t"); return [l.slice(0, i), l.slice(i + 1)]; });
      var ok = r.code === 0 && rows[0][0] === "D";
      if (ok) dir = rows[0][1];
      S.fileDir = ok ? dir : "";
      head.textContent = dir;
      var base = dir === "/" ? "" : dir, rank = { d: 0, k: 1, f: 2 };
      var items = ok ? rows.filter(function (x) { return x[0] in rank; }) : [];
      items.sort(function (a, b) { return rank[a[0]] - rank[b[0]] || a[1].localeCompare(b[1]); });
      list.innerHTML = (base ? fileRow("up", base.slice(0, base.lastIndexOf("/")) || "/", t("fb_up")) : "") +
        items.map(function (x) { return fileRow(x[0], base + "/" + x[1], x[1]); }).join("") +
        (items.length ? "" : '<div class="note">' + t(ok ? "fb_empty" : "fb_denied") + "</div>");
      list.scrollTop = 0;
    });
  }
  function openFileSheet(done) {
    var sh = $("file-sheet"); if (!sh) return;
    S.fileDone = done;
    if (typeof sh.showModal === "function") { try { sh.showModal(); } catch (e) { sh.setAttribute("open", ""); } }
    else sh.setAttribute("open", "");
    browseFiles(S.fileDir || "/sdcard");
  }
  function closeFileSheet() {
    var sh = $("file-sheet"); if (!sh) return;
    S.fileTurn = (S.fileTurn || 0) + 1;
    if (typeof sh.close === "function") { try { sh.close(); } catch (e) {} } sh.removeAttribute("open");
  }
  function setSbFile(path) {
    S.sbFile = path || "";
    var el = $("sb-keybox-file-name"); if (!el) return;
    if (S.sbFile) { el.removeAttribute("data-i18n"); el.textContent = S.sbFile.slice(S.sbFile.lastIndexOf("/") + 1); }
    else { el.setAttribute("data-i18n", "fb_choose"); el.textContent = t("fb_choose"); }
  }

  /* --------------------------------------------------------------- wiring */
  function moveInd() {
    var bar = document.querySelector(".tabbar"); if (!bar) return;
    var on = bar.querySelector("button.is-active"), ind = bar.querySelector(".tab-ind");
    if (!on || !ind) return;
    ind.style.setProperty("--ind-w", on.offsetWidth + "px");
    ind.style.setProperty("--ind-x", on.offsetLeft + "px");
  }
  /* --------------------------------------------- KriPIF advanced flags editor */
  var PIF_FLAGS = ["spoofBuild", "spoofProps", "spoofProvider", "spoofVendingBuild"];
  function loadPifFlags() {
    return run("sh " + MOD + "/features/pif_flags.sh list 2>/dev/null").then(function () {
      return readJSON(JSON_DIR + "/pif_flags.json");
    }).then(function (d) {
      var f = (d && d.flags) ? d.flags : {};
      var anyOn = 0;
      PIF_FLAGS.forEach(function (name) {
        var on = String(f[name]) === "1";
        if (on) anyOn++;
        setSwitch("sw-pif-" + name, on);
      });
      var tail = $("flags-state");
      if (tail) tail.textContent = anyOn ? (anyOn + " " + t("flags_on")) : "";
    }, function () {});
  }
  function setPifFlag(el, name) {
    if (el.getAttribute("aria-busy") === "true") return;
    var next = el.getAttribute("aria-checked") !== "true";
    el.setAttribute("aria-checked", String(next));
    el.setAttribute("aria-busy", "true");
    run("sh " + MOD + "/features/pif_flags.sh set " + name + " " + (next ? 1 : 0) + " 2>&1").then(function (r) {
      el.removeAttribute("aria-busy");
      if (r && (r.code === 0 || r.code === 124)) toast(t("toast_flag_set"));
      else { setSwitch("sw-pif-" + name, !next); toast(t("toast_err"), "err"); }
      bumpDesc();
    }, function () { el.removeAttribute("aria-busy"); setSwitch("sw-pif-" + name, !next); toast(t("toast_err"), "err"); });
  }

  /* ------------------------------------------ protected-apps (target) editor */
  function teRender() {
    var list = $("te-list"); if (!list) return;
    var q = (($("te-search") || {}).value || "").trim().toLowerCase();
    var labels = S.appLabels || {};
    var apps = S.teApps || [];
    var html = "", shown = 0, on = 0, fixed = 0;
    apps.forEach(function (a) {
      // Fixed (Google/GMS) apps are always protected — target.sh --set re-adds
      // them regardless — so show and count them as ON, and lock the toggle.
      var isOn = a.fixed ? 1 : a.on;
      if (isOn) on++;
      if (a.fixed) fixed++;
      var label = labels[a.pkg] || a.pkg;
      if (q && label.toLowerCase().indexOf(q) < 0 && a.pkg.toLowerCase().indexOf(q) < 0) return;
      shown++;
      var badge = a.fixed ? '<span class="te-badge">' + escapeHTML(t("te_always")) + "</span>" : "";
      html += '<div class="te-row' + (a.fixed ? " fixed" : "") + '">' +
        '<div class="te-row-main"><div class="te-row-title">' + escapeHTML(label) + "</div>" +
        '<div class="te-row-pkg">' + escapeHTML(a.pkg) + "</div></div>" + badge +
        '<button class="switch te-sw" role="switch" aria-checked="' + (isOn ? "true" : "false") + '"' +
        (a.fixed ? ' aria-busy="true"' : "") + ' data-pkg="' + escapeHTML(a.pkg) + '"></button>' +
        "</div>";
    });
    list.innerHTML = shown ? html : '<div class="te-empty">' + escapeHTML(t("te_empty")) + "</div>";
    var cnt = $("te-count");
    if (cnt) cnt.textContent = t("te_count").replace("%s", String(on)).replace("%s", String(apps.length)) +
      (fixed ? " · " + t("te_fixed").replace("%s", String(fixed)) : "");
    var tail = $("targets-count");
    if (tail) tail.textContent = on ? String(on) : "";
  }
  function loadTargetEditor(btn) {
    if (btn && btn.classList.contains("busy")) return;
    if (btn) setBusy(btn, true);
    // Labels are best-effort: on a first-ever open app_labels.json may be absent
    // (the backend kicks off a background rebuild) — the editor still works on
    // package names and shows real labels next open.
    readJSON(DATA + "/app_labels.json").then(function (d) { S.appLabels = d || {}; }, function () { S.appLabels = {}; })
      .then(function () { return run("sh " + MOD + "/features/target.sh --editor-list 2>/dev/null"); })
      .then(function () { return readJSON(JSON_DIR + "/target_apps.json"); })
      .then(function (d) {
        if (btn) setBusy(btn, false);
        if (!d || !d.apps) { toast(t("toast_te_err"), "err"); return; }
        var labels = S.appLabels || {};
        S.teApps = d.apps.slice().sort(function (a, b) {
          if (a.on !== b.on) return a.on ? -1 : 1;
          var la = (labels[a.pkg] || a.pkg).toLowerCase(), lb = (labels[b.pkg] || b.pkg).toLowerCase();
          return la < lb ? -1 : (la > lb ? 1 : 0);
        });
        var wrap = $("te-wrap"); if (wrap) wrap.hidden = false;
        teRender();
      }, function () { if (btn) setBusy(btn, false); toast(t("toast_te_err"), "err"); });
  }
  function teToggle(pkg) {
    var apps = S.teApps || [];
    for (var i = 0; i < apps.length; i++) {
      if (apps[i].pkg === pkg) { if (apps[i].fixed) return; apps[i].on = apps[i].on ? 0 : 1; break; }
    }
    teRender();
  }
  function teBulk(on) {
    (S.teApps || []).forEach(function (a) { if (!a.fixed) a.on = on ? 1 : 0; });
    teRender();
  }
  function teApply(btn) {
    if (btn.classList.contains("busy")) return;
    var apps = S.teApps || [];
    var sel = [];
    apps.forEach(function (a) {
      if (a.on && !a.fixed && /^[A-Za-z0-9._]+$/.test(a.pkg)) sel.push(a.pkg);
    });
    setBusy(btn, true);
    var tmp = DATA + "/cache/te_set.txt";
    var pre = "mkdir -p " + DATA + "/cache && ";
    // One package per line via printf's repeated format (each arg on its own
    // line). The fixed Google/GMS apps are re-added by target.sh --set itself, so
    // they are intentionally left out of the selection. Empty selection => just
    // the fixed apps remain (never fewer).
    var write = sel.length
      ? "printf '%s\\n' " + sel.map(function (p) { return "'" + p + "'"; }).join(" ") + " > " + tmp
      : ": > " + tmp;
    var cmd = pre + write + " && sh " + MOD + "/features/target.sh --set " + tmp + " 2>&1";
    run(cmd).then(function (r) {
      setBusy(btn, false);
      if (r && (r.code === 0 || r.code === 124)) toast(t("toast_targets_saved"));
      else toast(t("toast_err"), "err");
      bumpDesc();
      var cntOn = 0; apps.forEach(function (a) { if (a.on) cntOn++; });
      var tail = $("targets-count"); if (tail) tail.textContent = cntOn ? String(cntOn) : "";
    }, function () { setBusy(btn, false); toast(t("toast_err"), "err"); });
  }

  function switchTo(view) {
    $$(".view").forEach(function (v) { v.hidden = (v.id !== "v-" + view); });
    // Tag the root with the active view so CSS can tailor each tab — notably the
    // overview, which is laid out to fit any screen/DPI with no scroll.
    document.documentElement.setAttribute("data-view", view);
    $$(".tabbar button").forEach(function (b) {
      var cur = b.getAttribute("data-view") === view;
      b.classList.toggle("is-active", cur);
      if (cur) b.setAttribute("aria-current", "page"); else b.removeAttribute("aria-current");
    });
    moveInd();
    if (view === "keybox" && !S._catSeen) {
      S._catSeen = 1;
      // Show the cached live-TAKR list at once, then refresh it from the open
      // keybox.kowx712.cc index so the freshest keyboxes are selectable.
      readJSON(JSON_DIR + "/keybox_takr.json").then(function (d) {
        if (d && d.entries && d.entries.length) { S.takr = d; renderTakrList(); }
        loadTakrList();
      }, function () { loadTakrList(); });
    }
    if (view === "engine" && !S._devSeen) {
      S._devSeen = 1;
      // Defer the engine's shell-backed loads to AFTER the tab has painted, so the
      // switch feels instant instead of blocking on pif_devices / pif_flags execs.
      window.setTimeout(function () { loadDevicesCached(); loadPifFlags(); }, 0);
    }
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function setTheme(th) {
    if (th !== "dark" && th !== "light" && th !== "glass") th = "dark";
    document.documentElement.setAttribute("data-theme", th);
    var tc = document.querySelector('meta[name="theme-color"]');
    if (tc) tc.setAttribute("content", th === "light" ? "#eef3f0" : (th === "glass" ? "#03100c" : "#000000"));
    $$(".theme-choice").forEach(function (b) {
      b.setAttribute("aria-checked", b.getAttribute("data-theme-choice") === th ? "true" : "false");
    });
    try { localStorage.setItem("krintegrity.theme", th); } catch (e) {}
  }
  function updateLangCode() {
    var el = $("lang-code");
    if (el) el.textContent = String(LANG || "ru").slice(0, 2).toUpperCase();
  }

  function buildLangMenu() {
    var m = $("lang-menu");
    m.innerHTML = "";
    LANGS.forEach(function (l) {
      var b = document.createElement("button");
      b.setAttribute("role", "menuitem");
      b.textContent = l.label;
      if (l.code === LANG) b.setAttribute("aria-current", "true");
      b.addEventListener("click", function () {
        LANG = l.code;
        try { localStorage.setItem("krintegrity.lang", LANG); } catch (e) {}
        closeLang();
        buildLangMenu();
        updateLangCode();
        applyI18n();
      });
      m.appendChild(b);
    });
  }
  function openLang() { $("lang-menu").classList.add("open"); $("btn-lang").setAttribute("aria-expanded", "true"); }
  function closeLang() { $("lang-menu").classList.remove("open"); $("btn-lang").setAttribute("aria-expanded", "false"); }

  function buildDiagnostics() {
    var info = S.info || {}, kb = S.keybox || {}, ks = S.keystore || {};
    var ver = computeVerdict();
    var L = [];
    L.push("KRINTEGRITY " + (info.version || "V1"));
    L.push("verdict: " + (ver.strong === "ok" ? "STRONG" : (ver.device === "ok" ? "DEVICE" : "BASIC")));
    if (S.integrity) L.push("live: " + S.integrity.level + (S.integrity.reason ? " (" + S.integrity.reason + ")" : "") + " engine=" + S.integrity.engine + (S.integrity.confirmed ? " google=confirmed" : " google=not-asked"));
    L.push("android: " + (info.android || "?") + "  kernel: " + (info.kernel || "?"));
    L.push("root: " + (info.root || "?") + " " + (info.root_sol || ""));
    L.push("patch: " + (info.security_patch || "?"));
    L.push("engine: requested=" + engineLabel(String(cfg("keystore_manager", "auto"))) +
      " active=" + (ks.name || "none") + " id=" + (ks.id || "?") + " format=" + (ks.format || "?") +
      " pending=" + (ks.pending === true ? "yes" : (ks.pending === false ? "no" : "unknown")) +
      " running=" + (ks.running === true ? "yes" : (ks.running === false ? "no" : "unknown")));
    L.push("pif: " + (info.pif_model || "none"));
    L.push("keybox: " + (kb.installed ? ((sourceLabel(kb.source) || "?") + " " + (kb.text || kb.source_version || "") +
      "  cert=" + (kb.cert_validity || "?") +
      (kb.revoked ? " REVOKED" : "") + (kb.expired ? " EXPIRED" : "") + (kb.aosp ? " AOSP" : "")) : "missing"));
    if (kb.installed && (kb.rkp_vb_state || kb.rkp_brand || kb.rkp_distinct_intermediates !== undefined)) {
      var sbOverride = kb.strongbox_override || {};
      L.push("rkp: brand=" + (kb.rkp_brand || "unknown") + " vb_state=" + (kb.rkp_vb_state || "unknown") +
        (kb.rkp_sb_present === true ? " sb=yes" : "") +
        (kb.rkp_distinct_intermediates === false ? " SHARED-INTERMEDIATE" :
          (kb.rkp_distinct_intermediates === true ? " distinct-intermediates" : " intermediates=unknown")) +
        " sb_override=" + (sbOverride.installed === true ?
          ((sbOverride.level || "unknown") + "/" + (sbOverride.cert_validity || "unknown")) : "not-installed"));
    }
    L.push("auto: target=" + cfg("toggle_auto_target", "1") + " autopif=" + cfg("toggle_autopif", "0") +
      " kbwatch=" + cfg("toggle_keybox_info", "1") + " sched=" + cfg("toggle_scheduler", "1"));
    return L.join("\n");
  }

  function renderSelftest() {
    var box = $("selftest-list"), sum = $("selftest-sum");
    if (!box) return;
    var d = S.selftest;
    if (!d || !d.checks) { box.innerHTML = ""; if (sum) sum.hidden = true; return; }
    var cls = { pass: "good", warn: "warn", fail: "bad" };
    box.innerHTML = d.checks.map(function (c) {
      var k = cls[c.status] || "mute";
      return '<div class="row"><div class="row-main"><div class="row-title">' +
        '<span class="badge ' + k + '">' + escapeHTML(t("st_" + c.status)) + "</span> " +
        escapeHTML(t("st_" + c.id)) + '</div><div class="row-sub">' + escapeHTML(c.detail || "") + "</div></div></div>";
    }).join("");
    if (sum) {
      var s = d.summary || {};
      sum.hidden = false;
      sum.textContent = (s.pass || 0) + " " + t("st_pass") + " · " + (s.warn || 0) + " " + t("st_warn") + " · " + (s.fail || 0) + " " + t("st_fail");
    }
  }
  function runSelftest(btn) {
    if (btn && btn.classList.contains("busy")) return;
    setBusy(btn, true);
    var box = $("selftest-list"); if (box) box.innerHTML = '<div class="note">' + t("toast_loading") + "</div>";
    run("sh " + MOD + "/features/selftest.sh 2>/dev/null").then(function (r) {
      return readJSON(JSON_DIR + "/selftest.json").then(function (d) { return { d: d, code: r ? r.code : 1 }; });
    }).then(function (x) {
      setBusy(btn, false);
      var d = x.d;
      // selftest.sh writes ok:false up front and ok:true only when it finishes, so a
      // run cut off by the 30s exec timeout leaves ok:false — never render a stale or
      // empty report as current; show "incomplete, tap again" instead.
      if (!d || d.ok === false || !d.checks || !d.checks.length) {
        S.selftest = null;
        var sum = $("selftest-sum"); if (sum) sum.hidden = true;
        if (box) box.innerHTML = '<div class="note">' + t("st_timeout") + "</div>";
        toast(t("st_timeout"), "err");
        return;
      }
      S.selftest = d; renderSelftest();
      var failed = !!(d.summary && d.summary.fail);
      toast(failed ? t("toast_err") : t("toast_done"), failed ? "err" : "");
    }, function () { setBusy(btn, false); toast(t("toast_err"), "err"); });
  }

  function copyDiag() {
    var text = buildDiagnostics();
    if (S.stack) text += "\n\n--- stack ---\n" + S.stack.trim();
    if (S.selftest && S.selftest.checks) {
      text += "\n\n--- self-test ---\n" + S.selftest.checks.map(function (c) {
        return "[" + c.status + "] " + c.id + ": " + (c.detail || "");
      }).join("\n");
    }
    function fallback() {
      try {
        var ta = document.createElement("textarea");
        ta.value = text; ta.style.position = "fixed"; ta.style.opacity = "0";
        document.body.appendChild(ta); ta.select();
        var ok = document.execCommand("copy"); document.body.removeChild(ta);
        toast(ok ? t("toast_copied") : t("toast_copyfail"), ok ? "" : "err");
      } catch (e) { showLog(t("dv_copy"), text); }
    }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () { toast(t("toast_copied")); }, fallback);
    } else fallback();
  }

  function onSwitch(el, key, defOn) {
    if (el.getAttribute("aria-busy") === "true") return;
    var next = el.getAttribute("aria-checked") !== "true";
    el.setAttribute("aria-checked", String(next));
    el.setAttribute("aria-busy", "true");
    cfgSet(key, next ? 1 : 0).then(function () {
      el.removeAttribute("aria-busy");
      toast(t("toast_saved"));
    });
  }

  function init() {
    // restore prefs
    var savedTheme = document.documentElement.getAttribute("data-theme") || "dark";
    try {
      savedTheme = localStorage.getItem("krintegrity.theme") || savedTheme;
      var lg = localStorage.getItem("krintegrity.lang"); if (lg && I18N[lg]) LANG = lg;
    } catch (e) {}
    setTheme(savedTheme);
    buildLangMenu();
    updateLangCode();

    // header — segmented theme switch (dark / light / glass)
    $$(".theme-choice").forEach(function (b) {
      b.addEventListener("click", function () { setTheme(b.getAttribute("data-theme-choice")); });
    });
    $("btn-reload").addEventListener("click", function () {
      $("btn-reload").style.transform = "rotate(360deg)";
      setTimeout(function () { $("btn-reload").style.transform = ""; }, 400);
      refresh().then(function () { toast(t("toast_done")); });
      loadSetup();
    });
    $("btn-lang").addEventListener("click", function (e) {
      e.stopPropagation();
      if ($("lang-menu").classList.contains("open")) closeLang(); else openLang();
    });
    document.addEventListener("click", function (e) {
      if (!e.target.closest(".pop")) closeLang();
    });

    // tabs
    $$(".tabbar button").forEach(function (b) {
      b.addEventListener("click", function () { clearTab(); switchTo(b.getAttribute("data-view")); });
    });
    moveInd();
    requestAnimationFrame(function () { var bar = document.querySelector(".tabbar"); if (bar) bar.classList.add("ind-anim"); fitBrand(); });
    window.addEventListener("resize", function () { moveInd(); fitBrand(); });

    // overview
    $("btn-rite").addEventListener("click", doRite);
    (function () {
      var tg = $("tg-link");
      if (tg) tg.addEventListener("click", function (e) {
        e.preventDefault();
        run("am start -a android.intent.action.VIEW -d 'tg://resolve?domain=KRILIKD' >/dev/null 2>&1 || am start -a android.intent.action.VIEW -d 'https://t.me/KRILIKD' >/dev/null 2>&1");
      });
    })();
    (function () {
      var tbtn = $("btn-targets-list");
      if (!tbtn) return;
      tbtn.addEventListener("click", function () { loadTargetEditor(tbtn); });
      var teList = $("te-list");
      if (teList) teList.addEventListener("click", function (e) {
        var sw = e.target.closest(".te-sw"); if (!sw) return;
        if (sw.getAttribute("aria-busy") === "true") return;   // fixed rows are locked on
        teToggle(sw.getAttribute("data-pkg"));
      });
      var teSearch = $("te-search");
      if (teSearch) teSearch.addEventListener("input", teRender);
      var teAll = $("te-all");
      if (teAll) teAll.addEventListener("click", function () { teBulk(true); });
      var teNone = $("te-none");
      if (teNone) teNone.addEventListener("click", function () { teBulk(false); });
      var teApplyBtn = $("te-apply");
      if (teApplyBtn) teApplyBtn.addEventListener("click", function () { teApply(teApplyBtn); });
    })();

    // keybox
    $("btn-kb-check").addEventListener("click", function () {
      featureRun($("btn-kb-check"), "sh " + MOD + "/features/keybox_info.sh --fresh 2>&1", t("toast_done"));
    });
    // "Проверить" re-validates the current keybox; "Репозиторий" (btn-kb-takr, below)
    // opens the TAKR picker to fetch a fresh one. They used to be duplicated by a
    // separate "Обновить keybox" button that also opened the picker — removed, so
    // the keybox status + fresh catalog now live in one card with no overlap.
    var swKbPin = $("sw-kb-pin"); if (swKbPin) swKbPin.addEventListener("click", function () { onSwitch(this, "toggle_keybox_pin"); });
    var swKbSmart = $("sw-kb-smart"); if (swKbSmart) swKbSmart.addEventListener("click", function () { onSwitch(this, "toggle_keybox_smart"); });
    $("sw-force-keybox").addEventListener("click", function () { onSwitch(this, "toggle_keybox_auto_replace"); });
    $("sw-kb-watch").addEventListener("click", function () { onSwitch(this, "toggle_keybox_info"); renderKbInterval(); });
    $$("#seg-kb-interval button").forEach(function (b) {
      b.addEventListener("click", function () { applyKbInterval(b.getAttribute("data-hours")); });
    });
    var _kbIntApply = $("btn-kb-interval-apply"), _kbIntInput = $("kb-interval-input");
    if (_kbIntApply && _kbIntInput) {
      _kbIntApply.addEventListener("click", function () { applyKbInterval(_kbIntInput.value); });
      _kbIntInput.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); applyKbInterval(_kbIntInput.value); } });
    }

    // keybox storage (browse keybox repo, like the keybox addon)
    var kbStoreRefresh = $("btn-kb-store-refresh");
    if (kbStoreRefresh) kbStoreRefresh.addEventListener("click", function () {
      if (kbStoreRefresh.classList.contains("busy")) return;
      setBusy(kbStoreRefresh, true);
      loadTakrList().then(function () { setBusy(kbStoreRefresh, false); }, function () { setBusy(kbStoreRefresh, false); });
    });
    var kbStoreSearch = $("kb-store-search");
    if (kbStoreSearch) kbStoreSearch.addEventListener("input", renderCatalog);
    var kbStoreList = $("kb-store-list");
    if (kbStoreList) kbStoreList.addEventListener("click", function (e) {
      var b = e.target.closest("[data-takr-id]"); if (!b) return;
      // The fresh index is open, but the keybox download is Cloudflare-gated, so
      // finish inside the TAKR iframe (which clears the challenge). Remember the
      // number the user picked so the installed keybox is stamped with it — the
      // TAKR index carries no per-keybox serial to match against afterwards, so
      // the user's explicit choice is the only truthful source for the number.
      S.takrPick = String(b.getAttribute("data-takr-id") || "").replace(/[^0-9]/g, "");
      toast(t("takr_pick").replace("%s", b.getAttribute("data-takr-id")));
      takrOpen();
    });

    // keybox — TAKR repo (iframe, like the keybox addon)
    var kbTakr = $("btn-kb-takr");
    if (kbTakr) kbTakr.addEventListener("click", takrOpen);
    var takrSheet = $("takr-sheet");
    var takrCloseBtn = $("takr-close");
    if (takrCloseBtn) takrCloseBtn.addEventListener("click", takrClose);
    if (takrSheet) takrSheet.addEventListener("click", function (e) { if (e.target === takrSheet) takrClose(); });

    // engine
    $$("#seg-engine button").forEach(function (b) {
      b.addEventListener("click", function () {
        var e = b.getAttribute("data-engine");
        $$("#seg-engine button").forEach(function (x) { x.setAttribute("aria-pressed", String(x === b)); });
        cfgSet("keystore_manager", e).then(function () { toast(t("toast_reboot")); render(); });
      });
    });
    $("btn-pif-update").addEventListener("click", function () {
      featureRun($("btn-pif-update"), "sh " + MOD + "/features/pif.sh 2>&1", t("toast_done"));
    });
    $("btn-google").addEventListener("click", askGoogle);
    $("btn-gms-reset").addEventListener("click", function () { resetGms(this); });
    $("lodge-hide").addEventListener("click", function () { lodge("hide"); });
    var gmsBtn = $("btn-gms-refresh");
    if (gmsBtn) gmsBtn.addEventListener("click", function () {
      confirmSheet(t("en_gms_refresh"), t("gms_confirm"), t("en_gms_refresh")).then(function (ok) {
        if (!ok) return;
        featureRun(gmsBtn, "sh " + MOD + "/features/gms.sh --refresh 2>&1", t("toast_gms_done"), {
          okCheck: function (r) { return r.code === 0 || r.code === 124; }
        });
      });
    });
    PIF_FLAGS.forEach(function (name) {
      var sw = $("sw-pif-" + name);
      if (sw) sw.addEventListener("click", function () { setPifFlag(sw, name); });
    });
    var pifDevBtn = $("pif-device-btn");
    if (pifDevBtn) pifDevBtn.addEventListener("click", openDeviceSheet);
    var pifDevList = $("pif-device-sheet-list");
    if (pifDevList) pifDevList.addEventListener("click", function (e) {
      var o = e.target.closest("[data-product]"); if (!o) return;
      applyDevice(o.getAttribute("data-product"));
    });
    var pifDevSheet = $("pif-device-sheet");
    function closeDevSheet() {
      var sh = $("pif-device-sheet"); if (!sh) return;
      if (typeof sh.close === "function") { try { sh.close(); } catch (e) {} } sh.removeAttribute("open");
    }
    var pifDevClose = $("pif-device-sheet-close");
    if (pifDevClose) pifDevClose.addEventListener("click", closeDevSheet);
    // tap on the dim backdrop (the dialog element itself) closes the sheet
    if (pifDevSheet) pifDevSheet.addEventListener("click", function (e) { if (e.target === pifDevSheet) closeDevSheet(); });
    var pifDevRefresh = $("btn-pif-device-refresh");
    if (pifDevRefresh) pifDevRefresh.addEventListener("click", function () {
      if (pifDevRefresh.classList.contains("busy")) return;
      setBusy(pifDevRefresh, true);
      loadDevices(true).then(function () { setBusy(pifDevRefresh, false); }, function () { setBusy(pifDevRefresh, false); });
    });
    $("sw-auto-target").addEventListener("click", function () { onSwitch(this, "toggle_auto_target"); });
    $("sw-autopif").addEventListener("click", function () { onSwitch(this, "toggle_autopif"); });
    $("sw-scheduler").addEventListener("click", function () { onSwitch(this, "toggle_scheduler"); });
    var swSbMask = $("sw-sb-mask");
    if (swSbMask) swSbMask.addEventListener("click", function () { onSwitch(this, "toggle_mask_strongbox"); });
    var sbImportBtn = $("btn-sb-keybox-import"), sbFileBtn = $("sb-keybox-file");
    function pickSbKeybox() { openFileSheet(setSbFile); }
    if (sbFileBtn) sbFileBtn.addEventListener("click", pickSbKeybox);
    if (sbImportBtn) sbImportBtn.addEventListener("click", function () {
      if (!S.sbFile) { pickSbKeybox(); return; }
      var cmd = "SB_PATH=$(printf '%s' '" + b64(S.sbFile) + "' | base64 -d) && sh " +
        MOD + "/features/strongbox_keybox.sh import \"$SB_PATH\" 2>&1";
      featureRun(sbImportBtn, cmd, t("sb_keybox_imported"), {
        then: function (r) { if (r.code === 0) setSbFile(""); }
      });
    });
    var fileSheet = $("file-sheet"), fileList = $("file-sheet-list"), fileClose = $("file-sheet-close");
    if (fileClose) fileClose.addEventListener("click", closeFileSheet);
    if (fileSheet) fileSheet.addEventListener("click", function (e) { if (e.target === fileSheet) closeFileSheet(); });
    if (fileList) fileList.addEventListener("click", function (e) {
      var o = e.target.closest("[data-path]"); if (!o) return;
      var path = o.getAttribute("data-path");
      if (o.getAttribute("data-kind") === "d") { browseFiles(path); return; }
      var done = S.fileDone; closeFileSheet();
      if (done) done(path);
    });
    var sbRemoveBtn = $("btn-sb-keybox-remove");
    if (sbRemoveBtn) sbRemoveBtn.addEventListener("click", function () {
      confirmSheet(t("sb_keybox_remove"), t("sb_keybox_remove_confirm"), t("sb_keybox_remove")).then(function (ok) {
        if (!ok) return;
        featureRun(sbRemoveBtn, "sh " + MOD + "/features/strongbox_keybox.sh remove 2>&1", t("sb_keybox_removed"));
      });
    });

    // security patch
    var swPatch = $("sw-patch");
    if (swPatch) swPatch.addEventListener("click", function () { onSwitch(this, "toggle_action_security_patch"); });
    $$("#seg-patch button").forEach(function (b) {
      b.addEventListener("click", function () {
        var p = b.getAttribute("data-patch");
        $$("#seg-patch button").forEach(function (x) { x.setAttribute("aria-pressed", String(x === b)); });
        // Single source: enable the chosen one, disable the others (the backend
        // otherwise treats device→bulletin→synthetic as a fallback chain).
        cfgSet("toggle_action_security_patch_device", p === "device" ? 1 : 0)
          .then(function () { return cfgSet("toggle_action_security_patch_bulletin", p === "bulletin" ? 1 : 0); })
          .then(function () { return cfgSet("toggle_action_security_patch_synthetic", p === "synthetic" ? 1 : 0); })
          .then(function () { toast(t("toast_reboot")); });
      });
    });
    var patchApply = $("btn-patch-apply"), patchDate = $("patch-date");
    if (patchApply && patchDate) patchApply.addEventListener("click", function () {
      if (patchApply.classList.contains("busy")) return;
      var d = (patchDate.value || "").trim();
      if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) { toast(t("toast_patch_bad"), "err"); return; }
      setBusy(patchApply, true);
      run("sh " + MOD + "/features/security_patch.sh --set " + d + " 2>&1").then(function (r) {
        setBusy(patchApply, false);
        if (r && r.code === 0) {
          toast(t("toast_patch_set"));
          var pc = $("patch-cur"); if (pc) pc.textContent = d;
          // device-info.sh re-reads the active engine's patch into info.json, so the
          // overview/device patch and this label reflect the new value after refresh.
          run("sh " + MOD + "/webroot/common/device-info.sh >/dev/null 2>&1").then(function () { refresh(); });
        } else {
          toast(t("toast_err"), "err");
        }
      });
    });

    // device
    var btnSelftest = $("btn-selftest");
    if (btnSelftest) btnSelftest.addEventListener("click", function () { runSelftest(btnSelftest); });
    $("btn-copy").addEventListener("click", copyDiag);
    $("btn-logs").addEventListener("click", function () {
      var btn = $("btn-logs"); setBusy(btn, true);
      readFile(DATA + "/log/action.log").then(function (txt) {
        setBusy(btn, false);
        showLog(t("logs_title"), txt || "—");
      });
    });

    // Brotherhood links open the GitHub profile in the system browser (like the Telegram
    // button), instead of navigating this WebView off "Device". A back/swipe-back from the
    // browser then returns here still on "Device" — and if the manager reloaded us, the
    // remembered tab below restores it.
    (function () {
      var cb = $("credits-body");
      if (cb) cb.addEventListener("click", function (e) {
        var a = e.target && e.target.closest ? e.target.closest("a[href^='http']") : null;
        if (!a) return;
        e.preventDefault();
        rememberTab("device");
        run("am start -a android.intent.action.VIEW -d '" + a.getAttribute("href").replace(/'/g, "") + "' >/dev/null 2>&1");
      });
    })();

    // Returned from an external profile and the WebUI was reloaded? Restore the tab the user
    // left (fresh hint only), not the default overview.
    try {
      var _rt = JSON.parse(localStorage.getItem("krintegrity.returnTab") || "null");
      clearTab();
      if (_rt && _rt.v && (Date.now() - (_rt.t || 0)) < 600000 && document.getElementById("v-" + _rt.v)) switchTo(_rt.v);
    } catch (e) {}

    // Swipe left/right between tabs (like AutoSystemBoost): overview ↔ keybox ↔ engine ↔ device.
    (function () {
      var ORDER = ["overview", "keybox", "engine", "device"];
      var x0 = null, y0 = null, t0 = 0, tracking = false, swiped = false;
      function cur() { var i = ORDER.indexOf(document.documentElement.getAttribute("data-view")); return i < 0 ? 0 : i; }
      document.addEventListener("touchstart", function (e) {
        // Clear any stale suppression FIRST. A swipe past the touch slop makes Chromium drop the
        // trailing click, so `swiped` set on the last swipe may never have been consumed; without
        // this reset it would swallow this new, deliberate tap (a "tap twice" bug on the tab bar).
        swiped = false;
        if (e.touches && e.touches.length > 1) { tracking = false; return; }
        if (document.querySelector("dialog[open]")) { tracking = false; x0 = null; return; }
        var tg = e.target;
        if (tg && tg.closest && tg.closest("input,select,textarea,[type=range],iframe,.picker-list")) { tracking = false; x0 = null; return; }
        var t = e.touches[0]; x0 = t.clientX; y0 = t.clientY; t0 = Date.now(); tracking = true;
      }, { passive: true });
      document.addEventListener("touchend", function (e) {
        if (!tracking || x0 === null) return; tracking = false;
        var t = (e.changedTouches && e.changedTouches[0]) || e;
        var dx = t.clientX - x0, dy = t.clientY - y0, dt = Date.now() - t0; x0 = y0 = null;
        if (dt > 800 || Math.abs(dx) < 55 || Math.abs(dy) > Math.abs(dx) * 0.6) return;
        var i = cur(), ni = dx < 0 ? Math.min(ORDER.length - 1, i + 1) : Math.max(0, i - 1);
        // Arm suppression on ANY tab-changing swipe (bar or content): if the WebView then
        // synthesizes one trailing click it must not fall through onto a control in the view we
        // just swapped in (e.g. a toggle or the rite button). touchstart above re-arms per gesture.
        if (ni !== i) { swiped = true; clearTab(); switchTo(ORDER[ni]); }
      }, { passive: true });
      document.addEventListener("click", function (e) {
        if (!swiped) return; swiped = false;   // swallow only the single trailing click of the swipe
        e.stopPropagation(); e.preventDefault();
      }, true);
    })();

    applyI18n();
    // first paint: probe bridge, then load the state snapshot
    probeBridge().then(function () {
      return loadState();
    }).then(function (ok) {
      render(); loadSetup(); loadStack(); loadCredits().then(render);
      nextPaint().then(function () { return liveCheck(true); });
      gcRestore();
      document.addEventListener("visibilitychange", function () { if (!document.hidden) { pollGoogle(); liveCheck(false); } });
      window.setInterval(function () { if (!$("v-overview").hidden) liveCheck(false); }, 60000);
      // Self-heal: the bridge works but there is no snapshot yet (the boot
      // pipeline did not finish, or the module was just updated). Rebuild the
      // read-only producers live and reload, so the UI shows real device data
      // without waiting for a reboot. These are info-only scripts — no changes
      // to the system — so running them on open is safe.
      if (BRIDGE_OK && !ok) {
        run("sh " + MOD + "/features/keystore_info.sh >/dev/null 2>&1; " +
            "sh " + MOD + "/features/modules_state.sh >/dev/null 2>&1; " +
            "sh " + MOD + "/features/keybox_info.sh --if-needed >/dev/null 2>&1; " +
            "sh " + MOD + "/webroot/common/device-info.sh >/dev/null 2>&1")
          .then(function () { return loadState(); })
          .then(function () { render(); });
      }
    });
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})();
