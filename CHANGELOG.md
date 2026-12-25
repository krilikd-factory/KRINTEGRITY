# KRINTEGRITY — Changelog

## v1.0.0

First public build of the △ KRINTEGRITY attestation stack.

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
  Glass), RU + EN — with a masonic layer (all-seeing-eye seal, pyramid
  keystone, gold hairlines). Live BASIC / DEVICE / STRONG verdicts, a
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
Built on open source — Specter (dpejoh), TrickyStoreOSS (beakthoven),
TEESimulator-RS (JingMatrix & upstream), PlayIntegrityFork (osm0sis &
chiteroman), Tricky Addon (KOWX712); AlwaysStrong idea (Evokerr & al.).
Packaged by krilikd. Full attribution in CREDITS.md.
