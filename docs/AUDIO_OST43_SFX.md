# OST43 + native SFX — combined candidate
Source SFX exact head f8cc09b16c728da69549e4604cd7fe7950d46b2a; OST exact head bbc7968d76f4cc09711f6321754f3b2f7ab5ba64. Independent branch; not main.
- Preserve all SFX bank/animation code and audio files.
- OST director, catalog, scene bridge, campaign router, legacy WAV fallback copied from OST branch; native board suppresses duplicate placeholder attack/move.
- Master slider scales existing SFX and ambience buses without changing global Godot Master or rewriting SFX preferences; music slider independent. SFX settings remain authoritative for effects and ambience.
- Four sliders in existing scrollable Sound panel. Detached previews do not start soundtrack.
- Native fixtures are temporary and never committed. Full-master hash gate separate. Do not claim commercial playback before actual masters are published and tested.
- Commander power calls remain an audio API pending confirmed gameplay events. No fabricated mechanics. Android physical QA pending.
- Reconcile current main and release QA after this candidate passes.

## Release gate and exact offline handoff
- Offline verified Git bundle: TARVOKA_OST43_MASTERS.bundle, root commit d979258d9f74382c45f425967230e8751dfae4bd, SHA256 0b5f49f6d2f5ede6c9d90d59b9ccf1ff6083103b695de7deb4cd5ee7d75bb7f6. Contains 43 exact original OGGs (78,513,394 bytes), manifest and original composition sources. Local fetch and cherry-pick tested in clean scratch repository. Not yet published.
- After obtaining the bundle, on a clean checkout of this isolated branch, fetch the bundle and cherry-pick its root commit (no force push); verify master hashes before push. No change to main. GitHub network DNS is unavailable in local audio runtime.
- tools/music/verify_ost43.py verifies all exact SHA256s, format, count and gain metadata. Local missing and modified asset rejection verified. APK remap audit tested against synthetic ZIP, not yet a real APK. Android debug workflow now rejects missing masters and checks exact imported resource bytes.
- Uniform fixed 8 dB headroom after -18 LUFS normalization replaces variable clamp; no re-encoding. Chapter 13 and 29 get air-defense and deadline music respectively; existing credits screen plays credits theme. Intro still needs actual cinematic scene and power needs actual gameplay events.
- Full master native gate requires the exact 43 OGGs; failure due missing masters is expected until transfer. No fixture can pass the hash gate. Verify CI on exact new SHA before merge.

## Main reconciliation candidate
Main snapshot 53394c7464cac771be9ca3c0d4c7c4fe05e6025c; combined audio parent df55a9fdb70318da996dd04290e30224982d0888; common ancestor 30b281e6d0069adcd54ec9e3dc5df831d3518bb2. Seven simultaneous file edits reconciled: Android workflow and Battle3DMapView/BattleTerrain3D non-overlapping line edits, export exclude list union, Pages independent M08/SFX checks preserved, BastionStudioAdapter SFX cancel before new role handling, A08 production test keeps stricter current-main dynamic load. Main not modified. Exact master transfer and native/Android QA still mandatory. Branch audio/ost43-main-candidate-20261214.
Final mixer refinement: native effects slider also controls legacy UI/turn cues in live Main/campaign without changing standalone compatibility preferences. Strategy-room music assigned to actual skirmish planning screen; map music remains chapter/save selector. QA asserts independent ambience and music, native+legacy effects mute, uniform catalog gain. No gameplay powers invented.

Native QA evidence: run 49456612164 passed OST43, Audio V1, Campaign V2, 67-cue SFX bank and live battle assertions, but failed due dummy-renderer null mesh errors during 3D teardown. Restore the original suite's Xvfb/OpenGL compatibility rendering instead of suppressing errors. Run 49457075718 passed OST43 and exposed old -9 dB assertion; fixed to catalog gain in 9cef8b7. Latest candidate must pass independently.

## Verified baseline and outcome routing
Run 49457874671 on 07a06eca passed all seven suites with temporary OGG fixtures and real GL compatibility renderer for 3D. This follow-up recognizes both campaign status vocabularies (completed/failed and won/lost); plays credits after final chapter victory fanfare only; keeps failure/retry and nonterminal routes separate; commits logical context only after stream load; restores playback on fallback. Production scene adapter tests inject public status fixtures, restore them synchronously and do not claim gameplay completion. No gameplay rules changed. Master assets still offline.

## Dynamic public deadline
Common operations 30–48 expose their actual already-displayed remaining round count; one or two rounds remaining triggers Cuenta regresiva, no hidden board information or changes to mission logic. Chapters 49/50 retain their authored climax. Critical track and power nesting restore base playback position and deduplicate observer ticks. Tests cover chapter 31 actual screen status fixtures, retries, power precedence and final epilogue. Pending native verification for this commit.

## Verified transfer procedure
Run 49458343523 for ae7a395e passed all seven native suites (fixtures; outcome vocabulary and epilogue regression verified). New installer tools/music/install_ost43_bundle.py checks the exact bundle SHA256/root, permits only the isolated audio branch, checks clean index, rejects conflicting asset paths, imports 43 OGGs and 94 source files plus manifest, verifies every original with verify_ost43.py, creates one commit, and optionally does an ordinary single-branch push only to official origin. Local dry-run, installation (138 files), second installation (0 new paths), conflict rejection and wrong-branch rejection passed. Remote push is not tested due unavailable network in the audio runtime. Use a clean authenticated checkout and the exact downloaded bundle: python tools/music/install_ost43_bundle.py /path/to/TARVOKA_OST43_MASTERS.bundle --publish. Do not merge or regenerate substitutes. Full-master and Android gates must pass afterwards.

## Original playback-gain audit
Re-measured all 43 exact original OGGs locally using FFmpeg EBU R128 true-peak at the actual catalog gain (target -18 LUFS minus fixed 8 dB headroom). Max deviation 0.1 LUFS from -26 LUFS; highest true peak -10.9 dBTP; all pass. This measures the individual music streams before user sliders and SFX, not a perceptual review or a physical Android recording. The exact tested audit script is added to both full-master and Android packaging gates, which reject placeholders. Prior installer SHA verified equal to local tested script (Git blob cb59ec1693049221e34428e34d9d7dd1d62951a1).

## Leak regression gate
Run 49458917141 passed every assertion including new deadline routes, but emitted an ObjectDB teardown warning in OST43. Do not count that run as leak-free. Follow-up applies the already-proven native SFX child tree_exiting.stop lifecycle to all music/legacy voices, tests teardown with live playback, allows the mixer one normal callback, and treats object/resource leak warnings as failures (verbose OST43 log). Verify on new commit; no error suppression.

## Optional narrative prologue
Added a real, optional four-panel animated Meridian introduction to the existing story selector. Uses approved official faction crests, established spoiler-free narrative, native controls, scrollable text and manual navigation/skip. Does not start or change missions, save data or battle state. Main audio bridge routes the intro only when the prologue is visible; closing restores map music, leaving story restores home. This is lightweight in-engine presentation, not a rendered movie. The scene is not art-approved or Android-verified yet. New tests exercise actual opening/navigation/closing, no battle mutation, and music stream identity. Commander power events remain a separate gameplay dependency.
