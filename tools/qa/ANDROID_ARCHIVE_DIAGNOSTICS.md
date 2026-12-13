# Android archive diagnostics (offline QA)

These tools examine downloaded TARVOKA Android QA evidence. They do not run
Godot, ADB, the emulator, or the official CI semantic checks. Never use a
synthetic receipt as proof of a CI run. All original evidence ZIPs are read
without extraction or modification.

## Environment

Use Python 3.11 or later in a separate virtual environment. Install
`Pillow==11.3.0` (the current playable-lifecycle workflow's pinned version)
and `cryptography` for the limited RSA signature verifier. Local validation
also passed on Python 3.13, Pillow 12.3.0 and cryptography 46.0.4. If a
different Pillow version produces a visual delta discrepancy, replay using
the CI version before diagnosing a regression.

The cross-ABI checker also requires the system `libzstd` shared library
(e.g. `libzstd1` on Ubuntu). Run only these eight test modules from the repository root:

```sh
PYTHONPATH=tools/qa python -m unittest \
  test_analyze_android_resume_archive \
  test_audit_android_resume_context \
  test_audit_qa_apk_signatures \
  test_audit_android_menu_egl_chronology \
  test_audit_android_suite_bundle \
  test_audit_android_ci_receipt \
  test_audit_android_cross_abi \
  test_audit_android_16k_pages
```

## One-build certification (five emulator jobs)

Download the artifacts of a single completed
`TARVOKA Android playable lifecycle normal and offline QA` run. Keep the
ZIPs, rather than extracting or combining them. The required roles are:

| Argument | GitHub artifact name |
| --- | --- |
| APK.zip (positional) | playable-lifecycle-one-apk |
| --build BUILD.zip | playable-lifecycle-build-evidence |
| --menu-normal MENU_NORMAL.zip | playable-lifecycle-evidence-normal |
| --menu-offline MENU_OFFLINE.zip | playable-lifecycle-evidence-offline |
| --battle-normal BATTLE_NORMAL.zip | playable-active-battle-evidence-normal |
| --battle-offline BATTLE_OFFLINE.zip | playable-active-battle-evidence-offline |
| --pending PENDING.zip | playable-pending-order-evidence |
| --ci CI.zip | playable-lifecycle-independent-audit |

First check the seven source archives:

```sh
python tools/qa/audit_android_suite_bundle.py APK.zip \
  --build BUILD.zip --menu-normal MENU_NORMAL.zip \
  --menu-offline MENU_OFFLINE.zip --battle-normal BATTLE_NORMAL.zip \
  --battle-offline BATTLE_OFFLINE.zip --pending PENDING.zip
```

After the official audit-evidence job succeeds, cross-check all eight
independent CI reports against the original captures, save bytes, traces,
visual receipts and build identity:

```sh
python tools/qa/audit_android_ci_receipt.py APK.zip --ci CI.zip \
  --build BUILD.zip --menu-normal MENU_NORMAL.zip \
  --menu-offline MENU_OFFLINE.zip --battle-normal BATTLE_NORMAL.zip \
  --battle-offline BATTLE_OFFLINE.zip --pending PENDING.zip
```

Retain the stdout JSON and exact source artifact IDs in the project
record. Nonzero exit is a failure to validate, not permission to omit a
report. Check the original workflow conclusion and PR head separately.
These scripts currently support the fixed 2280x1080, API 33, three-menu-cycle
and specific three-turn/pending-order evidence schemas. If the workflow
schema changes, update the verifier and tests rather than bypassing it.

## Differential investigation

- `analyze_android_resume_archive.py EVIDENCE.zip ...`: sampled black
  frames and same-PID EGL log ordering for active battle or pending orders.
- `audit_android_resume_context.py --apk-archive APK.zip EVIDENCE.zip ...`:
  save and reference identity, optionally bound to an independent signed
  APK archive. Historical evidence without the independent reference is
  not certified by this stricter mode.
- `audit_android_menu_egl_chronology.py APK.zip MENU_NORMAL.zip MENU_OFFLINE.zip`:
  cumulative three-cycle logs; avoids counting the same EGL message again.
- `audit_qa_apk_signatures.py APK.zip ...`: narrow observed RSA/SHA-256
  v2/v3 verification, not a replacement for the Android SDK apksigner.

A passing diagnostic is not proof of universal stability, causal attribution
of driver issues, hardware ARM64 support, release signing, update safety
or runner authenticity. The official semantic checks and physical-device
test remain separate gates.

## ARM64 parity and the commercial 16 KiB gate

Download the ARM64 debug APK and its separate public identity receipt from
an Android debug build for the same declared checkout as the x86_64 playable
QA bundle. Verify CI conclusion and artifact identity separately:

```sh
python tools/qa/audit_android_cross_abi.py ARM64.zip IDENTITY.zip APK.zip
```

The checker verifies the observed RSA v2/v3 signatures, SHA-256 receipt,
ELF machine IDs, identical DEX bytes and resource inventory. For the
Godot 4.3 tokenizer version 100 only, it compares decompressed GDScript
payloads with exactly bytes 12–15 of the *inner* payload zeroed: the
4.3 reader does not read that word and the writer does not initialize it.
All other payload bytes must agree. It checks UID cache/import mappings
and classifies the observed single PackedScene suffix difference without
claiming scene semantic equivalence. Unknown resource changes fail.
See the pinned engine sources:
[gdscript_tokenizer_buffer.cpp](https://github.com/godotengine/godot/blob/4.3-stable/modules/gdscript/gdscript_tokenizer_buffer.cpp)
and [resource_uid.cpp](https://github.com/godotengine/godot/blob/4.3-stable/core/io/resource_uid.cpp).

For a commercial APK, extract only its .apk file from the GitHub ZIP and run:

```sh
python tools/qa/audit_android_16k_pages.py TARVOKA-debug.apk
```

Exit 0: static ELF PT_LOAD and direct-map ZIP alignment pass. Exit 1:
a library fails the alignment gate. Exit 2: malformed/unsupported input.
A deflated native library has no direct-map ZIP alignment test; it still
must pass the ELF requirement. This gate is independent of normal 4 KiB
emulator QA, and must not be bypassed to certify a Play release. The
archived Godot 4.3 ARM64 candidate 16659944199 fails: libc++_shared.so
and libgodot_android.so have 4 KiB PT_LOAD alignments (all 7 segments).

[Android's official guidance](https://developer.android.com/guide/practices/page-sizes)
requires 16 KiB support for Play apps targeting Android 15/API 35 and later.
[Godot 4.5 release notes](https://godotengine.org/releases/4.5/#android)
confirm built-in 16 KiB support. Preserve the approved Godot 4.3 production
baseline; compare an isolated compatible-template backport or an isolated
engine-upgrade candidate before changing it. A rebuilt template must
replace both incompatible libraries; ZIP repacking alone is insufficient.
Validate a final signed AAB and generated APKs with official SDK tooling,
then run on a 16 KiB emulator/device (verify getconf PAGE_SIZE=16384),
including cold launch, suspend/resume, tactical orders and save restore.
Re-run existing Godot, visual and physical ARM64 gates after any engine
change. No current APK has been certified for 16 KiB runtime or Play release.
