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
