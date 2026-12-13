# Android lifecycle diagnostics (host-only)

The tool reads the two archived **playable-lifecycle-evidence** ZIPs directly, with no emulator, third-party packages or extraction. It complements (does not replace) functional lifecycle audit. Run from the repository root:

    python3 tools/qa/test_android_lifecycle_diagnostics.py
    python3 tools/qa/android_lifecycle_diagnostics.py normal.zip offline.zip > lifecycle-diagnostics.json

It checks the declared checkout/APK, mode, API 33 x86_64 emulator, PID continuity, diagnostic process identity and readiness receipts. It reports sampled PSS/RSS/swap PSS/native allocation in KiB, readiness time from the producer's polling start (not full app startup), attempts and Android UI cumulative counters. Counter intervals are emitted only within the same process and statistics epoch. Archive SHA-256 values are emitted for comparison against trusted GitHub metadata; a matching declared APK hash alone does not authenticate the archive or establish that the APK bytes were independently verified.

## Baseline — 2026-12-13

Run [49076756086](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076756086), checkout 98c2eda6a10878fda2df3f4404858158df8fdc73, APK SHA-256 5007764605adb8ae9b35aabf884f8d1d66627a61d224acb468fa15bc090a1076. Normal ZIP 16664800896 (SHA-256 1b76600bf576fc4359c64b4cc0c5b5e1b207389f06a196bc11f4625313c8d927); offline ZIP 16663868690 (SHA-256 4733da6a638dcbdf2884a13265a7e1a34573c4e0086de51c7fda3fe8f145482d).

| Metric | Normal | Offline |
| --- | ---: | ---: |
| Initial readiness (s) | 30.531 | 22.483 |
| Resume 1 / 2 / 3 readiness (s) | 13.170 / 14.448 / 13.573 | 14.244 / 11.564 / 9.212 |
| Cold relaunch readiness (s) | 28.007 | 16.084 |
| Resume 1 to 3 PSS change (KiB) | -29315 | +1352 |
| Resume 1 to 3 native heap allocation change (KiB) | +147 | +130 |
| Peak resume swap PSS (KiB) | 15982 | 50 |

Both real emulator archives parsed successfully; six synthetic test methods passed, covering rejection and counter-reset cases. The sample is only three resumes per mode, on two separate virtual devices. Normal PSS decreased while swap rose; it would be misleading to treat that as an optimization or to declare absence of leaks. Android ViewRoot/gfxinfo counters are not Godot renderer FPS. No mobile performance threshold or physical-device certification is imposed. The baseline APK predates the new native Back route; its results do not certify PR #1747.

This branch deliberately does not modify the active candidate or its CI. Next: compare the new candidate's artifacts when available; use Godot frame timing and physical ARM64 tests for a commercial performance gate.

## Cross-revision comparison

    python3 tools/qa/android_lifecycle_diagnostics.py candidate-normal.zip candidate-offline.zip --reference baseline-normal.zip baseline-offline.zip

The additional revision_delta object contains candidate minus reference values for matched mode/stage, not a regression score. Each pair must independently share an APK and checkout. Android UI counters are deliberately excluded from cross-run deltas. Seven test methods pass including stage-inventory mismatch.

Second observed pair: [run 49076426022 / PR #1741](https://github.com/edwinrodri12/Tarvoka/actions/runs/49076426022), checkout cef08e84cf20ccce8f844040545781ac9181d129, APK c5d868feb0292c7bca5cd3fd1c8ba993784c3bc9af5ead8bc1dd1aedb9bd665d. Normal ZIP 16660999907 SHA-256 911f89989b9ddb309cca4b1efb96c1c6ff90803263b3f70d24c74c11fc766ff9 (151 entries); offline ZIP 16660774906 SHA-256 d757f81958e773bd34928a5d50deaa5c6fec26c85a662f4b16da1d3bcf28ba83 (213 entries). Both CRC checks passed. The independent audit ZIP 16663357626 SHA-256 c9cc2ebbac4e6f8157d7601e65cf6e62ea93b338b046140f3b9ad81c7c54ea37 (8 entries CRC OK) reports PASS for both menu modes, both active battle modes and pending orders; all seven jobs succeeded.

| Metric | Normal | Offline |
| --- | ---: | ---: |
| Initial readiness (s) | 20.961 | 21.320 |
| Resume 1 / 2 / 3 readiness (s) | 8.963 / 8.787 / 9.871 | 13.815 / 11.750 / 11.078 |
| Cold relaunch readiness (s) | 19.600 | 15.813 |
| Resume 1 to 3 PSS change (KiB) | -38520 | +1368 |
| Resume 1 to 3 native allocation change (KiB) | +144 | +133 |
| Peak resume swap PSS (KiB) | 63 | 53 |

The two pairs show similar native allocation changes across three resumes. Different runners and builds prevent attributing time or PSS changes to a specific code change.

## Active battle recurrence: #1743

Run 49076756086 job 150975703184 failed at battle-resumed after first auto/manual save. Independent audit job 150994378643 was skipped. Artifact 16664537984 SHA-256 7f1bcda76f4a68ae82e14ce5ae789bfaac5dcb47e869dc726ac4abd780efe4a9 (98 entries CRC OK). Process 5040 remained focused/resumed; the archived trace rejected 25 captures. The inspected first, last and diagnostic screenshot are completely black at 2280x1080. Process log records OnPause/OnStop then OnStart/OnResume, BufferQueue abandoned, EGL_BAD_SURFACE and !readyToDraw. Crash log is empty; a separate earlier Godot can_process condition error is also present and must not be silently ignored. Both first save files and failure diagnostic saves share SHA-256 1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471. SurfaceFlinger lists a Godot BLAST layer with a 0x0 active buffer. This supports the known same-PID black surface failure; it does not establish why the renderer failed.

#1741 succeeded on a different build. #1735 render suspension experiment failed its offline battle job despite normal battle success. #1737 native surface-generation experiment remains separate (latest run 49085897370 queued at review). Do not infer recovery from successful menus, preserved saves, or a different revision. Do not change the active #1747 candidate while its exact CI run 49086442278 is pending.

## Provenance and readiness receipt hardening

Pass independently obtained GitHub artifact digests (bare lowercase SHA-256 or the API's sha256: prefix) to verify the four archives before using their metrics:

    python3 tools/qa/android_lifecycle_diagnostics.py candidate-normal.zip candidate-offline.zip --sha256 NORMAL_SHA OFFLINE_SHA --reference baseline-normal.zip baseline-offline.zip --reference-sha256 REF_NORMAL_SHA REF_OFFLINE_SHA

Without an expected digest, the report explicitly sets archive_sha256_verified=false; with a matching supplied digest it sets true, including both sides of the revision delta. This establishes a match to the supplied digest, not the trustworthiness of its source. The reader hashes the same open archive before and after analysis. All 56 readiness attempts across the four historical ZIPs were read with CRC checking and their order, timing, file inventory and successful capture hashes checked. Newer traces also require the per-attempt PID and capture_sha256, including rejected attempts. Older traces lack those fields; capture_pid_digests=false makes this limitation explicit. No visual decoding or functional certification is implied; use the independent lifecycle visual auditor for that. Eleven host test methods passed, including bad digest, reordered samples, extra or substituted captures, and rejection streak reset. Both real pairs reproduced with all four expected digests verified.

## APK binary provenance

The normal/offline pair must now share the exact bytes of main-source.sha256. Optionally add --apk-archive candidate-one-apk.zip --apk-archive-sha256 APK_ZIP_SHA and --reference-apk-archive baseline-one-apk.zip --reference-apk-archive-sha256 REF_APK_ZIP_SHA to the cross-revision command above. This streams the APK itself out of the ZIP, checks its SHA-256 against both emulator receipts, binds source_commit.txt and main-source.sha256, and checks the container archive before and after analysis. This is not an Android signing or reproducible-build verification.

Both real APK ZIPs verified with independently retrieved GitHub digests:
- #1743 artifact 16662037594 SHA-256 e7b2fe235aabcfddd702827d412879be574b5eca7940eb3f7ba9389455d54abb; APK 33,983,038 bytes; source manifest digest 19e84985c12203c4d6a09580d639f32298bb0f35263a160167d456479c962826.
- #1741 artifact 16659569803 SHA-256 f9fb18d0d77421a60ff150d29d70326bbfffe448ce1d45e9639dbe373c75f25e; APK 33,983,038 bytes; source manifest digest 5bcc6751e0fa50f2549c4aebb344247f7fccf6876febeb36782d68647ca459e8.

Twelve host tests pass, including substituted APK, mismatched checkout/manifest, missing/duplicate entries and incorrect archive digest. Full CLI reproduction passed with all six real ZIPs verified; all 56 historical readiness attempts bound to their archive, and separately all ten modern readiness traces from the host ADB simulation accepted with per-capture PID/digest fields. Simulated traces are not emulator execution.

## Host CI

The isolated android-lifecycle-diagnostics-host.yml workflow is scoped to its own scripts and workflow path. It compiles Python, runs all fixture tests and checks CLI help with Python 3.11; it does not install dependencies, download historical artifacts or start emulators. All its commands passed in the local Python 3.13.5 environment; YAML structure was parsed and permissions/path filters checked. GitHub Actions execution on Python 3.11 remains pending integration. Do not open overlapping PRs merely to rerun the large emulator matrix.

## Network and source receipt classification

The comparison now rejects offline labels without a complete, disconnected network receipt inventory: 21 historical boundaries, or 24 for archives containing the separate system Back trial. Every boundary must record airplane mode enabled, Wi-Fi disabled and exactly one disconnected default-network line. Normal archives must not contain offline receipts; this does not prove the normal device was continuously online. The system Back method receipt is checked when present, not a substitute for visual/native Back certification.

The source manifest must contain unique, safe relative paths with SHA-256 digests and the seven core game/scene/save files. Historical manifests have 19 entries (#1743) and 13 (#1741). Exact coverage of the checkout remains the build auditor's responsibility.

Local validation: 15/15 test methods passed, including missing/extra/connected network evidence, 24-boundary Back fixtures, malformed/duplicate/path-traversal manifest entries and omitted core files. Python compilation passed. Full comparison of six authentic historical ZIPs passed with all supplied archive digests, 42 real offline boundaries, 56 historical readiness attempts and both APK binaries. No change to main or the existing Android/EGL CI candidates.

## Navigation timing receipts and comparable protocols — #1747 actual replay

PR #1750 was merged into main at 21e0b7f941c0a9cb4ee0db0898ac844d603df8ee after four successful workflows. This follow-up adds a navigation section to each diagnostic report without changing the game or the emulator workflow. It replays the archived settings/return traces (six historical stages, eight with the additional system Back trial): exact file inventory, trace PID, finite bounded elapsed time, chronological order, reported difference-fraction acceptance, consecutive matching samples, SHA-256 of available capture receipts, final frame identity. It reports the first sample in the final successful two-frame streak and completion time. The tool still does not decode pixels or independently recompute image differences. It does not replace the functional visual/touch/focus auditor. A legacy minimal archive with no navigation traces or captures is explicitly marked coverage=absent, not certified as having navigation evidence. Older rejected capture records lacking hashes remain limited by the trusted outer archive digest.

Within a normal/offline pair, Back protocol, navigation coverage and per-stage PID/digest receipt protocol must agree. Cross-revision reports retain signed numeric differences but explicitly label whether the two revisions used the same Back protocol. No speed improvement is inferred from a comparison of distinct runners or different sequences.

Run 49086442278, exact candidate #1747 old head 25a49d74 / merge checkout a219b10afd8dd7d3f12314e62df48901dbfe3fd6. Normal ZIP 16667810071 SHA-256 82a96db255f88af9644879fc92a169e9837325131b670a5f98667d8c8b2e0717, offline ZIP 16668126299 SHA-256 7e3bbccebf1aeead2cf1a89468da45277fc0e0c7e34dbfb25033ea287ebe559a, shared APK ZIP 16665965159 SHA-256 63dc1a5daa69ce684841b2cc5cb39367ec029657ecef8d23c5c42ab49be6e7f1. Actual APK SHA-256 947c9a99badd2107a800d00d783d8cd68aa966a8e23591fba9e6d017b3a7071d. Both menu jobs succeeded, active battle normal failed before game launch; combined functional audit skipped. The new diagnostics do not manufacture that skipped receipt.

| Metric | Normal | Offline |
| --- | ---: | ---: |
| Initial readiness (s) | 19.591 | 21.267 |
| Resume 1 / 2 / 3 readiness (s) | 8.089 / 8.018 / 7.662 | 11.567 / 9.035 / 14.195 |
| Cold relaunch readiness (s) | 12.451 | 20.124 |
| Resume 1 to 3 PSS change (KiB) | -3013 | +1308 |
| Resume 1 to 3 native allocation change (KiB) | +113 | +133 |
| Peak resume swap PSS (KiB) | 34160 | 51 |
| Back return first sample of final matching streak (s) | 5.080 | 7.346 |
| Back return two-sample completion (s) | 9.375 | 13.742 |

Polling times are measured from producer polling start and include capture/check overhead and waiting between samples; neither first match nor completion is an input-latency measurement. The large difference in swap usage and the small number of samples prevent a memory-leak or performance conclusion. The new pair includes a Back trial absent in both historical pairs, so same_system_back_protocol=false in cross-revision deltas.

Validation: reconstructed original production diagnostic and original 15 tests byte-for-byte (Git blobs 51b5914f / ef51e13c). Extended exact local files 60cd2216 / 9c08823b; 19/19 unittest methods PASS, including four new methods and malformed trace/PID/digest/chronology/coverage/protocol mutations; py_compile PASS. Replayed all three actual pairs (#1741/#1743/#1747), verified nine external SHA-256 and ZIP CRC inventories including three actual APK binaries, 83 readiness attempts, 118 navigation attempts across 40 stages, 66 offline boundaries. Both historical and newer receipt formats pass. No new emulator or Godot execution. Independent host CI is still required for this follow-up. No modifications to active #1747 candidate 0c3537d or separate EGL experiment.

## Cross-revision navigation protocol comparison (staged)

Cross-revision diagnostics now report whether readiness capture receipts use the same protocol and add a separate navigation comparison. Navigation deltas are emitted only for complete recorded transition coverage with matching Back protocol, ordered stage inventory and per-stage capture receipt protocol. Otherwise the report names the exclusion and emits no navigation deltas. Matching legacy receipts remain explicitly legacy; equal protocols do not imply equal runner conditions or a causal performance improvement. Existing readiness/memory numeric deltas and archive identity fields are preserved. Local validation: nine targeted Python unittest methods passed against the extracted comparison functions and synthetic report fixtures; py_compile passed on that slice and its tests. Full integrated archive suite and fresh CI remain pending. Staged separately on exact #1764 head 1fc34536; do not change its active CI or merge independently. No emulator or Godot execution.

## Full local replay and strict JSON diagnostics — staged follow-up

The complete previous module and test suite were reconstructed locally and verified against exact Git blobs b4e2b3b7a701efd3d1b8b87ae1506d298090b8c1 and a3422f827d79d007cdd0b93fc921ce9304a354bc. All 28/28 baseline unittest methods passed. New strict receipt decoding rejects duplicate keys at all depths and NaN/infinity (including overflowing JSON float exponents), even in unused fields. Range checks now precede float conversion for extremely large integer timing/fraction inputs; same incomplete stage inventories cannot be treated as comparable navigation protocols. Four new regression methods cover 19 mutation subcases and both Back inventories. Full final suite 32/32 PASS (0.845s), py_compile and CLI help PASS, exact tested final blobs ac004ec50672c4cf9cc589eb9a3fe305e5112857 and 466998ab6cf1a47d3c774da93a6ca09ab5d40bb8. All tests use synthetic archive fixtures, not new Godot/emulator runs. Exact current #1747 build-once job151130163187 succeeded; six device jobs are queued. Keep parent #1764 active CI and #1747 unchanged; stage these changes until exact candidate review.

## Independent pre-device build artifact verification — 2026-12-13

The staged diagnostic CLI now accepts `build APK_ZIP BUILD_ZIP --sha256 APK_ZIP_SHA BUILD_ZIP_SHA` without changing the historical lifecycle CLI. It validates independently supplied outer digests, CRCs, unique archive members, matching checkout/source manifest, actual APK bytes, both reference JSON receipts, exact APK entry inventory and required x86_64 QA content. It does not verify signing or certify runtime behaviour. Local full fixture suite 39/39 PASS (seven additional methods); py_compile PASS. First test run found a fixture setup defect in the new duplicate test, corrected before the full successful rerun. Actual #1747 run49129859382 artifacts 16684171717 and 16683688366 independently verified, SHA-256 62a147e7570a3b9a565add1409907c0c9215a6047339f91ef4d9220689a297b6 and cf6d7a074566caa5807daf0b43f14a6110cc989ba0e94b1d934ee85256145b10. Checkout f15e9b37d29f455e79b2dee6d50f13db14926a7a; APK 0c46f42bdfc81ee51b8602d6a2d52797a4652ad57c94781a60e89b66c0d13513, 34173062 bytes, 1380 entries, 80 source receipts; two reference hashes verified. Native Godot headless build evidence confirms real three-turn reference, native Back cancellation and unchanged save bytes, two committed moves and cold reset. Six emulator jobs still queued at review; no runtime certification inferred. Exact local code blobs 9c671ffce52b143c114ecc7fe2d39a0b0dc64bab / f0360c7d60ebf39ca0c9bebd4a31051294c3569e. Keep #1747 and #1764 active CI unchanged. Main advanced independently through e6cb76f (M07 documentation only relative to f749383e); no forced merge.

## Native host receipt and checkout binding — 2026-12-13

The build-only CLI now optionally accepts `--checkout FULL_SHA --require-native-receipts`: compare an independently supplied merge checkout with both receipts, demand the pinned Godot 4.3 host logs and their 14 unique success markers, reject script/import/runtime errors, verify archived QA package/target SDK/x86_64 badging and matching reference geometry/first-turn state. Existing callers retain archive-only coverage (explicit not_requested). This is archived evidence validation, not fresh native execution, APK signature verification or emulator certification. Local full suite 44/44 PASS, five new regression methods, py_compile PASS; real #1747 ZIP pair PASS with expected checkout f15e9b37d29f455e79b2dee6d50f13db14926a7a and both previously recorded outer digests. Exact tested blobs 94da8348897d6172c17420f7977fc7e30d892c65 / 2a7c5be637b25e974b8f4a6c4718d32903a2e588.

Independent GitHub source check: exact merge tree 1978 entries, 76 workflow trigger patterns expanded to 80 unique existing tracked files, matches artifact manifest inventory; 19 critical textual files independently fetched and SHA-256 matched (workflow, presets, project, Main scene, BattleSession, SaveCodec, SaveStore, HomeMenu, Main, SavedMatchesMenu, SettingsHomeScreen, StoryChapterMenu, TouchBoard, three native tests, startup, Back action and source manifest). Remaining file-content verification was interrupted by connector call limit; binary fetch refused non-UTF8, so do not claim all 80 byte hashes independently verified. APK inspection found 90 entries with Studio/Review/Inspection names, 527738 compressed bytes; this is an inventory, not confirmed waste. Four largest Medic/Sniper Studio kit/sculpt scripts deserve dependency review before exclusion; do not remove shared runtime art or alter active matrices. No production changes. Keep #1747 and #1764 unchanged until their remaining exact CI outcomes; no physical certification.

## Compiled export resource integrity — 2026-12-13

The exact exported source UnitModels3D.gd blob fe2797bd6c00d1751ab8b9a64431f64644f050cd (same on main 693b5f8) statically preloads MedicStudioSculptReview, MedicStudioKitReview, SniperStudioSculptReview, SniperStudioKitReview and LogisticStudioPackReview. Its build_studio_infantry entrypoint explicitly says it is never selected by tactical build(); pose/restore routes check preview metadata. These are preview call paths, not confirmed active tactical models; nevertheless their static preload dependencies must remain resolvable in the shared module. Do not exclude these scripts until the shared module is cleanly decoupled and both Godot gameplay and Studio tests pass. BastionStudioAdapter also references medical sculpture and logistic art. No resource exclusions were made.

The build CLI adds optional `--require-remaps` to verify the pinned Godot 4.3 compiled layout. Require canonical safe asset paths, strict remap contents, one-to-one nonempty compiled targets, correct script identity, exported scene identity, no orphan .gdc/.scn, compiled Main and seven protected shared infantry dependencies. This is not execution, code-signing or a complete transitive dependency/unused-asset proof. Local full suite 50/50 PASS (0.804 s), six new methods; py_compile PASS. Both authentic #1747 archives passed combined expected checkout, native receipts and remap checks: 580 script remaps, 52 scene remaps, seven protected preload paths. Exact tested blobs 305f1ab6900270a1637d76895094f797c0d842fa / 7b844598b27fb7ae274533fb504ba8c4bee39185. Preserve active Android and EGL runs; no production changes or emulator certification.

## Independent matched EGL archive audit — 2026-12-13

Added standalone `tools/qa/audit_android_egl_archives.py` for the historical matched offline experiment, independent of its active workflow. Bind externally supplied ZIP digests and CRCs, compare all nested APK member hashes, require only classes2.dex/signature differences, bind the exact variant and common reference receipts, replay committed save/checkpoint bytes, all 47 offline boundaries and ordered frame/PID/digest receipts. Report EGL warning and renewal markers only for the original PID in chronological order. This does not validate signature cryptography, disassemble classes, decode pixels, prove latency or causality, or certify a physical device. Historical rejected screenshots have no individual hashes in their trace; their archive digest and CRC are checked. It accepts successful historical offline trials only; a failed trial is not silently treated as a pass.

Authentic run 49129884222: matched ZIP16683773763 sha256 4224f46b7ce149f567f69bb44cc87fc3ab7491a1c965aaa98cbe328f4998924b; patched runtime ZIP16685466711 sha256 d555e671e23c6d194165800c6cbdc5c0841da3ddbd6cf1736c9f4c1c256f1a9d. Both passed local digest/CRC and audit. Control APK b63f231596a36b27e2ebf39a84ca2d195690e87e3c78807e077cf828a8edd25a; patched APK 2622efba85062b50437e7aa5f642c2f1a52961be4e7da238c93f8a281b63bc3d. Each 1320 members; differences only classes2.dex and three signing members; three other DEX identical. Original PID3696, cold PID5986; 10 save receipts, 47 offline boundaries, 10 frame stages/24 attempts (4 rejected), resumed PNG SHA256 252d7ad2ec847fb09b82a106a96acc635475e1b34703be970b3a269ca4309b07. One GLThread EGL_BAD_SURFACE warning followed by one explicit TARVOKA_EGL_QA renewal marker, original PID. Device job151140002955 SUCCESS; control job151140003052 still queued at review. Not causal proof. Local seven synthetic regression methods PASS (0.125s), py_compile PASS, exact tested blobs98dd18a8e7454be34e421cc0ea15ccdbd141f538/c42aacda2ed2c0043ae6882898851f476c98f9cd. CLI: `python tools/qa/audit_android_egl_archives.py MATCHED_ZIP RUNTIME_ZIP --sha256 MATCHED_SHA RUNTIME_SHA --variant patched`. Do not add a second matrix; run the auditor on control only when its real artifact is available. A08 correction #1766 passed the formerly failing HQ V15 step, and #1767 passed clean import and explicit negative test; full native workflows remain pending.

Host CI extension staged separately: adds only both new EGL archive Python paths and one isolated host test step to the existing diagnostic workflow; no new jobs, dependencies, network access or emulator matrix. YAML parsed locally, read-only permission and five exact trigger paths checked, all exact shell commands executed successfully (50/50 lifecycle + 7/7 EGL fixtures, compilation and both CLI help checks). Tested workflow blob fc0be0f356e94436842dec77da96a3668b83b5aa. Remote Actions on this staged revision not yet run. Full combined local discovery 57/57 PASS in 0.856s. Keep #1764 parent and device candidates unchanged.

Latest verified CI: #1766 rules49132442752 and full production A0849132442824 SUCCESS; actual Pages49132442831 logs confirm PASS A08 PRODUCTION DEFAULT, 27 VARIANTS AND LIVE CATALOG and exact renders, then unrelated three M07 status/overview/selector revision-label failures. Main already has coordinated M07 test fix b24f8d92; don't duplicate. #1767 camps49132752064 (including explicit negative adapter test) and winter49132752109 SUCCESS. #1764 G1149131716654 SUCCESS. Remaining exact checks and control runtime pending. No main merge or production EGL patch yet.

## Independent visual and action replay of EGL archives — 2026-12-13

The archive auditor adds opt-in `--verify-visual` and a separate visual module, mirroring the exact historical fixed-map predicates from 295a8b6 (active-battle script blob08ef726ad441477ef23e1107edb25484c1c03f26, frame inspection blob3e7b1245e53b984a9c29e43a341c881874c8a9cb and menu transition blob4ed9a977ffd08c7669398e9b59e4325a1327eaf4). Re-decode PNGs, recalculate sampled content/edge statistics, training map/HUD markers, screen transitions and command HUD non-overlap, compare recorded metrics, and independently verify rejected images fail the same predicates. Check eight archived touch coordinates/PIDs (including compact HUD override), 16 before/after PNG formats/viewports, launcher, two activity snapshots and two crash/ANR logs; not fresh input, continuous focus, OCR, render quality or hardware certification.

Authentic matched and patched ZIPs from 49129884222 pass combined SHA/CRC, receipt and visual replay: 20 accepted frames exactly match recalculated metrics, all four rejected fail visual predicates, four HUD regions clear, resumed delta 0.0, eight touch receipts and 16 associated PNGs, two activity snapshots and two event logs, no recorded fatal/script-error markers. Six synthetic visual regression methods and combined 63/63 local tests PASS (10.661s), py_compile and CLI help PASS; YAML structure checked, one host job and seven exact paths. Local Pillow 12.3.0 (getdata deprecation warnings only); CI explicitly pins producer version 11.3.0, not executed locally. Optional base archive audit remains dependency-free. Exact tested code blobs daf24a8bd29a3cfc22decf0e78d622e3aff4c816 / 790a90cb1c3c9835d674675b09b8f92cede9f75f / eb258337116f9568292c9ca04951d4fe691b46e4; workflow bc1b60d5da2e590f6b042ed19dcb9fda78bdeb1c. No new emulator or engine patch. Control runtime and main Android matrix pending; do not infer causal superiority. Keep exact active PR candidates unchanged.
