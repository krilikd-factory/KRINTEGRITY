// KRINTEGRITY WebUI. Uses window.NeoZygiskWebUi.exec(cmd) (kernelsu.js) to shell out.
(function () {
  var MOD = "/data/adb/modules/krintegrity";
  var CFG = "/data/adb/tricky_store";
  var exec = window.NeoZygiskWebUi ? window.NeoZygiskWebUi.exec : null;

  function $(id) { return document.getElementById(id); }

  function setTone(el, tone) {
    el.classList.remove("tone-good", "tone-warn", "tone-bad", "tone-neutral");
    el.classList.add("tone-" + tone);
  }
  function badge(el, text, tone) {
    el.textContent = text;
    el.className = "badge" + (tone ? " " + tone : "");
  }

  async function run(cmd) {
    if (!exec) return { code: 127, stdout: "", stderr: "no bridge" };
    return exec(cmd);
  }

  async function refresh() {
    if (!exec) {
      $("hero-title").textContent = "No WebUI bridge";
      $("hero-sub").textContent = "Open this page from the KernelSU/Magisk manager app";
      setTone($("hero"), "bad");
      return;
    }
    var statusCmd = [
      'MOD="' + MOD + '"; CFG="' + CFG + '";',
      'echo "ZYGISK=$([ -f \\"$MOD/zygisk/arm64-v8a.so\\" -o -f \\"$MOD/zygisk/armeabi-v7a.so\\" ] && echo yes || echo no)";',
      'echo "MATCHED=$([ -f \\"$MOD/custom.pif.prop\\" -o -f \\"$MOD/pif.prop\\" ] && echo yes || echo no)";',
      'echo "DAEMON=$(pgrep -f TrickyStoreOSS >/dev/null 2>&1 && echo yes || echo no)";',
      'echo "KEYBOX_SIZE=$(wc -c < \\"$CFG/keybox.xml\\" 2>/dev/null || echo 0)";',
      'echo "KEYBOX_HASH=$(sha256sum \\"$CFG/keybox.xml\\" 2>/dev/null | cut -c1-16)";',
      'echo "TARGET_COUNT=$(grep -vcE \\"^[[:space:]]*(#|$)\\" \\"$CFG/target.txt\\" 2>/dev/null || echo 0)";'
    ].join(" ");
    var r = await run(statusCmd);
    var out = {};
    (r.stdout || "").split("\n").forEach(function (line) {
      var m = line.match(/^([A-Z_]+)=(.*)$/);
      if (m) out[m[1]] = m[2];
    });

    var zygisk = out.ZYGISK === "yes";
    $("v-pif-engine").textContent = zygisk ? "zygisk" : "scripts-only";
    badge($("badge-pif"), zygisk ? "zygisk" : "scripts-only", zygisk ? "good" : "warn");
    var matched = out.MATCHED === "yes";
    $("v-pif-matched").textContent = matched ? "yes" : "not yet - run Action";

    var daemon = out.DAEMON === "yes";
    $("v-tricky-daemon").textContent = daemon ? "running" : "not running";
    badge($("badge-tricky"), daemon ? "running" : "stopped", daemon ? "good" : "bad");

    var DEFAULT_KEYBOX_HASH = "57ff10ee68b76aec"; // bundled AOSP software keybox, see webui/README note
    var keyboxHash = out.KEYBOX_HASH || "";
    var isDefault = keyboxHash === DEFAULT_KEYBOX_HASH;
    $("v-tricky-keybox").textContent = (out.KEYBOX_SIZE || "0") + " bytes" + (isDefault ? " (AOSP default)" : " (custom)");

    $("v-tricky-count").textContent = (out.TARGET_COUNT || "0") + " apps";

    if (!daemon) {
      $("hero-title").textContent = "Keystore daemon is not running";
      $("hero-sub").textContent = "Check that the module is enabled and the device was rebooted";
      setTone($("hero"), "bad");
    } else if (!matched) {
      $("hero-title").textContent = "Device props not matched yet";
      $("hero-sub").textContent = "Press \u201cRun Action\u201d, then reboot once";
      setTone($("hero"), "warn");
    } else if (isDefault) {
      $("hero-title").textContent = "Running on the AOSP software keybox";
      $("hero-sub").textContent = "Hardware-backed (StrongBox) attestation needs your own device keybox";
      setTone($("hero"), "warn");
    } else {
      $("hero-title").textContent = "KRINTEGRITY is active";
      $("hero-sub").textContent = "Props matched, keystore daemon running, custom keybox in place";
      setTone($("hero"), "good");
    }
  }

  async function loadTarget() {
    var r = await run('cat "' + CFG + '/target.txt" 2>/dev/null');
    $("target-edit").value = r.stdout || "";
  }

  async function saveTarget() {
    var text = $("target-edit").value.replace(/'/g, "'\\''");
    $("btn-save-target").disabled = true;
    await run("cat > '" + CFG + "/target.txt' <<'KRINTEGRITY_EOF'\n" + text + "\nKRINTEGRITY_EOF");
    $("btn-save-target").disabled = false;
    refresh();
  }

  async function runAction() {
    $("btn-action").disabled = true;
    $("action-log").hidden = false;
    $("action-log").textContent = "Running...";
    var r = await run("sh " + MOD + "/action.sh 2>&1");
    $("action-log").textContent = (r.stdout || "") + (r.stderr || "");
    $("btn-action").disabled = false;
    refresh();
  }

  document.querySelectorAll("[data-theme-choice]").forEach(function (b) {
    b.addEventListener("click", function () {
      var t = b.getAttribute("data-theme-choice");
      document.documentElement.setAttribute("data-theme", t);
      try { localStorage.setItem("krintegrity.theme", t); } catch (e) {}
      document.querySelectorAll("[data-theme-choice]").forEach(function (x) {
        x.classList.toggle("active", x === b);
      });
    });
  });
  var current = document.documentElement.getAttribute("data-theme");
  document.querySelectorAll("[data-theme-choice]").forEach(function (b) {
    b.classList.toggle("active", b.getAttribute("data-theme-choice") === current);
  });

  async function collectLogs() {
    $("btn-logs").disabled = true;
    $("action-log").hidden = false;
    $("action-log").textContent = "Collecting logs...";
    var r = await run("sh " + MOD + "/collect_logs.sh 2>&1");
    $("action-log").textContent = (r.stdout || "") + (r.stderr || "");
    $("btn-logs").disabled = false;
  }

  $("btn-refresh").addEventListener("click", refresh);
  $("btn-action").addEventListener("click", runAction);
  $("btn-logs").addEventListener("click", collectLogs);
  $("btn-save-target").addEventListener("click", saveTarget);
  $("btn-reload-target").addEventListener("click", loadTarget);

  refresh();
  loadTarget();
})();
