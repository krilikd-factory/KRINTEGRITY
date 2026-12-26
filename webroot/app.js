/* KRINTEGRITY WebUI — control logic
 * Talks to the on-device scripts through the root-manager bridge (kernelsu.js).
 * Reads the combined webroot/json/state.json snapshot, drives the integrity
 * pipeline and keystore/engine/keybox/PIF features, writes config via cfg.sh. */
(function () {
  "use strict";

  var exec = window.__ksu_exec || function () {
    return Promise.resolve({ code: 127, stdout: "", stderr: "no bridge" });
  };

  var MOD = "/data/adb/modules/krintegrity";
  var DATA = "/data/adb/specter";
  var CFG_SH = MOD + "/webroot/common/cfg.sh";
  var JSON_DIR = MOD + "/webroot/json";

  var S = { info: null, keybox: null, keystore: null, modules: null, config: {}, setup: null };
  var BRIDGE_OK = true;

  var $ = function (id) { return document.getElementById(id); };
  var $$ = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };

  /* ------------------------------------------------------------------ i18n */
  var LANGS = [
    { code: "ru", label: "Русский" },
    { code: "en", label: "English" }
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
      hero_loading: "Чтение состояния…",
      hero_nobridge: "Откройте WebUI через менеджер root (KernelSU/Magisk/APatch)",
      v_strong: "ПОЛНАЯ ЦЕЛОСТНОСТЬ", v_device: "ЦЕЛОСТНОСТЬ УСТРОЙСТВА",
      v_basic: "БАЗОВАЯ ЦЕЛОСТНОСТЬ", v_none: "ЦЕЛОСТНОСТЬ НЕ ГОТОВА",
      d_strong: "STRONG достижим — keybox здоров, движок активен",
      d_device: "DEVICE готов — для STRONG нужен здоровый keybox",
      d_basic: "Базовый уровень; настройте keybox и отпечаток",
      d_none: "Проведите ритуал, чтобы настроить защиту",
      ov_status: "Состояние защиты", ov_keybox: "Keybox", ov_engine: "Движок аттестации",
      ov_pif: "Отпечаток (PIF)", ov_patch: "Патч безопасности", ov_updated: "обновлено",
      kb_title: "Keybox аттестации", kb_state: "Статус", kb_source: "Источник", kb_version: "Версия",
      kb_validity: "Сертификат", kb_expires: "Истекает", kb_serial: "Серийный №",
      kb_check: "Проверить", kb_update: "Обновить keybox",
      kb_auto_title: "Автоматика keybox",
      kb_auto_replace: "Автозамена нездорового keybox",
      kb_auto_replace_sub: "Менять AOSP/отозванный/просроченный при ритуале",
      kb_proactive: "Упреждающее обновление",
      kb_proactive_sub: "Планировщик следит за свежестью каждый час",
      kb_store_title: "Хранилище keybox", kb_store_search: "Поиск по источнику…",
      kb_store_hint: "Нажмите «обновить», чтобы загрузить каталог.",
      kb_store_empty: "Ничего не найдено", kb_store_offline: "Каталог недоступен (нет сети?)",
      kb_store_apply: "Применить", kb_store_current: "Активен",
      takr_title: "Свежий keybox (TAKR)",
      takr_sub: "Репозиторий KOWX712 (Tricky Addon Keybox Repository) — самые свежие hardware-кейбоксы. Проверку Cloudflare пройдёт встроенная страница; выбранный keybox скачается и установится автоматически.",
      takr_open: "Открыть репозиторий TAKR", takr_loading: "Загрузка репозитория…",
      takr_installing: "Устанавливаю keybox…", takr_done: "Keybox из TAKR установлен",
      takr_err: "Не удалось получить keybox", takr_offline: "Нет сети",
      takr_hint: "Ссылка одноразовая — переоткрой репозиторий и выбери keybox заново.",
      en_pif_device: "Устройство Pixel", en_pif_device_apply: "Применить устройство",
      en_pif_device_reload: "Обновить список", pif_device_auto: "Авто (случайный Pixel)",
      pif_device_hint: "Обновите список, затем выберите модель",
      pif_sheet_title: "Устройство Pixel", pif_sheet_sub: "PIF подставит профиль выбранного Pixel. «Авто» берёт случайный свежий Pixel при каждом ритуале.",
      toast_kb_applied: "Keybox выбран — применяется", toast_pif_device: "Профиль устройства применяется",
      toast_loading: "Загрузка…",
      en_title: "Движок аттестации", en_auto: "Авто", en_auto_sub: "рекоменд.",
      en_teesim_sub: "программный TEE", en_ts_sub: "аппаратный",
      en_note: "TEE-Simulator выдаёт STRONG даже при сломанном аппаратном TEE (teeBroken). Применяется после перезагрузки.",
      en_pif_title: "Play Integrity Fix", en_pif_model: "Профиль устройства", en_pif_update: "Обновить отпечаток",
      en_wv_title: "Widevine L1", en_wv_run: "Восстановить L1",
      en_wv_note: "Восстановление уровня защиты DRM L1 для HD-стриминга. Делайте это осознанно.",
      en_wv_boot: "Восстанавливать при ритуале", en_wv_boot_sub: "Впрыск L1 в составе «Освятить» (кроме первой загрузки)",
      en_wv_confirm: "Запустить впрыск аттестации Widevine? Требуется устройство Qualcomm и сеть.",
      en_auto_title: "Автоматика",
      en_auto_target: "Авто-таргетинг приложений",
      en_auto_target_sub: "Новые приложения берутся под защиту автоматически",
      en_autopif: "Авто-обновление отпечатка", en_autopif_sub: "Свежий профиль Pixel раз в сутки",
      en_scheduler: "Фоновый планировщик", en_scheduler_sub: "Следит за keybox, таргетами и отпечатком",
      dv_title: "Устройство", dv_android: "Android", dv_kernel: "Ядро", dv_root: "Root",
      dv_patch: "Патч безопасности", dv_profile: "Профиль PIF", dv_engine: "Движок", dv_module: "KRINTEGRITY",
      dv_diag: "Диагностика", dv_copy: "Копировать", dv_logs: "Журнал", dv_credits: "Братство авторов",
      cancel: "Отмена", confirm: "Подтвердить", close: "Закрыть", run: "Запустить",
      foot_by: "ложа krilikd",
      st_installed: "установлен", st_missing: "не установлен", st_aosp: "AOSP (заменить)",
      kb_expires_soon: "Keybox скоро истекает —",
      st_revoked: "отозван", st_expired: "просрочен", st_softban: "soft-ban", st_valid: "здоров",
      st_on: "вкл", st_off: "выкл", st_none: "нет", st_valid_cert: "действителен", st_invalid_cert: "недействителен",
      e_auto: "Авто", e_teesim: "TEE-Simulator", e_trickystore: "TrickyStore",
      toast_saved: "Сохранено", toast_reboot: "Применится после перезагрузки",
      toast_copied: "Скопировано в буфер", toast_copyfail: "Не удалось скопировать",
      toast_err: "Ошибка — см. журнал", toast_done: "Готово", toast_nonet: "Нет сети",
      logs_title: "Журнал ритуала", wv_ok: "Widevine L1 восстановлен", wv_fail: "Не удалось (нужен Qualcomm/сеть)"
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
      hero_loading: "Reading state…",
      hero_nobridge: "Open this WebUI from a root manager (KernelSU/Magisk/APatch)",
      v_strong: "FULL INTEGRITY", v_device: "DEVICE INTEGRITY",
      v_basic: "BASIC INTEGRITY", v_none: "INTEGRITY NOT READY",
      d_strong: "STRONG reachable — keybox healthy, engine active",
      d_device: "DEVICE ready — a healthy keybox unlocks STRONG",
      d_basic: "Basic level; set up keybox and fingerprint",
      d_none: "Run the rite to configure protection",
      ov_status: "Protection status", ov_keybox: "Keybox", ov_engine: "Attestation engine",
      ov_pif: "Fingerprint (PIF)", ov_patch: "Security patch", ov_updated: "updated",
      kb_title: "Attestation keybox", kb_state: "Status", kb_source: "Source", kb_version: "Version",
      kb_validity: "Certificate", kb_expires: "Expires", kb_serial: "Serial №",
      kb_check: "Check", kb_update: "Update keybox",
      kb_auto_title: "Keybox automation",
      kb_auto_replace: "Auto-replace unhealthy keybox",
      kb_auto_replace_sub: "Swap AOSP/revoked/expired during the rite",
      kb_proactive: "Proactive refresh",
      kb_proactive_sub: "Scheduler checks freshness hourly",
      kb_store_title: "Keybox storage", kb_store_search: "Search by source…",
      kb_store_hint: "Press refresh to load the catalog.",
      kb_store_empty: "Nothing found", kb_store_offline: "Catalog unavailable (offline?)",
      kb_store_apply: "Apply", kb_store_current: "Active",
      takr_title: "Fresh keybox (TAKR)",
      takr_sub: "KOWX712's Tricky Addon Keybox Repository — the freshest hardware keyboxes. The embedded page clears the Cloudflare check; the keybox you pick is downloaded and installed automatically.",
      takr_open: "Open TAKR repository", takr_loading: "Loading repository…",
      takr_installing: "Installing keybox…", takr_done: "Keybox installed from TAKR",
      takr_err: "Could not fetch the keybox", takr_offline: "No network",
      takr_hint: "The link is single-use — reopen the repository and pick a keybox again.",
      en_pif_device: "Pixel device", en_pif_device_apply: "Apply device",
      en_pif_device_reload: "Refresh list", pif_device_auto: "Auto (random Pixel)",
      pif_device_hint: "Refresh the list, then pick a model",
      pif_sheet_title: "Pixel device", pif_sheet_sub: "PIF spoofs the chosen Pixel's profile. \u201cAuto\u201d picks a random fresh Pixel on every rite.",
      toast_kb_applied: "Keybox selected — applying", toast_pif_device: "Device profile applying",
      toast_loading: "Loading…",
      en_title: "Attestation engine", en_auto: "Auto", en_auto_sub: "recommended",
      en_teesim_sub: "software TEE", en_ts_sub: "hardware",
      en_note: "TEE-Simulator yields STRONG even when the hardware TEE is broken (teeBroken). Applied after reboot.",
      en_pif_title: "Play Integrity Fix", en_pif_model: "Device profile", en_pif_update: "Update fingerprint",
      en_wv_title: "Widevine L1", en_wv_run: "Restore L1",
      en_wv_note: "Restores DRM L1 protection level for HD streaming. Do this deliberately.",
      en_wv_boot: "Restore during the rite", en_wv_boot_sub: "Inject L1 as part of \u201cConsecrate\u201d (except first boot)",
      en_wv_confirm: "Run Widevine attestation injection? Needs a Qualcomm device and network.",
      en_auto_title: "Automation",
      en_auto_target: "App auto-targeting",
      en_auto_target_sub: "New apps are protected automatically",
      en_autopif: "Auto fingerprint refresh", en_autopif_sub: "Fresh Pixel profile once a day",
      en_scheduler: "Background scheduler", en_scheduler_sub: "Watches keybox, targets and fingerprint",
      dv_title: "Device", dv_android: "Android", dv_kernel: "Kernel", dv_root: "Root",
      dv_patch: "Security patch", dv_profile: "PIF profile", dv_engine: "Engine", dv_module: "KRINTEGRITY",
      dv_diag: "Diagnostics", dv_copy: "Copy", dv_logs: "Logs", dv_credits: "Fellowship of authors",
      cancel: "Cancel", confirm: "Confirm", close: "Close", run: "Run",
      foot_by: "krilikd lodge",
      st_installed: "installed", st_missing: "missing", st_aosp: "AOSP (replace)",
      kb_expires_soon: "Keybox expires soon —",
      st_revoked: "revoked", st_expired: "expired", st_softban: "soft-ban", st_valid: "healthy",
      st_on: "on", st_off: "off", st_none: "none", st_valid_cert: "valid", st_invalid_cert: "invalid",
      e_auto: "Auto", e_teesim: "TEE-Simulator", e_trickystore: "TrickyStore",
      toast_saved: "Saved", toast_reboot: "Applied after reboot",
      toast_copied: "Copied to clipboard", toast_copyfail: "Copy failed",
      toast_err: "Error — see logs", toast_done: "Done", toast_nonet: "No network",
      logs_title: "Rite log", wv_ok: "Widevine L1 restored", wv_fail: "Failed (needs Qualcomm/network)"
    }
  };
  var LANG = "ru";
  function t(k) { return (I18N[LANG] && I18N[LANG][k]) || (I18N.ru[k]) || k; }
  function applyI18n() {
    document.documentElement.lang = LANG;
    $$("[data-i18n]").forEach(function (el) {
      var k = el.getAttribute("data-i18n");
      if (I18N[LANG] && I18N[LANG][k] != null) el.textContent = I18N[LANG][k];
    });
    $$("[data-i18n-ph]").forEach(function (el) {
      var k = el.getAttribute("data-i18n-ph");
      if (I18N[LANG] && I18N[LANG][k] != null) el.setAttribute("placeholder", I18N[LANG][k]);
    });
    render();
  }

  /* ------------------------------------------------------------- bridge I/O */
  function run(cmd) { return exec(cmd); }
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

  /* ------------------------------------------------------------------- UI */
  function toast(msg, kind) {
    var el = $("toast");
    $("toast-text").textContent = msg;
    $("toast-ico").setAttribute("href", kind === "err" ? "#i-warn" : "#i-check");
    el.classList.toggle("err", kind === "err");
    el.classList.remove("hidden");
    clearTimeout(toast._t);
    toast._t = setTimeout(function () { el.classList.add("hidden"); }, 2600);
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
    var pif = !!(info.pif_model && String(info.pif_model).trim());
    var kbInstalled = kb.installed === true;
    var kbHealthy = kbInstalled && kb.aosp !== true && kb.revoked !== true &&
      kb.expired !== true && kb.softbanned !== true &&
      (kb.cert_validity === "valid" || kb.cert_validity === undefined);

    var basic = (keystoreActive || kbInstalled) ? "ok" : "warn";
    var device = pif ? "ok" : "warn";
    var strong;
    if (kbHealthy) strong = "ok";
    else if (kbInstalled) strong = "warn";
    else strong = "off";
    return { basic: basic, device: device, strong: strong, kbHealthy: kbHealthy, kbInstalled: kbInstalled, pif: pif };
  }

  /* --------------------------------------------------------------- render */
  function setText(id, val, cls) {
    var el = $(id); if (!el) return;
    el.classList.remove("sk");
    el.textContent = (val === undefined || val === null || val === "") ? "—" : val;
    if (cls !== undefined) { el.className = el.className.replace(/\b(good|warn|bad)\b/g, "").trim(); if (cls) el.classList.add(cls); }
  }

  function engineLabel(v) {
    if (v === "teesim") return t("e_teesim");
    if (v === "trickystore") return t("e_trickystore");
    return t("e_auto");
  }

  function render() {
    var info = S.info || {}, kb = S.keybox || {}, ks = S.keystore || {};
    var ver = computeVerdict();

    // ---- hero
    var hero = $("hero");
    hero.classList.remove("tone-ok", "tone-warn", "tone-down", "tone-neutral");
    var verdictKey, descKey, tone;
    if (!BRIDGE_OK) {
      verdictKey = "v_none"; descKey = "hero_nobridge"; tone = "tone-warn";
    } else if (ver.strong === "ok") {
      verdictKey = "v_strong"; descKey = "d_strong"; tone = "tone-ok";
    } else if (ver.device === "ok" && ver.strong === "warn") {
      verdictKey = "v_device"; descKey = "d_device"; tone = "tone-warn";
    } else if (ver.basic === "ok") {
      verdictKey = "v_basic"; descKey = "d_basic"; tone = (ver.strong === "off") ? "tone-down" : "tone-warn";
    } else {
      verdictKey = "v_none"; descKey = "d_none"; tone = "tone-down";
    }
    hero.classList.add(tone);
    var hv = $("hero-verdict"); hv.classList.remove("sk"); hv.textContent = t(verdictKey);
    $("hero-desc").textContent = t(descKey);
    setChip("chip-basic", ver.basic);
    setChip("chip-device", ver.device);
    setChip("chip-strong", ver.strong);

    // ---- overview card
    setText("ov-keybox", keyboxSummary(kb), kb.installed ? (ver.kbHealthy ? "good" : "warn") : "bad");
    var eng = String(cfg("keystore_manager", "auto"));
    setText("ov-engine", engineLabel(eng) + (ks.name ? " · " + ks.name : ""), ks.id && ks.id !== "none" ? "good" : "warn");
    setText("ov-pif", info.pif_model || t("st_none"), ver.pif ? "good" : "warn");
    setText("ov-patch", info.security_patch || "—");
    if (S.config_ts) $("ov-updated").textContent = t("ov_updated") + " " + relTime(S.config_ts);

    // ---- keybox view
    var kbState = $("kb-state");
    kbState.classList.remove("sk");
    kbState.innerHTML = keyboxBadge(kb, ver);
    setText("kb-source", kb.installed ? (kb.source || "—") : t("st_missing"));
    setText("kb-version", kb.installed ? (kb.text || kb.source_version || "—") : "—");
    setText("kb-validity", kb.installed ? certLabel(kb.cert_validity) : "—",
      kb.cert_validity === "valid" ? "good" : (kb.installed ? "bad" : ""));
    var exRow = $("kb-expires-row");
    if (kb.expires_at) { exRow.hidden = false; setText("kb-expires", fmtDate(kb.expires_at), kb.expired ? "bad" : ""); }
    else exRow.hidden = true;
    setText("kb-serial", kb.serial ? maskSerial(kb.serial) : "—");
    $("kb-source-tail").textContent = kb.up_to_date ? "latest" : (kb.latest_version && kb.source_version && kb.latest_version !== kb.source_version ? "→ " + kb.latest_version : "");
    var kbNote = $("kb-note");
    var noteMsg = keyboxNote(kb, ver);
    kbNote.hidden = !noteMsg; kbNote.textContent = noteMsg || "";
    kbNote.className = "note" + (noteMsg ? " warn" : "");

    // keybox switches
    setSwitch("sw-force-keybox", cfgBool("toggle_keybox_auto_replace", true));
    setSwitch("sw-kb-watch", cfgBool("toggle_keybox_info", true));

    // ---- engine view
    $$("#seg-engine button").forEach(function (b) {
      b.setAttribute("aria-pressed", String(b.getAttribute("data-engine") === eng));
    });
    $("en-active").textContent = engineLabel(eng);
    setText("pif-model", info.pif_model || t("st_none"), ver.pif ? "good" : "warn");
    setSwitch("sw-wv-boot", cfgBool("toggle_action_widevine", false));
    setSwitch("sw-auto-target", cfgBool("toggle_auto_target", true));
    setSwitch("sw-autopif", cfgBool("toggle_autopif", false));
    setSwitch("sw-scheduler", cfgBool("toggle_scheduler", true));

    // ---- device view
    setText("dv-android", info.android || "—");
    setText("dv-kernel", info.kernel || "—");
    setText("dv-root", info.root_sol ? (info.root + " · " + info.root_sol) : (info.root || "—"));
    setText("dv-patch", info.security_patch || "—");
    setText("dv-profile", info.pif_model || t("st_none"));
    setText("dv-engine", engineLabel(eng) + (ks.name ? " · " + ks.name : ""));
    setText("dv-module", info.version || readModuleVer());

    // ---- header / footer version
    var mv = info.version || "";
    $("brand-ver").textContent = t("brand_sub");
    $("foot-name").textContent = "KRINTEGRITY";
    $("foot-ver").textContent = mv || "v1.0.0";

    // ---- credits
    renderCredits();
  }

  function setChip(id, state) {
    var el = $(id); if (!el) return;
    el.classList.remove("on", "warn", "off");
    if (state === "ok") el.classList.add("on");
    else if (state === "warn") el.classList.add("warn");
    else el.classList.add("off");
  }
  function setSwitch(id, on) {
    var el = $(id); if (!el) return;
    el.setAttribute("aria-checked", String(!!on));
  }

  function keyboxSummary(kb) {
    if (!kb || kb.installed !== true) return t("st_missing");
    if (kb.revoked) return t("st_revoked");
    if (kb.expired) return t("st_expired");
    if (kb.softbanned) return t("st_softban");
    if (kb.aosp) return t("st_aosp");
    return (kb.source || t("st_valid")) + (kb.up_to_date ? "" : "");
  }
  function keyboxBadge(kb, ver) {
    if (!kb || kb.installed !== true) return '<span class="badge bad">' + t("st_missing") + "</span>";
    if (kb.revoked) return '<span class="badge bad">' + t("st_revoked") + "</span>";
    if (kb.expired) return '<span class="badge bad">' + t("st_expired") + "</span>";
    if (kb.softbanned) return '<span class="badge warn">' + t("st_softban") + "</span>";
    if (kb.aosp) return '<span class="badge warn">' + t("st_aosp") + "</span>";
    return '<span class="badge good">' + t("st_valid") + "</span>";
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
  function readModuleVer() { return S.info && S.info.version ? S.info.version : "v1.0.0"; }

  function renderCredits() {
    var body = $("credits-body");
    var lines = [];
    // dev.json is an array of { name, role } (krilikd lodge + upstreams).
    var ups = S.dev;
    if (Array.isArray(ups) && ups.length) {
      ups.forEach(function (u) {
        if (typeof u === "string") lines.push(u);
        else if (u && u.name) lines.push(u.name + (u.role ? " — " + u.role : ""));
      });
    }
    if (!lines.length) {
      lines = [
        "krilikd — Packager & Maintainer",
        "Specter control plane — dpejoh",
        "TrickyStoreOSS — beakthoven",
        "TEESimulator — JingMatrix & upstream",
        "PlayIntegrityFork — osm0sis & chiteroman",
        "Tricky Addon — KOWX712"
      ];
    }
    body.innerHTML = lines.map(function (l) { return "· " + escapeHTML(l); }).join("<br>") +
      '<br><br><span style="opacity:.7">' + escapeHTML("Packaged by krilikd · AlwaysStrong idea by Evokerr & al. · see CREDITS.md") + "</span>";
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
    if (diff < 60) return diff + "s";
    if (diff < 3600) return Math.floor(diff / 60) + "m";
    if (diff < 86400) return Math.floor(diff / 3600) + "h";
    return Math.floor(diff / 86400) + "d";
  }

  /* --------------------------------------------------------------- actions */
  function refresh() { return loadState().then(render); }

  function doRite() {
    var btn = $("btn-rite");
    if (btn.classList.contains("busy")) return;
    setBusy(btn, true);
    var hd = $("hero-desc"), bar = $("rite-progress");
    if (bar) bar.hidden = false;
    // The rite is one long shell pipeline with no streamed progress, so cycle
    // the accompanying caption through its real stages — this stops the long
    // wait from looking frozen. Hold on the last stage until it returns.
    var stages = t("rite_stages"); if (!stages || !stages.length) stages = [t("rite_running")];
    var si = 0;
    if (hd) hd.textContent = stages[0];
    var timer = window.setInterval(function () {
      si = Math.min(si + 1, stages.length - 1);
      if (hd) hd.textContent = stages[si];
    }, 1500);
    function stop() { window.clearInterval(timer); if (bar) bar.hidden = true; }
    run("sh " + MOD + "/action.sh 2>&1").then(function (r) {
      stop();
      setBusy(btn, false);
      if (r.code === 124) toast(t("rite_bg"));
      else if (r.code === 0 || (r.stdout || "").indexOf("pipeline completed") >= 0) toast(t("rite_done"));
      else toast(t("toast_err"), "err");
      refresh();
    }, function () { stop(); setBusy(btn, false); toast(t("toast_err"), "err"); });
  }

  function featureRun(btn, cmd, okMsg, opts) {
    opts = opts || {};
    if (btn.classList.contains("busy")) return;
    setBusy(btn, true);
    run(cmd).then(function (r) {
      setBusy(btn, false);
      if (opts.okCheck) { if (opts.okCheck(r)) toast(okMsg); else toast(opts.failMsg || t("toast_err"), "err"); }
      else if (r.code === 0 || r.code === 124) toast(okMsg);
      else toast(t("toast_err"), "err");
      refresh();
      if (typeof opts.then === "function") opts.then(r);
    });
  }

  /* ------------------------------------------------------- keybox storage */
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
    }).map(function (e) {
      var ver = String(e.version == null ? "" : e.version);
      var label = escapeHTML(e.source) + " · " + escapeHTML(String(e.text || ver));
      var badges = "";
      if (e.rkp) badges += ' <span class="badge mute">RKP</span>';
      if (e.softbanned) badges += ' <span class="badge warn">soft-ban</span>';
      if (e.revoked) badges += ' <span class="badge bad">revoked</span>';
      var sub = e.expires_at ? (t("kb_expires") + " " + fmtDate(e.expires_at)) : "";
      var cur = !!(kb.installed && kb.source === e.source &&
        (String(kb.source_version || "") === ver || (e.text && String(kb.text || "") === String(e.text))));
      return '<div class="row"><div class="row-main"><div class="row-title">' + label + badges +
        '</div><div class="row-sub">' + escapeHTML(sub) + '</div></div>' +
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

  /* ------------------------------------------------ TAKR keybox repo */
  // TAKR (keybox.kowx712.cc) gates downloads behind Cloudflare Turnstile, which is
  // domain-locked to its own origin, so we embed the live site in an iframe (the
  // same design Tricky Addon uses): the challenge is solved inside the frame, and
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
  function takrDelay(ms) {
    return new Promise(function (res) { setTimeout(res, ms); });
  }
  // Fetch the one-time link with a few retries: a Cloudflare origin 520 (and other
  // 5xx/429, or a transient network drop) is usually momentary and clears on a
  // second try. A genuinely consumed link keeps failing and is surfaced below.
  function takrFetch(url, tries) {
    return fetch(url).then(function (r) {
      if (r.ok) return r.text();
      if (tries > 1 && (r.status >= 500 || r.status === 429)) {
        return takrDelay((4 - tries) * 1200).then(function () { return takrFetch(url, tries - 1); });
      }
      throw new Error("HTTP " + r.status);
    }, function (netErr) {
      if (tries > 1) return takrDelay((4 - tries) * 1200).then(function () { return takrFetch(url, tries - 1); });
      throw netErr;
    });
  }
  function takrInstall(url, version) {
    var st = $("takr-status");
    if (st) st.textContent = t("takr_installing");
    // Sanitise the version label from the frame before it reaches the shell command.
    var ver = version ? String(version).replace(/[^A-Za-z0-9 ._-]/g, "").slice(0, 32) : "";
    return takrFetch(url, 3).then(function (xml) {
      if (!xml || xml.indexOf("<") < 0) throw new Error("empty");
      var b64;
      try { b64 = btoa(unescape(encodeURIComponent(xml))); } catch (e) { b64 = btoa(xml); }
      var tmp = DATA + "/tmp/takr_import.xml";
      var cmd = "mkdir -p " + DATA + "/tmp && chmod 700 " + DATA + "/tmp 2>/dev/null; " +
        "printf '%s' '" + b64 + "' | base64 -d > " + tmp +
        " && sh " + MOD + "/features/keybox_import.sh " + tmp + " 'TAKR' '" + ver + "' 2>&1";
      return run(cmd);
    }).then(function (r) {
      if (r && r.code === 0) {
        toast(t("takr_done"));
        return run("sh " + MOD + "/features/keybox_info.sh --fresh 2>/dev/null")
          .then(function () { return refresh(); }).then(renderCatalog);
      }
      var tail = (r && r.stderr) ? String(r.stderr).replace(/\s+$/, "").split("\n").pop() : "";
      toast(tail ? (t("takr_err") + ": " + tail) : t("takr_err"), "err");
    }).catch(function (e) {
      var m = (e && e.message) ? e.message : String(e);
      toast(t("takr_err") + ": " + m + " — " + t("takr_hint"), "err");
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
      takrInstall(msg.url, msg.version || msg.name || msg.label || "");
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

  /* --------------------------------------------------- PIF device picker */
  function loadDevicesCached() {
    return readJSON(JSON_DIR + "/pif_devices.json").then(function (d) { S.devices = d; renderDevices(); });
  }
  function loadDevices(fresh) {
    return run("sh " + MOD + "/features/pif_devices.sh list" + (fresh ? " --fresh" : "") + " 2>/dev/null")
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
    if (!S.devices) loadDevicesCached().then(function () { if (!(S.devices && S.devices.devices && S.devices.devices.length)) loadDevices(true); });
    if (typeof sh.showModal === "function") { try { sh.showModal(); } catch (e) { sh.setAttribute("open", ""); } }
    else sh.setAttribute("open", "");
  }
  function applyDevice(product) {
    var sh = $("pif-device-sheet");
    if (sh) { if (typeof sh.close === "function") { try { sh.close(); } catch (e) {} } sh.removeAttribute("open"); }
    var btn = $("pif-device-btn");
    featureRun(btn, "sh " + MOD + "/features/pif_devices.sh set " + (product || "auto") + " 2>&1", t("toast_pif_device"), {
      then: function () { loadDevices(false); }
    });
  }

  /* --------------------------------------------------------------- wiring */
  function moveInd() {
    var bar = document.querySelector(".tabbar"); if (!bar) return;
    var on = bar.querySelector("button.is-active"), ind = bar.querySelector(".tab-ind");
    if (!on || !ind) return;
    ind.style.setProperty("--ind-w", on.offsetWidth + "px");
    ind.style.setProperty("--ind-x", on.offsetLeft + "px");
  }
  function switchTo(view) {
    $$(".view").forEach(function (v) { v.hidden = (v.id !== "v-" + view); });
    $$(".tabbar button").forEach(function (b) {
      var cur = b.getAttribute("data-view") === view;
      b.classList.toggle("is-active", cur);
      if (cur) b.setAttribute("aria-current", "page"); else b.removeAttribute("aria-current");
    });
    moveInd();
    if (view === "keybox" && !S._catSeen) { S._catSeen = 1; loadCatalogCached(); }
    if (view === "engine" && !S._devSeen) { S._devSeen = 1; loadDevicesCached(); }
    window.scrollTo({ top: 0, behavior: "smooth" });
  }

  function cycleTheme() {
    var order = ["dark", "light", "glass"];
    var cur = document.documentElement.getAttribute("data-theme") || "dark";
    var next = order[(order.indexOf(cur) + 1) % order.length];
    setTheme(next);
    try { localStorage.setItem("krintegrity.theme", next); } catch (e) {}
  }
  function setTheme(th) {
    document.documentElement.setAttribute("data-theme", th);
    var ico = th === "light" ? "#i-sun" : (th === "glass" ? "#i-glass" : "#i-moon");
    $("theme-ico").setAttribute("href", ico);
    var tc = document.querySelector('meta[name="theme-color"]');
    if (tc) tc.setAttribute("content", th === "light" ? "#eef3f0" : (th === "glass" ? "#03100c" : "#000000"));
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
    L.push("KRINTEGRITY " + (info.version || "v1.0.0"));
    L.push("verdict: " + (ver.strong === "ok" ? "STRONG" : (ver.device === "ok" ? "DEVICE" : "BASIC")));
    L.push("android: " + (info.android || "?") + "  kernel: " + (info.kernel || "?"));
    L.push("root: " + (info.root || "?") + " " + (info.root_sol || ""));
    L.push("patch: " + (info.security_patch || "?"));
    L.push("engine: " + engineLabel(String(cfg("keystore_manager", "auto"))) + "  keystore: " + (ks.name || "none") + " (" + (ks.format || "-") + ")");
    L.push("pif: " + (info.pif_model || "none"));
    L.push("keybox: " + (kb.installed ? ((kb.source || "?") + " " + (kb.text || kb.source_version || "") +
      "  cert=" + (kb.cert_validity || "?") +
      (kb.revoked ? " REVOKED" : "") + (kb.expired ? " EXPIRED" : "") + (kb.aosp ? " AOSP" : "")) : "missing"));
    L.push("auto: target=" + cfg("toggle_auto_target", "1") + " autopif=" + cfg("toggle_autopif", "0") +
      " kbwatch=" + cfg("toggle_keybox_info", "1") + " sched=" + cfg("toggle_scheduler", "1"));
    return L.join("\n");
  }

  function copyDiag() {
    var text = buildDiagnostics();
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
    try {
      var th = localStorage.getItem("krintegrity.theme"); if (th) setTheme(th);
      var lg = localStorage.getItem("krintegrity.lang"); if (lg && I18N[lg]) LANG = lg;
    } catch (e) {}
    buildLangMenu();

    // header
    $("btn-theme").addEventListener("click", cycleTheme);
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
      b.addEventListener("click", function () { switchTo(b.getAttribute("data-view")); });
    });
    moveInd();
    requestAnimationFrame(function () { var bar = document.querySelector(".tabbar"); if (bar) bar.classList.add("ind-anim"); });
    window.addEventListener("resize", moveInd);

    // overview
    $("btn-rite").addEventListener("click", doRite);

    // keybox
    $("btn-kb-check").addEventListener("click", function () {
      featureRun($("btn-kb-check"), "sh " + MOD + "/features/keybox_info.sh --fresh 2>&1", t("toast_done"));
    });
    $("btn-kb-update").addEventListener("click", function () {
      featureRun($("btn-kb-update"), "sh " + MOD + "/features/keybox.sh 2>&1", t("toast_done"));
    });
    $("sw-force-keybox").addEventListener("click", function () { onSwitch(this, "toggle_keybox_auto_replace"); });
    $("sw-kb-watch").addEventListener("click", function () { onSwitch(this, "toggle_keybox_info"); });

    // keybox storage (browse keybox repo, like Tricky Addon)
    var kbStoreRefresh = $("btn-kb-store-refresh");
    if (kbStoreRefresh) kbStoreRefresh.addEventListener("click", function () { loadCatalog(true); });
    var kbStoreSearch = $("kb-store-search");
    if (kbStoreSearch) kbStoreSearch.addEventListener("input", renderCatalog);
    var kbStoreList = $("kb-store-list");
    if (kbStoreList) kbStoreList.addEventListener("click", function (e) {
      var b = e.target.closest("[data-kb-src]"); if (!b) return;
      applyKeybox(b.getAttribute("data-kb-src"), b.getAttribute("data-kb-ver"), b);
    });

    // keybox — TAKR repo (iframe, like Tricky Addon)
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
    if (pifDevRefresh) pifDevRefresh.addEventListener("click", function () { loadDevices(true); });
    $("btn-wv").addEventListener("click", function () {
      confirmSheet(t("en_wv_title"), t("en_wv_confirm"), t("en_wv_run")).then(function (ok) {
        if (!ok) return;
        featureRun($("btn-wv"), "sh " + MOD + "/features/widevine.sh 2>&1", t("wv_ok"), {
          okCheck: function (r) { return r.code === 0; }, failMsg: t("wv_fail")
        });
      });
    });
    $("sw-wv-boot").addEventListener("click", function () { onSwitch(this, "toggle_action_widevine"); });
    $("sw-auto-target").addEventListener("click", function () { onSwitch(this, "toggle_auto_target"); });
    $("sw-autopif").addEventListener("click", function () { onSwitch(this, "toggle_autopif"); });
    $("sw-scheduler").addEventListener("click", function () { onSwitch(this, "toggle_scheduler"); });

    // device
    $("btn-copy").addEventListener("click", copyDiag);
    $("btn-logs").addEventListener("click", function () {
      var btn = $("btn-logs"); setBusy(btn, true);
      readFile(DATA + "/log/action.log").then(function (txt) {
        setBusy(btn, false);
        showLog(t("logs_title"), txt || "—");
      });
    });

    applyI18n();
    // first paint: probe bridge, then load the state snapshot
    probeBridge().then(function () {
      return loadState();
    }).then(function (ok) {
      render(); loadSetup(); loadCredits().then(render);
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
