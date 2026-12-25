// KRINTEGRITY WebUI. Reads config.json; toggles are shown but not applied until a component is merged.
(function () {
  var KEYS = { keystore: "Keystore", playIntegrity: "Play Integrity", teeSimulator: "TEE simulator" };
  fetch("config.json").then(function (r) { return r.json(); }).then(function (cfg) {
    var list = document.getElementById("component-list");
    Object.keys(KEYS).forEach(function (k) {
      var row = document.createElement("div");
      row.className = "status-row";
      row.innerHTML = '<span class="label"></span><span class="value"></span>';
      row.firstChild.textContent = KEYS[k];
      row.lastChild.textContent = cfg.components && cfg.components[k] ? "enabled" : "off";
      list.appendChild(row);
    });
  }).catch(function () {
    document.getElementById("component-list").textContent = "config.json not readable";
  });
  document.querySelectorAll("[data-theme-choice]").forEach(function (b) {
    b.addEventListener("click", function () {
      var t = b.getAttribute("data-theme-choice");
      document.documentElement.setAttribute("data-theme", t);
      try { localStorage.setItem("krintegrity.theme", t); } catch (e) {}
    });
  });
})();
