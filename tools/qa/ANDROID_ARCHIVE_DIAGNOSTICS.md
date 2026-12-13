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


## Commercial submission preflight (separate from emulator QA)

This is a staged release check, not permission to upload a package or claim
Play approval. Keep QA, upload and Play-managed app-signing certificates
distinct. Do not generate, publish or transmit a production key in these tools.

The official Play requirement for new phone apps is target API 36 or later
from August 31, 2026; Android 15+ apps must support 16 KiB page sizes.
See [Play target API policy](https://support.google.com/googleplay/android-developer/answer/11926878),
[Android page-size guidance](https://developer.android.com/guide/practices/page-sizes),
and [Android app signing](https://developer.android.com/studio/publish/app-signing).

Run the two new test modules (JDK 17+ required; tests generate and delete
a disposable signing key in a temporary directory):

```sh
PYTHONPATH=tools/qa python -m unittest -v \
  test_audit_android_release_candidate test_verify_aab_upload_signature
```

Inspect an actual APK (QA is expected to fail this *commercial* check):

```sh
python tools/qa/audit_android_release_candidate.py TARVOKA-debug.apk
```

For the eventual AAB, download bundletool only from its official release.
Version 1.18.3's release asset and SHA-256, verified through the official
GitHub release metadata on December 13, 2026:

```sh
curl -fL --retry 3 \
  https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar \
  -o bundletool-all-1.18.3.jar
BUNDLETOOL_SHA=a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29
printf '%s  %s\n' "$BUNDLETOOL_SHA" bundletool-all-1.18.3.jar | sha256sum --check
```

With the exact final signed AAB, specify the last published version code
(0 for a first release only) and the independently approved SHA-256
fingerprint of the public **upload certificate**, never a private key or a
fingerprint simply copied from the candidate:

```sh
python tools/qa/audit_android_release_candidate.py TARVOKA.aab \
  --previous-version-code "$PREVIOUS_VERSION_CODE" \
  --bundletool bundletool-all-1.18.3.jar \
  --bundletool-sha256 "$BUNDLETOOL_SHA" > release-preflight.json
java tools/qa/VerifyAabUploadSignature.java TARVOKA.aab \
  "$EXPECTED_UPLOAD_CERT_SHA256" > upload-signature.json
```

Both commands must exit 0. Then cross-bind their receipts to the exact
candidate and independently supplied release parameters:

```sh
python tools/qa/audit_android_release_receipts.py TARVOKA.aab \
  release-preflight.json upload-signature.json \
  --upload-certificate-sha256 "$EXPECTED_UPLOAD_CERT_SHA256" \
  --bundletool-sha256 "$BUNDLETOOL_SHA" \
  --previous-version-code "$PREVIOUS_VERSION_CODE" > release-receipts.json
```

The new gate checks exact SHA-256 of the AAB and both receipts, package,
version, SDK, signing identity, pinned bundletool and 16 KiB native
alignment fields. It rejects mismatched or failed receipts, duplicate
JSON keys, invalid field types and a changing candidate. Its PASS means
consistency only: detached receipts are not cryptographically authenticated
by this gate, and both original commands must be executed and succeed in
the trusted release process. It is not a substitute for actual signing,
bundletool validation, device or Play Console tests.

The static checker invokes
bundletool validate and dumps the manifest/config of that same file; it
does not trust preexisting detached text reports. It requires the production
package, valid/increasing version, target SDK >=36, non-debug/test manifest,
both ARM64 Godot libraries and 16 KiB-aligned ELF segments in all supported
64-bit native modules, and an explicit 16/64 KiB alignment request in the
bundle configuration. This is a deliberately conservative project gate;
it does not accept compressed-library fallback or unsupported ABI layouts.
The JDK checker reads every signed payload entry to completion, rejects
unsigned/duplicate entries and unexpected/multiple signer identities, and
checks that both mandatory AAB metadata entries are signed. It does not
certify Play-managed app signing, certificate trust or key rotation.

Next use official bundletool to generate the actual APK set, validate its
signatures/zipalign, and test the install and update path on 4 KiB and 16 KiB
Android hardware or an appropriate emulator (record actual page size and
disable compatibility fallback for the 16 KiB test). Repeat tactical,
save, cold-start, background-resume and visual gates. A static PASS is not
a device test, proof of Play acceptance, store listing approval, or
permission to distribute. No real AAB has passed these gates yet.

The archived ARM64 QA candidate 16659944199 is explicitly rejected by the
new preflight: target 34, debuggable, native 4 KiB alignment and not an AAB.


### Receipt cross-binding checkpoint — 13 December 2026

Staged on `faro/android-release-receipt-binding-staged-20261213`,
parent commercial preflight `ad500858309733cfd3882264f43534de33448ae7`.
Two added files, code commit `8112ed48cbc10bdb1e41510e0542543b18ea5a36`
and tests commit `65aaf4517e5b64b543b585490f0778567155154e`.
Verified Git blobs against local git hash-object:
`142f5b2cb88ca8cc3f31e7e854e2d44fd3260343` and
`f5f66add022bf9ebbb837f79dc597d7f5c74ca68`.
Six local unittest methods pass with both ordinary Python and Python -O;
synthetic receipts only, no real AAB or upload certificate was supplied.
No changes to production, main or CI workflows. No new CI was launched.

At this checkpoint #1741 is merged in `152393b8`; run 49076426022
has seven successful jobs, including five emulator scenarios and
independent evidence audit. #1743 run 49076756086 has successful build
and both menu lifecycle jobs, active-battle queued. Native backport run
49084100411 in progress; G11 device lab 49084337413, Godot 4.6.3
parity 49084582833, EGL 49085897370 and post-merge rules 49084188294
queued. Resume by inspecting those gates and their artifacts, and
reconcile only certified changes. Physical ARM64, 16 KiB runtime, actual
signed commercial AAB and update persistence remain unverified.


### Transactional release preflight — 13 December 2026

The preceding manual commands can now be executed together from a trusted
checkout (Python 3.11+, JDK 17+, Pillow, cryptography). Use a fresh output
directory, not an existing receipt directory:

```sh
python tools/qa/run_android_release_preflight.py TARVOKA.aab \
  --bundletool bundletool-all-1.18.3.jar \
  --bundletool-sha256 "$BUNDLETOOL_SHA" \
  --upload-certificate-sha256 "$EXPECTED_UPLOAD_CERT_SHA256" \
  --previous-version-code "$PREVIOUS_VERSION_CODE" \
  --output commercial-preflight-001
```

The wrapper runs both actual gate subprocesses and the receipt binder
in a disposable work directory. Nonzero exit, timeout, mismatched inputs,
direct gate source mutation or invalid receipts prevent a successful
output. It reserves a new output directory exclusively and writes the
execution marker last. A crash can leave incomplete output; reject any
directory without a complete, matching execution.json and never reuse
an existing directory. This is a trusted-local procedure, not signed
runner attestation or proof of all transitive dependencies. It never
creates or accesses a private signing key.

Code `620104c8d631aaf5e06a0962f4348d7864fa9407`, tests
`93012913f4c17e41b197c69404ea64ba397b8023`; local Git hashes match
published blobs d3c3be3ffe316915a14dd5756ee039344cbed102 and
c7c72bd03e5804232b8497ee24a8cca4dcf03db4. Twelve unittest methods
(six prior, six new) passed both ordinary Python and Python -O.
New cases cover fresh destination, failure/timeout, invalid signature
receipt, AAB/JAR/source mutation, wrong pin/symlink, and actual subprocess
exit-code handling. Actual static and Java signing gate calls in these
orchestration tests are mocked; no commercial AAB was supplied.
No CI workflow or production path changed.


### Concurrent Android results and resumption — 13 December 2026

- G11/device-lab and playable export candidate 7fd32cc6: both runs
  49084337401 and 49084337413 SUCCESS. Independently downloaded both
  ZIPs (16663979221 and 16664446895), verified ZIP/APK SHA and CRC.
  Playable APK 61948a7c has 1316 entries; lab 9a5beec1 has 1320.
  The asset-set difference is exactly the four intended G11 resources
  (compiled scene and remap, compiled script and remap); both ARM64
  native libraries byte-identical. Draft PR #1748 records the evidence
  and requires fresh integration CI; no merge or physical QA claim.
- Godot 4.6.3 isolated run 49084582833: all three native suites PASS,
  original strict serialization comparator FAIL. Independently replayed
  artifact 16664471734 on branch
  faro/android-godot463-value-parity-staged-20261213 @3231e8af:
  seven state values and 22 taps agree exactly, 248 int-to-decimal
  spellings only, raw bytes differ. Six tests pass, three new.
  No cross-engine save migration or Android 4.6.3 build yet.
- #1743 run 49076756086: both menu jobs and build SUCCESS,
  active-battle FAIL (25 black resume frames, PID 5040 preserved,
  EGL_BAD_SURFACE after OnResume, both saves byte-exact).
  Artifact 16664537984 SHA 7f1bcda76f4a68ae82e14ce5ae789bfaac5dcb47e869dc726ac4abd780efe4a9,
  98 entries, CRC intact; diagnostic recorded in PR comment 7668933632.
  Do not merge this candidate or relax the visual gate.
- Next: inspect native backport 49084100411, EGL trial 49085897370,
  post-merge rules 49084188294 and integration PR #1748. Compare actual
  cross-version saves before any engine migration. Commercial AAB and
  physical 4/16 KiB installation and update remain uncertified.

The production branch was not changed by this checkpoint. The commercial
wrapper and engine comparator remain on separate branches.


### Independent completed-transaction verifier — 13 December 2026

After a trusted execution of the preceding wrapper, independently
check its output directory with the original candidate, bundletool
and independently obtained upload certificate and version policy:

```sh
python tools/qa/verify_android_release_execution.py TARVOKA.aab \
  --bundletool bundletool-all-1.18.3.jar \
  --bundletool-sha256 "$BUNDLETOOL_SHA" \
  --upload-certificate-sha256 "$EXPECTED_UPLOAD_CERT_SHA256" \
  --previous-version-code "$PREVIOUS_VERSION_CODE" \
  --output commercial-preflight-001
```

Requires exactly four regular nonsymlink receipt files, a complete
PASS marker with exact schema, matching direct gate source digests
against the trusted checkout, matching AAB/JAR and three receipt
digests, and an independently recomputed binding identical in values
and JSON types. Rechecks input and output digests at the end. Use an
unchanged trusted checkout and private, stable output directory.
The verifier cannot authenticate self-consistent fabricated receipts
or defend against an adversarial concurrent filesystem. It does not
rerun the signature or bundletool gate. Use the actual wrapper for
that, not this verification alone.

Verifier commit 68a40065f80d026efdc16af09f37c5f85a4e80e6,
test commit b5ce7b3a56bf98528a3043d4e8018ee831523018.
Published Git blobs e6942bd20f3e33b881bd6ec90759c6620f9865d6
and bffb338b7108af6af7938e852104b4d5fc2b083b match local
git hash-object. Six new methods PASS, 18/18 total in this commercial
block in normal and -O Python. Tests use real binder/wrapper logic
with mocked external static and Java gates, including receipt edits
with regenerated marker digest, missing marker, extra files, symlink,
duplicate JSON keys, changed jar/source and wrong independent pins.
Separate reruns: six engine comparator, twelve native pair/linkage,
six native loader tests PASS in both modes. Aggregate 42/42 per mode
across these four local blocks. No actual commercial AAB or release
key supplied or accessed, no new CI or production edits.

Current main 152393b8; post-merge rules 49084188294 SUCCESS.
Native backport 49084100411 SUCCESS, subsequent APK pair and API21
stub gates 49087671028/49088186007 queued. EGL 49085897370
in progress (Java template build succeeded, GL class splice stage
running at last check). Migration 49087244657 and five #1748 jobs
queued. Native branch ba341768 records exact ELF audit; do not
duplicate pending work. Resume by retrieving signed-pair and EGL
artifacts and inspecting the new migration/integration results.


### EGL matched APK build success — 13 December 2026

Run 49085897370 / job 150991135217 SUCCESS at PR #1737 head
3828ef3fa3402c19a0358f4e1f78e5c7d8baa392. Two runtime jobs
151000342633 (patched) and 151000342699 (control) queued at discovery.
Independently downloaded both archives, SHA-256 and CRC verified:
16665302670 = 9d4e47280cc93f2a399440adaf1557962ac39c183b05b05cbdc2a16e85db39cc,
16665601774 = cef1e4b6339765e405ef359151965db88c9f70977fd888008262374390352ce5.
Control APK 2c9ea3755784dd322fc7bbaf234c3c86c6d86bd251cff1d7eeb8f235362209d8;
patched APK 89aa3cd1f124c9ee7f77a4b377e35b6e944b24b129071a3b40494d79ffe24c31.
Each has 1320 entries; 1317 non-signature payload entries, identical
inventory, exactly 1316 byte-identical and only classes2.dex differs.
Both DEX SHA-1 header signature and Adler32 checksum match; declared
file length and 212 unique class descriptors independently checked.
Same 19 GL family descriptors and 193 others; descriptor inventory
alone does not establish method-level equivalence. Native libraries
and manifest are byte-identical, x86_64, disposable playableqa package.
The two CI signing reports match certificate
bf3bb047827b534be23df52f41966e272c5feb69d000fb0a55692dd0f0596228;
apksigner not independently run locally. Tactical reference exactly
matches certified artifact 16662070648, SHA
1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5.
Independent evidence posted to PR #1737 comment 7669196671.
No surface recovery claim until actual control/patched results.
No new CI or production edits. Preserve the existing visual gate.


### Local universal APK validation — 13 December 2026

After the real signed AAB preflight succeeds, obtain a local universal
APK set using the same pinned bundletool and an independent disposable
QA signing certificate (never the upload key or production signing
key). Check the resulting archive from the trusted local build:

```sh
python tools/qa/audit_android_generated_universal.py TARVOKA.aab QA.apks \
  --bundletool bundletool-all-1.18.3.jar \
  --bundletool-sha256 "$BUNDLETOOL_SHA" \
  --upload-certificate-sha256 "$EXPECTED_UPLOAD_CERT_SHA256" \
  --apk-qa-certificate-sha256 "$EXPECTED_QA_APK_CERT_SHA256" \
  --previous-version-code "$PREVIOUS_VERSION_CODE" \
  --preflight commercial-preflight-001 \
  --sdk-tools "$ANDROID_HOME/build-tools/35.0.0"
```

This gate requires the two certificate pins to be distinct. It verifies
the complete prior receipt transaction, exact AAB/native inventory
and bytes against the APK, binary manifest policy equality, ELF and
stored 16 KiB ZIP alignment, actual SDK apksigner v2 verification and
zipalign -c -P 16 4, with final input and receipt hashes. The narrow
contract expects a base-only native inventory and a universal APK set
containing toc.pb and universal.apk; rejects split sets, unexpected
native modules/ABIs, compression and ambiguous ZIP paths. It does not
parse toc.pb, generate the APK set, certify its provenance, compare
all DEX/assets, certify Play-generated split delivery or installation.
SDK executable file hashes are recorded, not a complete toolchain
attestation. Trusted checkout/tools and stable inputs required.
Future actual APK set or bundletool layout drift must be investigated,
not handled by weakening the gate.

Implementation 5e9102bd1c9ae0f8ece6a0bf3a529eda6c745800,
tests da421c81ee2936dc26f806130d91dd9a57d4231c.
Local git hash-object equals remote blobs
6b1702a3c2ca800191618036ce8a51f57eb21f86 and
874c978048e130746c4e4cf0a4c720da790eed82.
Six new methods PASS, all 24 commercial methods PASS in both ordinary
Python and -O. Pure ZIP checks exercised with actual candidate
libraries from 16664693809 and real experimental unsigned APK
201daeaff8806478dafa0a1f59e3f2790a9434108365e220ad6aa59a7ab639f8:
native payload equality PASS against synthetic ZIP bundle, control
a9cce9e0f1754da086c03574c781e8d156a609f7a6c9e8008fbcd51ddfa8ed67
rejected, exact APK set extraction PASS. Those archives were local
fixtures, not a real bundletool build. External gate, parser and SDK
calls mocked in orchestration tests. No real signed AAB, SDK or
bundletool available locally, no release or SDK PASS claim.

### PR #1748 fresh lifecycle export — 13 December 2026

Run 49086979345 build-once job 150994604326 SUCCESS. Independent
artifact verification: evidence 16666135422 SHA
088dda2c849afc15be2a711eb021dd7d83c5f0888a3e84a4e9f8eca364f03784;
APK set 16666120478 SHA
868461ed2e12f7ced4acbc53cc277a0c24441e17d8f8348490e93f81607a5263.
Both downloaded, CRC intact. Actual checkout 5c6281ada944bb04d1c0181554a73a926d2f6438
is GitHub merge ref of head 7fd32cc6 into base 152393b8, not the head
itself. APK SHA e32af87f039b45fa780eea984407fe605b9890e637afe6a9015d45ff8b99f293,
33,974,439 bytes, 1316 entries CRC intact, x86_64 playableqa SDK21/34.
Battle reference and 13-file main-source manifest exactly match
certified historical archive 16662070648. Pending reference SHA
a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6
matches the new receipt. Posted PR comment 7669252886.
Five runtime jobs queued at discovery. Rules run 49086979362 running.
Godot 4.6.3 archived migration run 49087244657 started: source save
pins and official desktop engine setup passed; disposable import running.
EGL comparison, signed native pair, API21 stub, remaining integration
gates not yet certified. No duplicate workflows, production edits or
merge. Resume on the new runtime and migration evidence.


### Additional PR integration successes — 13 December 2026

Fresh #1748 PR Android ARM64 export 49086979383 SUCCESS, rules
49086979362 SUCCESS, HQ quality 49086979335 SUCCESS. G11 native
quality 49086979358 running; five playable emulator jobs pending.
Downloaded ARM64 APK archive 16665752338 SHA
b0075ec0ef055ce3b90dbebb641a7ca20e2cb2d10b5fca7dd983f035118d0019
and identity 16666201457 SHA
9b6dee1705fea402e8c822e8c494f224f03d58f22fe0625d6376cda64c668d71.
Both CRC intact. APK SHA
866386f3ec2a9a0653a302e6c68e69eac75fe45ca22e24a366af02a23e24eaed,
31,594,669 bytes, 1316 entries; receipt matches exact bytes, checkout
5c6281ada944bb04d1c0181554a73a926d2f6438, ephemeral certificate
04511dc9f29be4b240a6507ad1b542332879ae0cded696b51901b2e35400a7b9,
no physical Android certification. Both native library hashes
match original 16663979221. The two APK inventories are identical
but 558 entries differ in bytes (489 compiled GDScript, 51 compiled
scenes, 14 import metadata, 1 UID cache and 3 signature metadata).
GitHub comparison of head 7fd32cc6 to the synthetic merge checkout
5c6281ad reports zero changed files. This is observed build output
non-reproducibility, not evidence of gameplay source changes;
do not claim byte-identical exports or assume cause without
investigation. Preserve exact APK pins for each runtime run.

HQ archive 16666295699 SHA
2a595581c0160f29514878c2f922cb93c93c6dab05da95184ab357dbceaa709c,
CRC intact, four valid decoded nonuniform PNGs, dimensions
1200x370, 1280x720 twice and 1280x480. This verifies integrity,
not independent visual sign-off. No production changes or merge.

Engine migration 49087244657 SUCCESS, independently verified
artifact 16665687358; both restored files exactly match originals.
Engine branch 80b45062 records evidence and new official-template
Android trial run 49089569368 queued. Production stays Godot 4.3.


### Root cause classification of the two Godot 4.3 ARM64 exports — 13 December 2026

The previously observed 558 changed ZIP entries are now all accounted
for by independent binary inspection of the exact two signed APKs
(artifact 16663979221 and 16665752338; original SHA pins in preceding
sections). All 1,316 entry names are identical, 758 payload/metadata
entries byte-identical. The changed entries consist exactly of:
- 489 compressed GDScript tokenizer buffers: after Zstd decompression,
  only the four bytes at offsets 12..15 of the decoded 20-byte header
  differ. Every other byte, including the complete identifier, constant,
  line/column and token buffers, is identical. Another 60 GDC files
  were already byte-identical.
- 51 binary PackedScene resources (50 campaign scenes and Main):
  only the five-character suffix of the sole internal PackedScene
  resource name differs. Both external script path and invalid UID
  sentinel, resource offset and every other byte agree.
- 14 texture import records: only their UID strings differ. Their
  texture target paths and all remaining metadata are unchanged.
- One UID cache: 14 paths unchanged, unique numeric IDs map to the
  correct import UID text for each build (no ambiguous mappings).
- Three JAR signature metadata entries. Both APK v2/v3 signatures and
  their complete chunked content digests independently verified using
  the existing narrow RSA verifier. Certificate pins match CI.

Source-format verification used exact Godot source 77dcf97d:
modules/gdscript/gdscript_tokenizer_buffer.cpp blob
e53bc5bc41ae1526e571932c67da88948d543aaa (writer/reader use header
offsets 0,4,8,16, not 12); resource_format_binary.cpp blob
f71257fa76449ab3b704b06c68b19b3dbb8a26fa and .h blob
222e633e589ca5a15872645c62033a9460f81e37; resource_uid.cpp blob
c14121a53b3e92776b0280a9bdf069a17800847d (UID encoding and random
ID generation). No engine source copied or changed. The differing
unused header word is not evidence that executable token data changed;
the exact origin of that word is not independently established.

New narrow read-only auditor
`tools/qa/audit_godot43_export_variability.py` commit
93dea85f0f29fcdd39d2e99c5ec1dbdcc8270209, blob
82712951fae1e9293308b45a06ee6cb6e8520497;
`tools/qa/test_audit_godot43_export_variability.py` commit
8f4ccc765d9ea19780fdb5941fb4b5dfc576d4be, blob
8443d1061a0fddbd32594c0e1a48b8d32a25e614.
Both remote Git blobs match the exact local files. Requires libzstd
and existing cryptography-based signature verifier. Six synthetic
unittest methods PASS in normal and -O Python, including changed
token payload, scene body, UID/remap, texture bytes, manifest,
duplicate/unsafe ZIP paths and unknown inventory. Real two-APK replay
PASS in both modes; byte-identical JSON SHA256
3e33c13dbebaaaff5b50a7b5db861f4bf6c85004a22b34eef6ff7606bb4a6afa.

```sh
python -m unittest discover -s tools/qa -p test_audit_godot43_export_variability.py -v
python tools/qa/audit_godot43_export_variability.py original.apk fresh.apk > comparison.json
```

This diagnoses the specific two APKs, not general semantic equivalence,
reproducible builds, absence of all security issues or an actual
device execution PASS. Never normalize or replace APKs in the release
or runtime gates; exact SHA pins remain mandatory. No production edits,
no extra CI build. At check, x86_64 49090110178, official 4.6.3 Android
export 49089569368, both EGL runtime jobs and all five #1748 lifecycle
jobs remain queued. Main stays 152393b8. Next: inspect these actual
results and preserve each separately pinned APK.


### Full declared ELF alignment — 13 December 2026

Fixed an actual false-positive condition in the commercial branch's
`tools/qa/audit_android_16k_pages.py`: previously a PT_LOAD with
p_align greater than 16 KiB could be counted aligned even if offset
and virtual address were congruent only modulo 16 KiB, not modulo
its own declared p_align. Now requires full p_align congruence
and rejects virtual address + memory size overflow. Implementation
f581805662bff03eff6f4d214577f5059f4c3f65 (blob
36c373263dfa6d7ab2ac6a05c6dd8f5fdedbe9a4), tests
ed3743849dc47793fe16f77755bf474fe0d2dabc (blob
0c2092b8f99ddd3edfdd0ec94eeb88680b01885b). GitHub and local blob
IDs match. Two new regression methods test larger declared
alignments 32/64/128 KiB, false 64 KiB ELF approval despite correct
ZIP alignment, and 64-bit virtual address overflow.

Eight alignment methods PASS ordinary Python and -O. Replayed exact
real signed ARM64 APKs from 16666215999 against the strengthened
auditor: control FAIL, backport PASS, complete reports exactly equal
to original CI alignment receipts in 16665328005. The original
experimental branch remains unchanged. Re-executed 73 local unittest
methods in aggregate across commercial receipt/universal, engine
comparator, native pair/linkage/loader, x86 device/pair, variability
and alignment blocks; 73/73 in both Python modes. These are host
tests (including synthetic fixtures); not additional Android CI.

Production main unchanged, no new build, no signed commercial AAB,
no runtime certification. The exact original APK hashes remain the
basis of any subsequent device check. Existing queued workflows
were not modified or restarted.


### Concurrent main update and safe resumption — 13 December 2026

During final verification, main advanced independently from
152393b8dd1d9369fa3798370fb965f15c036dbf to
44745272b900d11a8b938542c2e4030b83b301d4 (two commits, A08 V1.11.0
integration #1756). No main write by this Android session.
GitHub compare lists 111 changed paths in the concurrent update;
intersection with #1748's 22 paths, the commercial branch's 36 paths,
x86 trial's 37 paths, 4.6.3 trial's seven paths and ARM64 trial's
31 paths is empty (all compared against prior main). This is only
a file-level overlap check, not semantic integration certification.
The new A08 production facade and UnitModels3D now depend on the
approved A08 composition scripts; do not blanket-exclude A08 review
names from Android packaging. No A08 edits or new art sign-off.

#1748 still draft at 7fd32cc6. Its currently recorded merge ref
5c6281ad and all existing artifacts relate to old base 152393b8.
Do not reuse these as evidence of the new combined tree. After
existing lifecycle jobs finish, reconcile against current main
preserving A08 and other concurrent changes; require fresh combined
tree certification before integration. x86/native and 4.6.3 trials
remain intentional historical comparisons, not current main builds.
PR comment 7669489609 records binary variability diagnosis.


### Preserve the complete Godot install-time asset payload — 13 December 2026

Godot 4.3 export_plugin.cpp at exact engine source 77dcf97d, blob
5169b9417f6ac31928f094de73dabd7b6b1b0485, routes AAB project data
to assetPacks/installTime/src/main/assets. The previous universal
APK gate verified manifest and native libraries but could miss game
asset loss. Strengthened tools/qa/audit_android_generated_universal.py
(commit d82d3cf6e7b25a5a5b334435cdb3315e22fdd803, blob
f3993dd3fda58191037b8fe151f43c782f047b13) to compare every asset
byte from base and installTime against the flattened universal APK,
rejecting duplicate merged paths, unknown asset modules, missing
pack manifest, empty project entry point and missing compiled Main
scene. Added per-asset SHA256 and module counts to the receipt.
This is the pinned Godot 4.3 layout, not a generic asset-delivery
validator; pack manifest presence alone does not certify delivery mode.
Tests 45b860a535869e7dce0e0b315563f7578c18615a, blob
1487333743922f4b478fa909ebc1ce695d46c6a1. Both published blobs match
local Git hashes. All 27 commercial receipt/orchestration tests PASS
ordinary and -O Python; three new asset methods. Real archived
APK 16665752338 contributed 1234 assets, 6147559 bytes, copied into a
synthetic installTime ZIP: exact comparison PASS, report SHA
9388680205896be65a5e38da6d64e98faa42329a9d40de15eef0996445131720
(sorted JSON), removal of hq_0.png.import rejected. No real AAB or
SDK invocation in that local replay.

Parallel isolated experimental API36 AAB branch
faro/android-godot43-api36-aab-staged-20261213 starts from ARM64
18a48c0e and uses the two exact previously built native libs, no
production release engine/signing key. Actual build run 49092293532
queued. Main independently advanced to 21e0b7f9 through four new
lifecycle diagnostic files, with no overlap with the previous
A08/Android combined candidate. Existing ten CI jobs were queued
at initial inspection. No production edits by this session.


### Complete install-time delivery contract and real subprocess integration — 13 December 2026

Strengthened the commercial gate itself, not just the later universal
APK comparison. Android documents install-time asset delivery:
https://developer.android.com/guide/playcore/asset-delivery
and local testing:
https://developer.android.com/guide/playcore/asset-delivery/test.
TARVOKA's narrow Godot 4.3 policy expects exactly base and installTime
module manifests, unconditional install-time delivery, no removable
game pack or explicit exclusion from fusing, correct package identity,
and all actual project entry assets. A new sorted canonical inventory
SHA256 binds the exact flattened resource bytes and counts to the
static AAB receipt, combined receipt and independent verifier, then
to the generated universal APK. The static gate now obtains the
installTime manifest through the same pinned bundletool invocation.
An older receipt without game_delivery intentionally no longer
qualifies; rerun the actual gate. Do not infer actual delivery from
a receipt or substitute synthetic XML for real bundletool.

Implementation and evidence:
- 02437927 / 724d8a81: audit_android_bundle_delivery.py and five tests.
  Exact blobs dd8643ecefeb71eee3781385b42eddf4aec1f090 and
  78fed1fe910aa40943e0cfb0d2a015c6d047be52.
- 4ceb8087 / 34982f68: static release candidate includes new delivery
  policy and reuses existing strict JSON hooks. Final blob
  62c1973028f0849f5aacf2fbcde7ff514d57f8d4; updated static tests
  0237c2b5 blob 64b5553bed2ac273e0b709def7ffcf6b9d7c1f30.
- 7af6575c / 262d9bed: typed delivery receipt requirements and tests.
  Blobs 3ae2898c795685977ad873743942480dc3fabca7 and
  a2e1114b5e5a03b5dfaf457aedc82d7a3e1aa99b.
- 4e229b91 / 8f7a6e49: universal asset inventory cross-binding and
  rejection of mismatch; blobs b41eff10bd11855274cde5dba29caff4f729357a
  and 74664ceff65a49aa9c280da80b6dd9db8f380dbd.
- 0d81e020: static ELF/ZIP check no longer imports cryptography via the
  unrelated APK signature analyzer (blob 1e6275190e082004f2b93b1f4257d94365e6e3c8).
  2fa16bd1 / be4c486a: preflight pins the relevant new source
  dependencies and drops the now unused image/signature analyzers
  (final blob c4642c6cbb620e328e528274cfa55d18890e0ebb).
  Python standard library plus JDK17+ and pinned real bundletool
  suffice for this specific release transaction; other QA tools can
  still need Pillow/cryptography.
- d0f3613f: independent execution verifier now propagates the game
  asset digest required by the universal gate (blob
  917ff4a26f10f7780ee042cb7677ed593ff3da6e).
- 5039df7b: new three-method actual subprocess/signature integration
  test, blob 5ac0e572a9c13c43ffc538d8be45dbba10d5df19.

All 12 modified/new code and test blobs verified against exact local
git hash-object, plus unchanged VerifyAabUploadSignature.java blob
2a6d23496989d6867f1a36f63c48572bc7edd7d7. 52/52 local unittest
methods PASS with python -S and python -S -O (standard-library-only
environment), ten new methods versus the preceding 42 relevant
static/alignment/receipt/universal methods. JDK21 local runtime,
fixture jar compiled with --release 17. Real subprocess integration
uses disposable RSA-2048 PKCS12 key, actual jarsigner, exact Java
verification source and actual Python gate/binder/receipt verifier.
Fixture bundletool is explicitly FAKE: it returns fixture XML/config,
does not decode Android protobuf, cannot establish real AAB validity.
A valid synthetic signed archive yields four complete receipts
and nine verified signed payloads, four game assets. Signed on-demand
pack, extra unsigned asset and wrong certificate fail, no output
directory published. The integration found and fixed the missing
asset digest propagation in the independent verifier.

Replayed the actual historical ARM64 APK 16665752338: correct
commercial FAIL (target34, debuggable, 4 KiB native, not AAB).
All 1234 actual assets, 6147559 bytes in a synthetic installTime
archive, produce identical canonical inventory digest to the APK:
cef4d8a7259e7861260f1425012f9413e8acf01188895e63c5dd52e2cb98c489.
This replay is not an actual bundletool conversion.

Main concurrently advanced to c912df61d8864227d70da8399719b1d2eb1cb3a4
(26 paths since 44745272 including four independent lifecycle
diagnostic files and M07 V1.6 inspection Studio integration).
File overlap with the 26bc33fe combined Android/A08 candidate
is empty. No art edits or production merge by this session.
All eleven pending CI jobs remain queued: 49092293532 (API36),
49091360033 (A08 combined), 49090110178 (x86 pair), 49089569368
(4.6.3 export), two 49085897370 EGL variants and five 49086979345
lifecycle jobs. Preserve exact existing runs; no additional build
triggered. Resume by inspecting actual artifacts and reconciling
latest main after the old-tree certification. No real commercial
AAB, SDK, Android device or release key available locally.


### Device-selected ARM64 split APK gate — 13 December 2026

Added tools/qa/audit_android_generated_splits.py (commit e87b60bf4a26566ba2002e1f92fe149af192a7a8, blob
0e8449647dfabf0f2845bca3259cea3eb729a079) and seven regression
methods in tools/qa/test_audit_android_generated_splits.py (commit
aeacfce514b4ffa5caabdf3c393d575dfb805cf4, blob
768b9201df78897191685ac25cefb207e4eaad15). Local git hash-object
matches both published blobs. The existing universal APK gate is
unchanged. This additional gate checks a local device-specific split
set from the same trusted release preflight. It does not install
anything or authenticate Play-generated delivery.

Official command reference:
https://developer.android.com/tools/bundletool
https://developer.android.com/guide/playcore/asset-delivery/test
Bundletool 1.18.3 ExtractApksCommand source
d7e45e06ae39e73887e2bec1b10a37e6a972e4c3 confirms default inclusion
of install-time asset modules and extraction by APK basename.
AndroidManifest.java 7b422b5559b0620de4334ac7ede664f2ab1fdacb,
ManifestEditor.java 5583036a476e09ab77560f5cc5a345587cd2aef3,
ModuleSplit.java 767517568cc4ab948c4d1b62b1bc6ed547b0ddf0 and
AssetModuleSplitter.java 54146590f5263c2e4894ef46bbea3bda1d24a5a5
were inspected for split IDs, configForSplit and asset slices.
No external code copied.

Use a simple device spec (e.g. supportedAbis ["arm64-v8a"],
supportedLocales ["en","es"], screenDensity 420, sdkVersion 36)
and a previously generated local non-universal .apks with a separate
QA certificate:

```sh
python tools/qa/audit_android_generated_splits.py TARVOKA.aab QA.apks \
  --device-spec device-arm64.json \
  --bundletool bundletool-all-1.18.3.jar \
  --bundletool-sha256 "$BUNDLETOOL_SHA" \
  --upload-certificate-sha256 "$EXPECTED_UPLOAD_CERT_SHA256" \
  --apk-qa-certificate-sha256 "$EXPECTED_QA_APK_CERT_SHA256" \
  --previous-version-code "$PREVIOUS_VERSION_CODE" \
  --preflight commercial-preflight-001 \
  --sdk-tools "$ANDROID_HOME/build-tools/35.0.0"
```

The narrow policy verifies the trusted preflight, exact APK-set
member hashes and unique basename/hash association, base and
installTime master split presence, package/version and config
attachment, complete asset hashes and module ownership, ARM64
native bytes and full ELF plus stored ZIP alignment, and invokes
SDK apksigner v2 and zipalign on each selected APK. It checks input
and receipt hashes again at the end. It does not compare all DEX,
validate arbitrary targeting options, parse the protobuf TOC
independently, prove APK-set origin, or certify installation. An
unexpected real bundletool layout should be diagnosed, not silently
accepted. A simple device spec is a static selection, not a physical
device or proof of page size.

59/59 commercial host unittest methods PASS in python -S and
python -S -O, including seven new methods. Actual archived APK
866386f3ec2a9a0653a302e6c68e69eac75fe45ca22e24a366af02a23e24eaed
provided 1,234 assets (6,147,559 bytes); actual pinned ARM64 backport
provided both native ELF libraries (75,514,288 bytes). Repackaged
only into local synthetic AAB and three split ZIP fixtures with
synthetic binary manifests; static collect PASS, asset digest
cef4d8a7259e7861260f1425012f9413e8acf01188895e63c5dd52e2cb98c489
matches prior inventory. Removing actual project.binary and
misaligning actual native ZIP offsets both rejected. SDK and
bundletool selection mocked in orchestration tests. No real AAB,
actual bundletool extraction, Android installation, SDK signature
verification or Play delivery performed in this block.

Main remains c912df61d8864227d70da8399719b1d2eb1cb3a4.
All eleven previously queued jobs still queued at final inspection.
No extra build, production edit or merge. Next retrieve the actual
API36 debug AAB/universal artifact if successful, then evaluate
actual split generation with trusted tools, separately from commercial
receipt policy (debug package intentionally fails commercial gate).
Continue the existing EGL and combined-tree runtime gates as results
become available.


### Pending CI results resolved; focused follow-ups — 13 December 2026

Previous eleven jobs completed: eight PASS, three FAIL. API36
49092293532 actually exported a debug AAB but jarsigner reported
unsigned; fixed explicit disposable signing and reused exact Java
verifier, new run 49129607831. A08 49091360033 failed before export
because default Python lacked hashlib.file_digest; fixed explicit
3.11, run 49129541452. x86_64 pair 49090110178 and official 4.6.3
exports 49089569368 PASS, independently verified downloaded APK
hashes, ZIP/ELF and native receipts. New x86 genuine page runtime
matrix 49129818261 and official 4.6.3 runtime 49130007259 reuse
existing exact APKs; no duplicate builds.

EGL 49085897370 matched offline control and patched variants both
PASS. Verified artifacts 16667918347 (148 entries) and 16667699138
(149 entries) SHA
6dff0e9da49cfb61ed5dd40356e428c78d097306e68d0a275885464e396ec56f /
44407800a721873564b36c02eb331370c9902ff28190053ca3b2adc59bf6e647.
Both CRC intact, ten actual final 2280x1080 PNG/trace hashes and all
four save hashes verified per variant, exact historical reference.
Both recovered same resumed PNG
252d7ad2ec847fb09b82a106a96acc635475e1b34703be970b3a269ca4309b07.
Both log EGL_BAD_SURFACE, patched logs renew surface generation 3.
Offline comparison does not distinguish efficacy. New matched
normal follow-up 49129877791 reuses APKs and historical harness,
commit ada451be99a60f87368d4c2a3565167fa2ac5ef4, no rebuild.

#1748 lifecycle 49086979345 four of five runtime scenarios PASS;
normal active battle 151001598303 FAIL. Independently verified
artifact 16668397746 SHA
ef0ac14008e4803b2aa78a37485c3e1ce588d96e0ba067fc29c364ece6170b9f,
136 entries CRC intact. 25/25 resume frames rejected, all decoded
RGB entirely black, same PNG SHA
ae1de107dc9ca678fef66280fe4b7b0d235a4c746875f2e12c4cb15f9c2333ec.
PID4976 preserved, activity top-resumed, first auto/manual files
unchanged (SHA 1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471).
BufferQueue abandoned and EGL_BAD_SURFACE logged. Independent CI
suite audit skipped. Keep PR draft; no relaxing pixel or save gates.
Comments #1748 7675335129 and #1737 7675335572 document findings.
Main unchanged at c912df61d8864227d70da8399719b1d2eb1cb3a4.
Resume with five new runs; eight jobs total. No commercial AAB
certification, no physical device, no production merge.


Final coordination refresh: A08 retry 49129541452/job 151129147529
started; setup-python 3.11 and the previously failing A08 host/source
gate both SUCCESS, all four prior identity/native/resource/archive
fixture groups SUCCESS, Java and SDK setup SUCCESS; official engine
download in progress. No APK claim yet. Other seven new jobs queued.
Main advanced independently to 759304672da78730c4ff12c2c45e05bfa601a523
by a single changed path .github/workflows/tarvoka-3d-pages.yml
(pinned Pillow dependency fix for Studio export). No overlap with
Android/A08 integration or production write by this session.


### Actual A08 export, AAB signature and x86 receipt corrections — 13 December 2026

49129541452 A08 combined export SUCCESS; actual APK 16682363641
SHA 237ac1f4bdc81f84a3109ebe6c0d9da08c5671c35f44cffc07dd9ddbf2062723,
31,734,616 bytes, 1366 ZIP entries, independent 31/31 compiled
resource SHA/remap checks, zero removed entry names vs 16665752338,
50 new entries (25 scripts/remaps), same two 4 KiB ARM64 native libs.
Independent v2/v3 cryptographic check passed. No runtime or art
approval, no production merge. AAB 49129607831 signed 1345 entries
and passed actual bundletool validation; actual API36/min23,
install-time asset pack and PAGE_ALIGNMENT_16K confirmed in
artifact 16682608352. Native bytes differ for Godot: hypothesis
Gradle stripping, enabled existing doNotStrip property, new
49131203942. Previous actual failed AAB not retained; next failure
will preserve diagnostic AAB. x86 old 49129818261 failed in two
scenarios at tuple/list signature comparison; independent local
RSA v2/v3 and mutation checks on both exact APKs confirm canonical
JSON equality. Workflow fixed 88dca51a; new 49131178881. EGL normal
49129877791 and 4.6.3 runtime 49130007259 pending. Main remains
759304672da78730c4ff12c2c45e05bfa601a523. No new production
edits or actual physical Android test. Resume from these five
run IDs, including the known-bad old x86 matrix only for closure.
