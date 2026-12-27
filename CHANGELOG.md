# KRINTEGRITY — Changelog

## v3.0.0

**One keystore engine, consecrated by you. KRINTEGRITY builds the whole attestation chain itself and keeps the security patch synchronised across every layer; you consecrate the device once with the rite ("Освятить устройство" / the module-card Action), which brings the engine up — after which it restores DEVICE/STRONG on every boot by itself, and — once, after that first rite — re-certifies Google Play so Wallet accepts the device.**

### Changed
- **Single keystore engine: KriKey, vendored inside the module.**
  The two legacy alternative engines are gone. On an unlocked / Android 13+ RKP device only KriKey can rebuild a
  correct RootOfTrust: its keystore daemon GENERATES the full attestation chain from the keybox and its
  injector daemon patches keystore2 (both TEE and StrongBox) with `device_boot_locked` /
  `verified_boot_state=Verified`. This is what yields MEETS_DEVICE / STRONG. The engine runs from its two
  daemons (keystore2 ptrace injection) — no zygisk needed — so KriPIF keeps the module's
  single zygisk slot for the device fingerprint.
- **KRILIKD-family names throughout.** The UI, installer and rite log now name the engines KriKey (keystore) and KriPIF (fingerprint); upstream origins are credited in CREDITS.md / LICENSES. The module-manager **Action** button and the WebUI **"Освятить устройство"** rite run the same pipeline (`action.sh`) and produce the same clean output.
- **The attestation config is generated on-device, not hardcoded.** `config.toml` is written by the
  keymint daemon from the live device, so no device value is ever invented (honours "ничего не выдумывать").
- **Consecration-gated pipeline (manual, by the owner's choice).** Boot applies the forged boot-state
  props but leaves the keystore engine idle — the device stays at base attestation until you run the rite
  ("Освятить устройство" in the WebUI, or the module-card Action button). The rite consecrates the device:
  it brings the KriKey daemons up, patches the security level, installs the keybox and runs KriPIF — and
  from then on every later boot restores DEVICE/STRONG by itself (a persistent `.consecrated` flag), so
  banking / Wallet keep working across reboots. Manual keybox selection and the TAKR catalogue are kept.
- **Masonic WebUI finalised.** The attestation engine is presented as the house **KRILIKD FACTORY** (a
  masonic emblem with a light, always-lit animation on the Engine tab; "KRILIKD FACTORY" on Overview /
  Device), the fingerprint card is **"Отпечаток устройства" (KriPIF)**, the keybox status and the fresh
  TAKR catalogue are folded into one card (no duplicate action), the footer is a masonic sigil, the rite
  plays a synthesised masonic consecration tone, and the **Братство авторов** card shows **KRILIKD** as the
  Grand Master with the keybox keeper and the inspirations credited beneath.

### Added
- **Synchronised, pinnable security patch.** The patch now goes into the attestation
  (`os`/`vendor`/`boot` patchLevel) and the system properties *together*, and is applied EARLY
  (`post-fs-data`, via the early-boot patch step) so the framework caches the spoofed value before anything
  reads it — no cross-layer mismatch for a detector to flag. Default tracks the real device patch; a
  fixed date (e.g. `2026-12-05`) can be pinned so every layer reports it.
- **One-time Google Play re-certification.** After the FIRST fix only, Play services' data is cleared
  (`features/gms_firstclear.sh`) so it drops the stale "device not certified" verdict and re-evaluates on
  the new attestation — this is what makes Google Wallet show "phone meets security standards" and allow
  card setup. It signs Google accounts out that one time (re-add cards, re-pair a Bluetooth/Wear watch);
  every later fix uses the safe cache-only refresh and never signs you out. Can be toggled off, and
  re-run on demand from the WebUI.

### Removed
- The two legacy alternative keystore-engine payloads, their patch set and dev tests (~17 MB out of the zip).
- **Widevine L1 restore** — the card, its rite step and `features/widevine.sh` are gone. It depended on a
  Qualcomm vendor `KmInstallKeybox` tool that is not present on this device, so the button only ever failed.

## v2.2.16

**No more Specter folder, a consecration that actually animates, an honest card, and a Google Play re-attestation that proves the fix.**

### Changed
- **The top brand title is now adaptive.** `KRINTEGRITY · Ложа аттестации` is sized to the room beside
  it: large on a wide screen (Pixel Fold / tablet) where the bar used to show a lot of empty space, and
  never clipped on a narrow phone (the whole word always fits). It re-fits on rotation / fold.
- **The control-plane data dir moved off the "specter" name.** State now lives in
  `/data/adb/krintegrity` (was `/data/adb/specter`), so there is no `specter` folder left in
  `/data/adb`. Existing installs are migrated automatically on the first upgraded install/boot
  (`lib/migrate_data.sh`, run from `customize.sh`, `post-fs-data.sh` and `service.sh`): the keybox,
  config, backups and logs are moved across intact. The vendored native probe only ever carried
  `/data/adb/specter` as an unused fallback default — it always receives the live dir as an argument,
  so it never recreates the old folder.
- **Honest module card.** The card now shows `🏅 STRONG-ready` (the keybox is STRONG-capable), never a
  bare `🏅 STRONG` that read as "the device passes STRONG". The real DEVICE/STRONG verdict depends on
  verified-boot / RootOfTrust and Google's live check — use the PI checker or
  `diagnostics/integrity_tuner.sh` for the ground truth.

### Fixed
- **The consecration animation plays DURING the rite, not just at the end.** The root-manager WebUI
  bridge runs `exec()` synchronously on the UI thread, so the aura/spinner set right before a long
  command never got a frame to paint until the command returned ("flashed at the end"). The rite now
  forces a committed paint frame before the blocking call (so the compositor-driven aura runs through
  it) and holds the animation for a minimum visible duration.
- **The PIF device / fingerprint picker no longer looks frozen.** Opening the picker shows the sheet
  immediately with a loading row, and every feature button paints its busy spinner before its
  (blocking) command runs — the multi-second "hang with no animation" is gone.

### Added
- **Google Play re-attestation + report at the end of the rite.** The final rite step reports the live
  Play Store / GMS state (and which PIF config is in use, including `/data/adb/pif.json`) and, off
  first boot, force-stops GMS/Play and clears Play Store data so the next Play open re-runs the
  integrity check and asks to sign in again — the visible proof the fix took. Only Play Store data and
  the GMS cache are cleared; the Google account and the Wear OS (Galaxy Watch) pairing are preserved.
  Governed by `toggle_action_play_reattest` (default on).
- Manual settings are remembered by the rite: a pinned Pixel profile, a healthy chosen keybox and
  manual app targets are kept; the automatic variant runs only where an auto toggle is on
  (`toggle_auto_target`, keybox `--if-needed`, device `Авто`).

## v2.2.15

**WebUI editors, a presentable masonic consecration, and a module card that is honest by itself.**

### Added
- **Protected-apps editor (TrickyStore-style).** The "Защищаемые приложения" card is now a full
  editor: search, **select-all / clear-all**, and a per-app toggle over every installed third-party
  app, with app labels when available (resolved in the background). Apply writes the whole selection
  through `target.sh --set`; the Google/GMS core apps stay protected always and are shown locked
  (`target.sh --editor-list`).
- **PIF advanced-flags editor.** A new "Флаги PIF" card toggles the seven PlayIntegrityFork flags —
  `spoofBuild`, `spoofProps`, `spoofProvider`, `spoofSignature`, `spoofVendingFinger`,
  `spoofVendingSdk`, `verboseLogs` — live (`features/pif_flags.sh`). `spoofProvider` is still owned
  through `cfg` (`pif_spoof_provider` + `pif_enforce_provider`) with a loud ⚠️ to keep it OFF; the
  other six are written to the active PIF `.prop` and applied by restarting GMS.
- **Safe Play/GMS refresh.** A "Обновить Play/GMS" button force-stops GMS/Play and clears **only**
  their `cache`/`code_cache` so Play Integrity re-attests — it **never** runs `pm clear`, so Google
  accounts and the Galaxy Watch (Wear OS) pairing survive (`features/gms.sh --refresh`).
- **Masonic consecration animation.** "Освятить устройство" now lights a gold/emerald aura — breathing
  wards, a turning compass, igniting compass ticks and a pulsing keystone — plus a five-degree progress
  track that advances with the rite. All CSS, and disabled under `prefers-reduced-motion`.
- **Unified top bar.** The header is rebuilt to match KriZygisk / KriSUSFS: a single row with the brand
  on the left and a tight control cluster on the right — a segmented **theme switcher** (dark / light /
  glass with a sliding thumb), a **language** button, **reload**, and a **Telegram** button styled like
  ASB (emerald gradient, glowing icon). The bar shares one `--app-bg` surface with the body in every
  theme, so there is no visible seam between the header and the frame.

### Fixed
- **Module card status is now dynamic.** The card verdict was refreshed only by the Action/"Освятить"
  button, because `keybox_info.json` was regenerated nowhere else. `refresh_module_description` now
  regenerates it `--if-needed` at boot, on the Action, and from the scheduler / app-install watcher,
  so the card reflects the real state on its own. WebUI mutations nudge the card in the background
  (`refresh_desc.sh`).
- **WebUI toggles never block on a keybox re-check.** A config toggle cannot change the installed
  keybox, so `cfg.sh` repaints the card from the cached verdict (`DESC_SKIP_KEYBOX_REFRESH=1`) instead
  of regenerating it inline — that regeneration runs `openssl` and, for an unhealthy/AOSP keybox, could
  block on the network and hang the switch.
- **`keybox_info.json` and the revocation cache are written atomically** (temp + rename), so a
  concurrent reader can never see a half-written file and paint a false "No keybox".
- **The protected-apps editor preserves per-app modes.** Re-applying the selection no longer strips the
  `!` (force) / `?` (conditional) suffix from apps that stay selected, so an app's attestation mode is
  never silently downgraded.
- **Consecration centrepieces render.** The turning compass and the pulsing keystone core are no longer
  hidden by the blanket `fill:none` on the aura outlines.
- **Card no longer mis-reads on a toggle.** `desc.sh` read `keybox_info.json` and wrote `module.prop`
  via a bare `$MODDIR`, which is unset when `cfg.sh` calls it — so a toggle could paint a false
  "No keybox". It now resolves the module root robustly (`MODDIR` → `MODULE_ROOT`).
- **STRONG badge on the card.** When the keybox is strong-ready the card shows `🏅 STRONG`.

## v2.2.14

**Restores 3-green on unlocked / Android 13+ RKP devices (DEVICE + STRONG), and teaches the
sweep-solver the two settings that actually decide it.**

On a modern RKP device the *real* key-attestation path reports the true (unlocked) boot state, so
leaf-patching it can never pass DEVICE/STRONG — only **generating** the whole chain from the keybox
can. Two defaults had drifted away from that working configuration:

### Fixed
- **TrickyStore generate-mode (`teeBroken`) is now set by default.** The monolith never wrote
  `/data/adb/tricky_store/tee_status`, so the engine leaf-patched the real RKP chain and the genuine
  `deviceLocked=false / verifiedBootState=orange` leaked into attestation → only BASIC passed. It is
  now seeded at install and re-asserted every boot (`ksm_write_tee_status`), honouring a new
  `tee_broken` config (default `1`).
- **PIF `spoofProvider` is forced to `0`.** The vendored PlayIntegrityFork defaulted to
  `spoofProvider=1`, which installs PIF's own keystore provider and overrides the engine's
  hardware (keybox-generated) attestation. KRINTEGRITY's engine owns the keystore, so it is now
  pinned to `0` at install, after every PIF re-apply, and on boot (`pif_enforce_provider`,
  config `pif_spoof_provider`, default `0`).
- **Default keystore engine is now TrickyStore.** `auto` previously resolved to TEESimulator, whose
  patch path cannot replace the RKP chain on Android 13+; `auto` now prefers TrickyStore (the engine
  with the generate-mode above). An explicit engine choice is still honoured.

### Added
- **Sweep-solver now sweeps generate-mode and spoofProvider** (`diagnostics/integrity_tuner.sh`).
  Every combo applies `teeBroken=on` + `spoofProvider=0` by default — the proven-good setup is tried
  **first** — and `--sweep-tee` / `--sweep-provider` (or `--tee on|off` / `--provider 0|1`) explore
  the rest. A winning combo is written to config so it **survives reboot** (otherwise boot-time
  enforcement would revert a non-default winner); these flags also persist across the `--solve`
  engine-switch reboots; and a failed run leaves the device in the pinned-or-known-good config.

## v2.2.13

**Read-only list of protected apps on the Engine page.**

### Added
- **Protected-apps list + count.** A new "Защищаемые приложения" card (Engine tab) shows, on demand,
  exactly which packages the active attestation engine serves keystore attestation to, with a count —
  so you can confirm your bank / wallet / GMS are actually targeted. Read-only; reads `target.sh --list`.

## v2.2.12

**Keybox-health warning on the main page + a Telegram button.**

### Added
- **Main-page keybox warning.** The overview now shows a clear line under the verdict when the
  installed keybox is **revoked**, **expired**, **AOSP/software**, or **expiring within 30 days** —
  so a red DEVICE/STRONG has a visible reason instead of a silent one. It reads the keybox-info
  fields that already exist (`revoked` / `expired` / `aosp` / `expires_soon` / `expires_at`); no
  backend change.
- **Telegram button** — `@KRILIKD` in the footer, opening `tg://resolve?domain=KRILIKD` with an
  `https://t.me/KRILIKD` fallback (the same group link AutoSystemBoost uses).

## v2.2.11

**On-device sweep-solver + a keybox safety net.** Ships the attestation sweep-solver
(`diagnostics/integrity_tuner.sh`) as part of the module, with the ColorOS fixes that make it
actually drive the Play Integrity checker, and a new guard so a sweep can never cost you a working
keybox.

### Added
- **Attestation sweep-solver** (`diagnostics/integrity_tuner.sh`). Reboot-persistent state machine
  that sweeps keybox × PIF profile × security-patch across engines and reads the *real* checker
  verdict (not a self-reported guess). `--solve` for the full cross-engine run, a plain run for the
  current engine only, `--diag` for a single verbose "why won't it tap Check" pass, `--abort` to
  stop and roll back.

### Fixed
- **Solver now foregrounds the checker on ColorOS/OxygenOS.** Launched from Termux, the checker
  landed in the back stack (Android 10+ background-activity-launch suppression). The solver now
  presses HOME first, resolves the real launcher activity, and starts it — so Check is actually on
  screen before it taps.
- **UI dump now sees the checker's window.** `uiautomator dump` run as root from the terminal
  context returned only system/overlay windows on ColorOS, so the Check button was never found (a
  smart-sidebar edge handle was tapped instead). The dump now runs under the shell uid (the adb
  identity whose UiAutomation sees every window), with root as a fallback, and overlay nodes
  (`com.coloros.smartsidebar`, `com.android.systemui`) are excluded from the button search.
- **No fabricated green.** The Play Integrity Checker's `MEETS_*_INTEGRITY` rows are permanent
  static labels, not results — reading them as a Pass is now suppressed for that app; its verdict
  comes only from the result icons.

### Safety
- **A sweep can no longer cost you a working keybox.** Every combo imports a keybox before the
  verdict is read, so a failed or aborted run used to leave the last-tried keybox live, silently
  replacing a keybox that may have been passing DEVICE/STRONG. The solver now snapshots the live
  keybox at the start and restores it on `--abort`, on time-out, and when no combo reaches 3 greens
  (backup kept at `$STATE/keybox_baseline.xml`); a successful run keeps its winning keybox instead.

## v2.2.10

**Honest hero + three keybox-tab fixes.** No new engine — a focused fix release for the main-page
verdict and the keybox tab.

### Fixed
- **Hero no longer contradicts the real Play Integrity verdict.** DEVICE went green on a PIF
  profile alone; it now requires a *healthy keybox* as well, so with no keybox installed DEVICE
  shows red — matching what the Play Integrity checker reports.
- **«Свежие keybox» refresh now works.** The live list was fetched by the device shell
  (`check_network` pings `1.1.1.1`, which many networks block), so it failed even though the keybox
  *install* — which uses the WebView — worked. The list is now fetched straight from the WebView
  (the index sends `access-control-allow-origin: *`), with the shell path kept only as a fallback.
- **Installed keybox is stamped with its TAKR number.** Picking an entry from the live list now
  carries that number through the install, so «Версия» shows e.g. `84` instead of a redundant
  `TAKR`. (The TAKR index carries no per-keybox serial to match against later, so the number comes
  from your explicit choice — nothing is fabricated.)
- **«Проверить» and «Обновить keybox» are now distinct.** They behaved almost identically.
  «Проверить» re-validates the current keybox; «Обновить keybox» now opens the TAKR picker to fetch
  a fresh one.

## v2.2.9

**The real keybox-install bug — found and fixed.** Installing a keybox (from TAKR *or* the
catalog) could die the instant it started, with no usable error. The cause was not the fetch or
the validator (the v2.2.7/v2.2.8 fixes were aimed at the wrong place): it was `set -e`.

### Fixed
- **Keybox install died silently under `set -e`.** `detect_keystore_manager` sets the engine
  display name with `KSM_NAME=$(_teesim_prop)` / `$(_ts_prop)`, which call `module_detect`.
  On the monolith the engines are **vendored**, not standalone modules, so `module_detect`
  returns non-zero — and under `set -e` an unguarded `VAR=$(func-returning-nonzero)` aborts the
  **whole** script with no message. Every write path that calls the detector was affected (TAKR
  import, catalog apply, and more). The detector's command-substitution assignments are now
  guarded, and `keybox_import.sh` no longer runs under `set -e` (it already has explicit `|| die`
  on every step), so a genuine failure now prints a real reason instead of vanishing. Verified by
  reproducing the exact silent death and the fix end-to-end.
- **Honest error panel.** The TAKR failure sheet no longer appends the "one-time link" note to
  every failure (it misled diagnosis for three releases). Fetch-stage failures still show the
  link hint; a keybox the engine rejects now shows the importer's own message plus a
  "run Diagnostics" hint; a write failure shows a write hint.

## v2.2.8

The embedded **TAKR** keybox install now works, the **Свежие keybox** card shows the live TAKR
index, and the Diagnostics tab gains a one‑tap full self‑test.

### Fixed
- **TAKR keybox install.** The WebUI fetched the one‑time download link with a retry loop — but
  that link is single‑use, so any retry re‑hit a spent token and failed; and it piped a ~27 KB
  base64 blob as a single shell argument, which the WebUI exec bridge can truncate. It now
  fetches the link exactly once (as the upstream Tricky Addon does) and writes the keybox in
  small appended chunks, decoding file‑to‑file — no giant argument. A failed install now shows
  the exact (serial‑masked) reason in a copyable panel instead of a vanishing toast.

### Changed
- **Свежие keybox** is now the *live* TAKR index (`keybox.kowx712.cc/api/keyboxes`, reachable
  without the Cloudflare gate): the five freshest **valid** keyboxes, newest first, with
  format · RKP · StrongBox · expiry. The download is Cloudflare‑gated, so tapping an entry opens
  the embedded TAKR page to finish the install. (The old `rawbin` mirror lagged at v70.) New
  `features/keybox_takr_list.sh`.

### Added
- **Diagnostics → “Проверить всё”.** A read‑only on‑device self‑test across the stack (module ·
  data · keystore engine · keybox health · security patch · PIF · TAKR & rawbin reachability ·
  last integrity rite), rendered as pass / warn / fail rows with a copyable report. Device
  serials and long identifiers are masked. New `features/selftest.sh`.

## v2.2.7

Fix: installing a fresh keybox from the embedded **TAKR** repository (keybox.kowx712.cc) no
longer fails.

### Fixed
- `features/keybox_import.sh` (the TAKR import path) was too strict and rejected perfectly
  valid fresh keyboxes. It ran under `set -e` and hard-failed whenever the openssl-free X.509
  parser could not read a certificate's dates (it fails **closed** to `unknown` on some RKP
  chains) or when the `<Key algorithm="ecdsa">` tag differed only cosmetically. The importer
  now matches the key-algorithm tag tolerantly (case / quotes / spacing), falls back to
  generic key-and-certificate evidence, and treats an unreadable-date certificate as a warning
  (installs anyway) instead of a hard refusal — the same lenience the upstream Tricky Addon
  uses, which writes the fetched keybox verbatim. The genuine safety guards stay: the
  AOSP/software placeholder is refused, a certificate that is positively **expired/not-yet-valid**
  is refused, and a Google-**revoked** keybox is refused.

### Notes
- The freshest keyboxes (e.g. TAKR 84) are only downloadable through the in-WebUI TAKR iframe:
  the repository's download step is Cloudflare-gated and can only be solved inside the site's
  own first-party browser context. The `rawbin` mirror behind **Свежие keybox** lags the live
  repository, so use the **TAKR** card for the very newest keybox.

## v2.2.6

Keybox selection made dependable, and a real security‑patch control in the WebUI.

### Added
- **Security patch** card on the Engine tab: a master switch (spoof the patch, otherwise the
  device's real patch is used), a source selector — device (`build.prop`) · latest Pixel bulletin ·
  synthetic current month — wired to the rite's toggles, and a custom‑date field that writes a fixed
  value at once to the **active** keystore engine (`features/security_patch.sh --set YYYY-MM-DD`;
  works on both TEESimulator and TrickyStore). Localised across all fifteen languages.

### Changed
- The Keybox tab now leads with **Свежие keybox / Fresh keyboxes** — the five freshest catalog
  entries, loaded automatically and installable in one tap through the server‑side mirror
  (`rawbin.dpejoh.com`, no Cloudflare), which is the dependable path to pick a keybox. The old
  "Keybox storage" browser (search box, unbounded list) is replaced; the embedded TAKR repository
  stays below it as the freshest‑but‑gated option.

### Fixed
- Selecting a keybox no longer needs hunting for "refresh": the fresh list loads by itself when the
  Keybox tab opens (cached first, then fetched when the cache is empty), so a healthy keybox is
  one tap away.

## v2.2.5

WebUI reliability and reach: the three buttons the owner flagged are fixed, the hero now tells the
truth about the live verdict, a masonic devise joins the overview, the language menu is a solid
two-column grid (no more bleed-through), and the interface speaks fifteen languages.

### Fixed
- "Update keybox" no longer errors on a healthy device. The button now calls `keybox.sh --if-needed`,
  which keeps a valid installed keybox instead of forcing a catalog rotation that had nothing to
  install (an imported keybox is not catalog-tracked, and the shell mirror lags behind TAKR). The
  script is hardened too: when no newer keybox can be fetched but the installed one is still valid
  (not AOSP/revoked/expired, certificate valid), it is kept and the run exits cleanly — it still
  fails honestly when nothing usable is installed.
- The pinned PIF device profile is applied for real. The pinned branch passed only `PRODUCT` to
  autopif4, which then left `MODEL`/`DEVICE` empty and wrote a broken fingerprint; it now resolves
  the model from the live Pixel list and applies through the shared `pif_apply_device` path
  (DEVICE+MODEL+PRODUCT, with the GitHub device-prop fallback), and surfaces a real error if the
  chosen device cannot be applied.
- The hero verdict matches reality. STRONG is no longer reported from keybox health alone: without a
  live fingerprint (PIF), DEVICE and STRONG cannot pass, so a healthy keybox with no profile now
  reads BASIC with a clear prompt to apply a device profile instead of claiming full integrity.
- KsuWebUI and similar apps show the module's icon: they cannot read an SVG, so the icon is a PNG now.

### Added
- A masonic devise on the overview — "The Seal of the Great Architect holds true — KRINTEGRITY bears
  witness" — beneath a key-in-triangle mark.
- Fifteen interface languages (the KriZygisk set): Russian, English, Ukrainian, German, Spanish,
  French, Italian, Portuguese, Turkish, Indonesian, Vietnamese, Japanese, Korean, Simplified and
  Traditional Chinese.

### Changed
- The language menu is a solid, opaque two-column grid (KriZygisk style). It no longer lets the hero
  seal and brand bleed through on the glass theme, where the WebView drops `backdrop-filter`.
- Snappier taps: `touch-action: manipulation` removes the WebView tap delay, the two refresh buttons
  and the device picker now show a spinner while they work, and picker rows have a press animation.

## v2.2.4

`main` is the release line again, so OTA works: the monolith v2.x line is merged onto `main`,
which had stayed at v1.1.0, and the maintenance fixes that had landed only on `main` are carried
across. Supersedes the v2.2.3 preview build (same WebUI, plus the maintenance fixes below).

### Fixed
- The header slid under the system status bar once edge-to-edge was enabled: this manager
  reports `env(safe-area-inset-top)=0`, so the header's top padding collapsed to ~12px. The
  top inset is now floored (`max(env(safe-area-inset-top), 36px)`), clearing the status bar
  while keeping the real inset on notch/punch-hole devices.
- Both keystore engines are installed ready to start: executable, with their configuration.
- TEESimulator's `config.json` is read correctly by the BusyBox awk of the boot scripts, so a new
  target list no longer drops the other profiles or the settings of the default one.
- An app that another tool moved to its own TEESimulator profile is not written back into the
  default one.
- Removing KRINTEGRITY keeps the current Play Integrity profile for the next install: the monolith
  teardown now saves the live stash profile (the one you may have changed through the WebUI) before
  the stash is removed, instead of leaving the stale install-time snapshot.

### Changed
- New mark: the key in the gate of the Royal Arch, in the module list, the WebUI header and the covers.
- Bottom navigation reworked in the AutoSystemBoost style: a sliding pill indicator and
  duotone icons that fill on the active tab, blur/translucency kept.
- `module.prop` in the house style (bold name with a leading dash, Dima_Krylov author,
  concise one-line description).

## v2.2.2

### Fixed — integrity tuner could not press Check (`uiautomator dump` failed)
- `diagnostics/integrity_tuner.sh` dumped the UI to `/sdcard`. From a root/su
  process that path goes through a different storage mount namespace, so
  `uiautomator dump` could exit 0 yet leave an **empty file** — the script then
  logged `ОШИБКА проверки: ui_dump`, never tapped **Check**, and every verdict
  stayed `?`. The dump now writes to `/data/local/tmp` (shell-owned, no FUSE
  trap), gates on a real `<hierarchy>` root (not just a non-empty file), retries,
  and falls back to `uiautomator dump --windows` when the active window is
  momentarily null.
- The three developer animation scales are set to 0 for the run (and restored on
  exit) so `uiautomator dump` can reach an idle state instead of failing with
  "could not get idle state" while the checker's spinner animates.
- **Check** taps and key events now go through the shell user (uid 2000, the way
  `adb shell input` does) when available, falling back to root — more reliable
  event injection on ROMs that gate `INJECT_EVENTS`. The launch now uses
  `am start -W`.
- Resource ids re-verified against the checker app's source
  (`gr.nikolasspyr.integritycheck`): `check_btn`, `{basic,device,strong,virtual}_integrity_icon`,
  content-desc `Pass`/`Fail`/`Unknown`, error-dialog OK = `android:id/button1`.

## v2.2.1

### Fixed — Keybox Source/Version showed "—" after a manual/TAKR import
- A keybox imported from TAKR (or any manual XML import) left the WebUI's
  **Source** and **Version** tiles blank ("—"): the importer cleared the catalog
  selection vals and TAKR serials are not in the dpejoh catalog, so
  `keybox_info.sh` had no provenance to report. `keybox_import.sh` now stamps the
  source label ("TAKR" from the WebUI flow, "Imported" otherwise), an optional
  version and the keybox serial; `keybox_info.sh` surfaces that label when the
  serial is not found in the catalog, and drops it automatically once a different
  keybox is installed by another path (serial-matched, so no stale label lingers).

### Fixed — TAKR download could stall or fail with "status code 520"
- `takrInstall` fetched the one-time TAKR link once with no retry, so a transient
  Cloudflare origin 520 (or a 5xx/429/network blip) failed outright and the sheet
  could sit there silently. The fetch now retries with backoff (three attempts on
  5xx/429/network), the error toast carries the status plus a hint that the link is
  single-use (reopen the repository and pick again), and `onTakrMessage` now relays
  an error message posted by the frame instead of ignoring it.

### Added — diagnostics/integrity_tuner.sh
- On-device, root auto-tuner that rotates the Pixel fingerprint, security-patch
  date and keybox, and verifies each combination against the **Play Integrity API
  Checker** app's real verdict — it taps Check and reads the result icons — logging
  every combination to CSV and ranking the ones that pass. Pixel 6a is excluded.
  See `diagnostics/README.md`.

## v2.2.0

### Fixed — WebUI showed no live data (empty verdict, "не установлен", "?" rows, footer stuck at v1.0.0)
- **Boot never produced the device snapshot.** `service.sh` wrote the combined WebUI
  state but never generated `info.json` (device/kernel/root/patch/version) on a
  normal boot — it was only built during a ritual. The WebUI therefore had no
  `info` object and fell back to "?" everywhere and `v1.0.0` in the footer.
  `service.sh` now runs `run_device_info` on every boot, before writing the state.
- **`set -e` aborted the pipeline before it wrote anything.** `service.sh`,
  `action.sh` and `device-info.sh` ran under `set -e`, so a single non-zero
  `getprop`/detect (e.g. `detect_root_solution`) aborted the script — inside
  `action.sh`'s `{ … } | tee` block this skipped `write_webui_state` while the
  action still exited 0, so the ritual reported success yet changed nothing on
  screen. `set -e` is removed from the orchestrators and the info producers
  (`device-info.sh`, `keybox_info.sh`, `keystore_info.sh`, `modules_state.sh`,
  `setup_info.sh`); each step keeps its own `|| true` / `|| log_*` handling, so the
  pipeline now always reaches the state write. `detect_root_solution` and
  `run_device_info` are guarded.
- **WebUI self-heal.** On open, if the bridge works but no snapshot exists yet
  (freshly updated module, or an interrupted boot), the WebUI now rebuilds the
  read-only producers live and reloads — so real data appears without a reboot.

### Fixed — grey system status bar
- The stock KernelSU manager ignores `config.json` `statusBarColor` and
  `<meta theme-color>`; the bar is only themed once the WebView goes edge-to-edge.
  The WebUI now requests the manager's inset stylesheet
  (`mui.kernelsu.org/internal/insets.css`, the same mechanism ASB uses), which
  enables edge-to-edge so the status/navigation bars take the app's own background
  instead of the default grey. Loaded non-render-blocking with the local
  `env(safe-area-inset-*)` fallbacks intact if the network is unavailable.

## v2.1.0

### Added
- **Fresh keyboxes straight from TAKR (`keybox.kowx712.cc`).** The Keybox tab has
  a new *Fresh keybox (TAKR)* card that opens KOWX712's Tricky Addon Keybox
  Repository — the upstream source, days ahead of the `rawbin.dpejoh` mirror the
  shell catalog uses (that mirror had already fallen to #70 with expired entries,
  while TAKR serves current valid hardware RKP keyboxes). TAKR gates downloads
  behind Cloudflare Turnstile, which is locked to its own domain, so the WebUI
  embeds the live site in an iframe (the challenge is solved there) and receives a
  one-time download URL by `postMessage`, mirroring how Tricky Addon itself does
  it. The fetched keybox is validated by the new `features/keybox_import.sh`
  (attestation-key + certificate-validity + Google-revocation checks, the same
  gate as the catalog path) before it is installed into the active keystore.
- `webroot/config.json` now ships a Content-Security-Policy that allows the TAKR
  iframe and its download fetch while keeping everything else same-origin.

### Notes
- The ungated `rawbin.dpejoh` catalog remains the automatic shell fallback; TAKR
  is the manual, always-fresh source.

## v2.0.1

### Fixed
- **WebUI status bar no longer grey.** The system status and navigation bars
  now match the active theme instead of the root manager's default grey strip,
  for parity with AutoSystemBoost and KriZygisk. `webroot/config.json` declares
  `statusBarColor` / `navigationBarColor` + `fullscreen` (read by KernelSU), and
  a dynamic `theme-color` meta — set before first paint and resynced on theme
  change — keeps MMRL / WebUI-X correct across the dark / light / glass themes.
  The header and tab bar already pad for `env(safe-area-inset-*)`, so going
  edge-to-edge needs no layout change.

## v2.0.0

**True All-in-One.** KRINTEGRITY is now a single module. After flashing, the
module manager shows only **KRINTEGRITY** — no separate *Play Integrity Fork*,
*TEESimulator* or *Tricky Store* entries, and no leftover *Tricky Addon*.

### Changed
- **The whole stack runs from inside one module.** The keystore engines
  (TEESimulator / TrickyStoreOSS) are vendored under `krintegrity_backends/` and
  started by `service.sh` — exactly one at a time (`keystore_manager`, auto →
  teesim). Their SELinux rules are merged into KRINTEGRITY's own `sepolicy.rule`.
- **PlayIntegrityFork is hosted by KRINTEGRITY itself.** Its Zygisk library now
  ships at the module root (`zygisk/`), so KRINTEGRITY is the Zygisk module. The
  PIF config + autopif tooling live in a stash at `modules/playintegrityfork`
  that carries **no `module.prop`**, so the manager never lists it — while the
  prebuilt library still finds its `pif.json` / `classes.dex` at that path.
- Attestation boot-state props stay owned by `lib/props.sh`; PIF's own
  prop/boot scripts are no longer shipped (no double-writer).

### Removed
- **Tricky Addon** (target-list WebUI) — redundant; KRINTEGRITY has its own.

### Migration
- Upgrading over v1.x **removes the old sibling modules** (`tricky_store`,
  `teesim`, `TA_utl`, and the standalone `playintegrityfork` module) during
  install. Your keybox, targets, security patch and PIF fingerprint live in data
  dirs outside the module and are preserved. If anything regresses, reflashing
  **v1.1.1** restores the previous multi-module layout with the same data.

## v1.1.1

WebUI polish and fixes for the v1.1.0 keybox/device features.

### Fixed
- **Keybox storage list rendered broken** — each entry's *Apply* button was
  full-width (the default `.btn`), so it swallowed its row and crushed the
  source/version title into character-by-character wrapping. Buttons inside a
  list row are now sized to their label.
- **Newest keyboxes were unselectable** — the list showed the catalog in its
  raw upstream order, burying the freshest drops. Entries are now sorted
  newest-first (healthy before revoked/soft-banned, then by version), so the
  latest keybox is at the top and one tap away.

### Changed
- **Pixel device picker** no longer uses the native `<select>` (which Android
  draws as a grey system list). It opens a KRINTEGRITY-styled sheet with
  emerald radio rows; tapping a Pixel applies it and closes the sheet.
- **"Consecrate device"** now shows a progress bar and cycles a stage caption
  (targets → keybox → fingerprint → patch → verify) while the rite runs, so the
  long operation no longer looks frozen.

## v1.1.0

WebUI keybox storage browser and Pixel device picker — bringing the
"choose keybox from the repo" and "spoof a specific Pixel" workflows
(familiar from Tricky Addon) into KRINTEGRITY's own masonic WebUI.

### Added
- **Keybox storage browser** (Keybox tab → *Хранилище keybox*). Lists the
  live keybox catalog — the same source `keybox.sh` already pulls from — with
  per-entry source, version, validity and RKP/soft-ban/revoked badges, a search
  box, and one-tap *Apply*. Applying writes `keybox_select_source` /
  `keybox_select_version` and runs the existing keybox installer, so the chosen
  keybox is fetched and installed through the normal, verified path. Backed by
  the new `features/keybox_catalog.sh` (writes `webroot/json/keybox_catalog.json`;
  `--fresh` bypasses the TTL cache; serves the cached catalog when offline).
- **PIF Pixel device picker** (Engine tab → Play Integrity Fix card). Pick a
  specific Pixel (Pixel 8/9/… and newer as Google lists them) and the fingerprint
  is generated for *that* device. The roster is harvested live from Google's
  Pixel Beta list by `autopif4.sh` (new guarded `PIF_LIST_ONLY` mode — normal
  fingerprint runs are untouched), so every option is a product a current, valid
  Canary fingerprint actually exists for — nothing is hard-coded or fabricated.
  New `features/pif_devices.sh` (`list` / `set <product>`); *Auto* clears the pin
  and restores random selection. `pif.sh` now honours a pinned device.

### Notes
- Both lists load lazily on tab open from cache; the *Refresh* buttons do the
  (networked) crawl on demand. The Pixel list is cached for 24 h.
- OTA `update.json` reflects v1.1.0 after the next tagged release; until then
  install the delivered zip.

## v1.0.2

Keystore engine migration: TEESimulator moves to its own module.

### Changed
- **TEESimulator is now a standalone keystore engine** (`id=teesim`, data in
  `/data/adb/teesim`), built from source at upstream commit `83f75fc` of
  JingMatrix/TEESimulator — the current in-process reference-KeyMint-TA
  architecture, replacing the old TEESimulator-RS native stack that was
  staged inside the Tricky Store module. TEESimulator and TrickyStoreOSS are
  mutually-exclusive keystore2 interceptors; exactly one is enabled at a time.
- **Engine selection is unified under `keystore_manager`** (`auto | teesim |
  trickystore`); `auto` prefers the software TEE. The WebUI engine switch now
  drives the real selector and can re-enable a previously disabled engine (new
  `module_enable`), so changing the engine and rebooting actually takes effect.

### Fixed
- **`CREATION_DATETIME` is stamped at the KEYSTORE security level**, like a
  real device. KRINTEGRITY patches TEESimulator's `getHardwareInfo` to report
  a KeyMint version ≥ 100 to keystore2 (and intercepts that call), so keystore2
  adds the tag the authentic way instead of the simulator injecting it into the
  TA parameters — removing a generate-mode fingerprint. Corresponding source is
  in `patches/teesim/` (GPL-3.0).

### Notes
- 64-bit only (arm64-v8a / x86_64). On a 32-bit device the teesim engine is not
  staged and the stack falls back to the TrickyStoreOSS hardware engine.
- If the software TEE cannot inject on a given device, switch the engine to
  TrickyStore in the WebUI and reboot.

## v1.0.1

True all-in-one: safe to remove the four standalone modules.

### Changed
- **Installer now preserves your Play Integrity Fork fingerprint.** The
  bundled PIF is staged in place, but the installer first captures any
  existing PIF config (`custom.pif.json` / `custom.pif.prop` / app-replace
  and skip lists), reinstalls, then restores it — and keeps a copy in a
  module-independent store (`/data/adb/specter/pif`). So you can delete the
  old **separate control-plane, keystore and Play Integrity modules**
  and lose nothing: keybox / target / security-patch already live in
  `/data/adb/tricky_store`, the control config in `/data/adb/specter`, and
  the fingerprint is now carried across too.
- **Backup helper drops a restore anchor on `/data`.** The migration backup
  additionally stages PIF config to `/data/adb/.krintegrity_migrate`, which
  survives module deletion, so even "delete all four first, then flash"
  restores the fingerprint automatically.

### Notes
- Bundled engines are at their latest upstream tags: TrickyStore OSS
  `v3.1.0`, Play Integrity Fork `v19`, Tricky Addon `v5.0-beta.4`
  (latest tag; `v4.4` is the latest stable).

## v1.0.0

First public build of the KRINTEGRITY attestation stack.

### Added
- **Bundled software TEE — TEESimulator-RS.** A selectable attestation
  engine staged inside the keystore slot (`tee_engine = auto | teesim |
  trickystore`). On devices whose hardware TEE is broken
  (`teeBroken=true`) it supplies STRONG attestation in software, with
  automatic fallback to the TrickyStoreOSS hardware daemon if the
  simulator cannot stay alive. Both engines share
  `/data/adb/tricky_store/{keybox.xml,target.txt}`.
- **New masonic WebUI** in the AutoSystemBoost / KriZygisk visual
  language — emerald + AMOLED, three themes (dark / light / Liquid
  Glass), RU + EN — with a masonic layer (the Key seal, compass wards,
  gold hairlines). Live BASIC / DEVICE / STRONG verdicts, a
  one-tap integrity rite, keybox status & refresh, the engine selector,
  fingerprint refresh, Widevine L1 and automation toggles.
- **Widevine L1** is now a first-class action: a manual WebUI button and
  an optional per-rite step (`toggle_action_widevine`, off by default).

### Changed
- Visible rebrand to KRINTEGRITY (masonic): module name, author
  (krilikd), credits and WebUI. Internal `/data/adb/specter` storage
  paths are unchanged.

### Fixed
- `debug.sh` log-storage total printed `0 KB` (a variable was run as a
  command); now uses arithmetic.
- `boot_hash`: the resolved `ro.boot.vbmeta.digest` is mirrored into the
  Tricky Addon store so both services apply one agreed value instead of
  two divergent stores.

### Credits
Packaged by krilikd. Full open-source attribution in CREDITS.md / LICENSES.
