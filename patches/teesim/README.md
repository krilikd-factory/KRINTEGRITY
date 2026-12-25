# TEESimulator — KRINTEGRITY patches (corresponding source)

The `teesim` backend bundled by KRINTEGRITY
(`krintegrity_backends/teesim/`) is **built from source** and carries the
KRINTEGRITY-specific patches in this directory. TEESimulator is licensed
**GPL-3.0**, so these patches are published here as the corresponding source
for the modified binaries, together with the upstream tree they apply to.

## Upstream

- Project: **JingMatrix/TEESimulator** — <https://github.com/JingMatrix/TEESimulator>
- Base commit: **`83f75fceda18c771052a8066723881c8dab955b6`**
- License: GPL-3.0 (see upstream `LICENSE`)

## What the patch changes

`0001-keystore-report-keymint-version-for-creation-datetime.patch`
touches only `keymint/keymint_router.cpp` and `keymint/keymint_hook.cpp`:

- `TeesimKeyMintDevice::getHardwareInfo` reports a KeyMint `versionNumber`
  ≥ 100 to keystore2 (400, the attestation version the TA emits) when the
  real backend is an older Keymaster HAL (e.g. 40). keystore2 only stamps
  `Tag::CREATION_DATETIME` at the KEYSTORE security level when
  `versionNumber >= 100`; otherwise TEESimulator injects the tag itself,
  which places it outside the KEYSTORE level and is a detectable
  generate-mode fingerprint. Reporting ≥ 100 makes keystore2 add the tag
  the authentic way.
- `getHardwareInfo` (transaction code 1) is added to `IsHandled` so the
  wrapper above is actually invoked.

No attestation logic, keybox handling or cryptography is changed.

## Rebuilding the bundled binaries

```sh
git clone --recurse-submodules https://github.com/JingMatrix/TEESimulator
cd TEESimulator
git checkout 83f75fceda18c771052a8066723881c8dab955b6
git submodule update --init --recursive
git apply /path/to/patches/teesim/0001-keystore-report-keymint-version-for-creation-datetime.patch
# Toolchain: Android SDK platform-36, build-tools 36.0.0, NDK 28.2.13676358,
# Rust with aarch64/x86_64-linux-android targets + cargo-ndk, LIBCLANG_PATH set.
./gradlew :app:assembleRelease      # produces the module zip under out/
```

The release artifacts (`arm64-v8a/`, `x86_64/`, `classes.dex`) are then
`llvm-strip --strip-debug`-ed and placed in
`krintegrity_backends/teesim/`. The exported `entry@@TEESIM` symbol is
preserved by `--strip-debug`.
