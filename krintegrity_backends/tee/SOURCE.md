# TEESimulator-RS corresponding source

Bundled engine: TEESimulator-RS v6.1.0-321 (versionCode 321), release binary
redistributed by AlwaysStrong v1.0.7. Authors: JingMatrix and Enginex0.
License: GNU General Public License v3.0; see LICENSE and upstream NOTICE.

Upstream project: https://github.com/Enginex0/TEESimulator-RS
Original project: https://github.com/JingMatrix/TEESimulator
AlwaysStrong integration: https://gitlab.com/Evokerr/AlwaysStrong

The exact corresponding source is the upstream repository at commit
6d241e56d6e8146cd67ed4ac3dadc9c632969549 (tag v6.0.1-307) plus
`corresponding-source.patch`, shipped beside
this file. The patch is the complete source diff supplied by AlwaysStrong for
the v6.1.0-321 binary. It includes the Android 17 / KeyMint v5, RSA,
cached-response purge, VINTF and RKP-manufacturer changes.

Binary payload source archive:
`vendor/TEESimulator-RS-v6.1.0-321-Release.zip` in AlwaysStrong v1.0.7.

Only the engine payload is vendored here. The upstream demonstration
`keybox.xml`, default `target.txt`, installer, WebUI/action scripts and debug
diagnostics are deliberately not included. KRINTEGRITY owns installation,
configuration migration and lifecycle integration.
