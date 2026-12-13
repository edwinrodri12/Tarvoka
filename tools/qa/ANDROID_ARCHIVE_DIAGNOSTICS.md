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


### Combined A08 V1.11.0 and Android integration candidate — 13 December 2026

Previous main 152393b8 advanced to 44745272b900d11a8b938542c2e4030b83b301d4
through independent A08 integration #1756. Previous Android integration
draft #1748 head 7fd32cc68319e39795d14e9510e3dd523bf2b40e remains unchanged.
Compared both branches from old main: 111 A08 paths and 22 Android paths,
empty intersection. Staged exact combined tree
aeb53063636857e891cd5fbc259928a4a69a0b62 in two-parent commit
9cbf6acc12674030d79df8ac26f3fc1d1cb2d61e on new branch
faro/android-a08-combined-qa-staged-20261213. Both parents are ancestors.
GitHub compare confirms exactly the 22 Android changed paths versus new
main, and exactly the 111 A08 paths versus the old Android head. Reused
the 22 exact Git blobs from #1748; based the new tree on new main.
No main write, no PR merge, no overwrite of previous tests. This staged
combined tree is not yet a certified Android runtime.

Traced the explicit A08 production facade/Bomber preload chain and
shared VisualStyle, WinterBattleBiome and UnitModels3D dependencies.
31 exact source blobs pinned from the combined tree; none match the
current preset exclusion patterns. These are the A08-focused script
dependencies, not every dynamic or other-unit resource in the game.
Do not remove review/prototype-named scripts that production uses.
New `tools/qa/audit_android_a08_export.py` commit
dbb211c6907789f93fbb821193a0775eabeecd82, blob
b06a4f18ba517ce8808c696020d41a9b85759168; five host tests in
`tools/qa/test_audit_android_a08_export.py` commit
26a6f3001f117f84b359d1594280f8b022497612, blob
72c1439278c207037c21ed03242ae1c300b98ebd. Remote blobs match local.
Five tests PASS normal Python and -O; old actual APK from 16665752338
correctly rejects missing A08ProductionArt. Positive APK fixtures are
synthetic. Auditor checks source blob identity, exclusion patterns,
compiled resources, exact remaps and Godot 4.3 tokenizer header, not
full token decoding or compiler/source semantic equivalence.

Single new focused ARM64 export workflow
.github/workflows/android-a08-combined-export-qa.yml commit
d43fedda5ea259b0a9df708da35548a8a7ffe703, blob
77a3c9283d629093991e281b71d966c5c035b966; run 49091360033/job
151008393639 queued. Derived from the successful #1748 debug export,
no persistent secrets or production key, official 4.3 editor/templates,
records engine input hashes, verifies approved source before/after
export, original launcher/ABI/signature/resource boundary and 31
compiled A08 remaps. Source pins are intended for this exact A08
version and will deliberately reject later changes until reviewed.
The artifact uses the existing production package ID with a disposable
debug key: no distribution or existing player installation.
No second export of the old tree. Five old lifecycle jobs, two EGL
runtime variants, x86 pair and 4.6.3 official Android export remain
queued. Existing #1748 old-tree receipts cannot certify combined tree.
Resume with new export results and fresh combined runtime certification;
preserve all concurrent work.


### A08 export runner dependency fix — 13 December 2026

Run 49091360033/job 151008393639 failed before source gate/export:
test_audit_android_a08_export reached hashlib.file_digest and the
runner's default Python lacks it (AttributeError). This is an actual
host dependency error, not evidence that A08 geometry or resources
are broken. Commit 460665d42b31675e6c80c5ec12de7a1145946e9b
pins actions/setup-python@v5 Python 3.11 before all host tests
(workflow blob 87fefb388b78f53d5b24ca8d77b3b3dde921d4b5).
No changes to the source audit, resource list or game. New run
49129541452 queued. The existing 31 pinned sources and APK resource
gate remain mandatory. Main still c912df61, combined candidate
intentionally historical; no merge or combined-tree certification.


### Actual combined ARM64 A08 export PASS — 13 December 2026

Retry 49129541452/job 151129147529 SUCCESS at 460665d42b31675e6c80c5ec12de7a1145946e9b.
Downloaded and independently verified three archive SHA256/CRC:
16682916436 a3edd78349fd8064ec79e0024ec93b65da9431c156aabad0ca8327d389e12f57 (12 entries);
16682363641 c75c6f68467dfa5831e1da6bbd9e1918c062fff870afed8ebcbb003e708407c8 (APK);
16682298901 b65d442ad1fdf1312a04295ebc84d8cf6c5011550e8edf8080002befe97c9173 (identity).
APK 31,734,616 bytes SHA 237ac1f4bdc81f84a3109ebe6c0d9da08c5671c35f44cffc07dd9ddbf2062723,
1366 entries CRC intact. All 31 compiled A08 dependency SHA256
and exact remaps independently compared with receipt. Compared to
the earlier real APK 16665752338: zero missing entry names, exactly
50 additions (25 A08 compiled scripts and their 25 remaps), 558
changed existing entries; no claim of equivalence of those changes.
Both original ARM64 native library hashes unchanged (4 KiB baseline).
Independent local RSA v2/v3 content digest and signature checks PASS
using a narrow implementation, both Python normal and -O; same CI
certificate 912cd6e682826a415937207a606b22cff3790ceed5e528480a39bb7f6719237a.
APK chunked content digest
6b29a26aee3c91b191ba8320a6eb44b13991fd568ff01f1e9e59f13ff364526d.
Production-source-changes.patch empty. No physical installation,
A08 visual runtime signoff or main merge. Debug signer and production
package identifier: do not distribute or replace existing game.
Main remains 75930467 at verification; candidate still historical.
