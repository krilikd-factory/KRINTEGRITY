# KRINTEGRITY — Changelog

## v1.0.1

True all-in-one: safe to remove the four standalone modules.

### Changed
- **Installer now preserves your Play Integrity Fork fingerprint.** The
  bundled PIF is staged in place, but the installer first captures any
  existing PIF config (`custom.pif.json` / `custom.pif.prop` / app-replace
  and skip lists), reinstalls, then restores it — and keeps a copy in a
  module-independent store (`/data/adb/specter/pif`). So you can delete the
  old **Specter + Tricky Store OSS + Tricky Addon + Play Integrity Fork**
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
Built on open source — Specter (dpejoh), TrickyStoreOSS (beakthoven),
TEESimulator-RS (JingMatrix & upstream), PlayIntegrityFork (osm0sis &
chiteroman), Tricky Addon (KOWX712); AlwaysStrong idea (Evokerr & al.).
Packaged by krilikd. Full attribution in CREDITS.md.
