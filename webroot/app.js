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
    $("hero-desc").textContent = t("rite_running");
    run("sh " + MOD + "/action.sh 2>&1").then(function (r) {
      setBusy(btn, false);
      if (r.code === 124) toast(t("rite_bg"));
      else if (r.code === 0 || (r.stdout || "").indexOf("pipeline completed") >= 0) toast(t("rite_done"));
      else toast(t("toast_err"), "err");
      refresh();
    });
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
    });
  }

  /* --------------------------------------------------------------- wiring */
  function switchTo(view) {
    $$(".view").forEach(function (v) { v.hidden = (v.id !== "v-" + view); });
    $$(".tabbar button").forEach(function (b) {
      var cur = b.getAttribute("data-view") === view;
      if (cur) b.setAttribute("aria-current", "page"); else b.removeAttribute("aria-current");
    });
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
    }).then(function () { render(); loadSetup(); loadCredits().then(render); });
  }

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})();
