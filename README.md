# KRINTEGRITY

ALL IN ONE Integrity fix from Krilikd. One module, one WebUI, one reboot cycle:
install → reboot → press **Action** → reboot.

## What is merged

| Component | Upstream | What it does here |
|---|---|---|
| Play Integrity Fork | osm0sis & chiteroman, `zygisk/` + `classes.dex` | Device-prop spoofing (zygisk) and the device-prop matcher run from **Action** (`autopif4.sh`) |
| Tricky Store OSS | beakthoven, `tricky_daemon` + `tricky_store.dex` | Keystore attestation daemon, supervised in `service.sh`/`tricky_supervisor.sh` |

Both are prebuilt binaries from their own release zips (no source was supplied for either, so nothing here is recompiled or re-licensed — see **Renames** below for the only changes made to make them share a module).

## Not included, on purpose

- **No keybox auto-fetch.** `/data/adb/tricky_store/keybox.xml` is seeded once with Tricky Store OSS's own AOSP software keybox and is never touched again. Put your own device's keybox there for hardware-backed (StrongBox) attestation. The WebUI flags when the default (software) keybox is still in place.
- **Specter, AlwaysStrong, APEX X, the KOWX712 keybox rotator (`keybox.kowx712.cc`) and similar rotators are not wired in.** They ship or fetch other people's leaked hardware keybox keys; this repo does not automate that.

## Renames (why two modules can share one `module.prop`)

Both upstreams independently assume the files `classes.dex` and `daemon` live at their own module root:

- PIF's `zygisk/*.so` has `/data/adb/modules/playintegrityfork/classes.dex` compiled in as a fallback path, so **PIF's `classes.dex` keeps its name** at the module root.
- Tricky Store OSS's own `daemon` launcher is a tiny shell script that looks for `$MODDIR/classes.dex`. It was copied in as `tricky_daemon` with that one line changed to look for `tricky_store.dex` instead — everything else is the unmodified upstream script (diff is in git history).
- Tricky Store OSS's `service.sh` supervisor loop is kept as its own file, `tricky_supervisor.sh`, verbatim except for the renamed daemon call and its own lock directory (`.tricky.lock`) — see the diff applied when it was added.

`/data/adb/tricky_store` (keybox, target.txt) is left at its upstream path, unchanged, for compatibility with AutoSystemBoost's own keystore-fix tooling and with a prior standalone Tricky Store install.

## Build

```
tools/build.sh
```

packages `module/` into `KRINTEGRITY.zip`, flashable in Magisk/KernelSU/APatch.

## Status

Scaffolded, assembled and zip-packaged here; **not yet run on a device** — this
container has no Android phone or emulator attached. Before trusting it:

1. Flash, reboot, press Action, reboot again.
2. Confirm in the WebUI: engine = zygisk, device props matched, keystore daemon running.
3. Replace the seeded keybox with your own device's for StrongBox-level attestation.
