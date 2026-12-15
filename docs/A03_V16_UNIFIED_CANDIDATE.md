# A03 V1.6 unified release candidate

Merge parents: Pages assembly 9f5eef4e7b73fa3a18c26cfd5c0e826eb3a67976 and atlas optimization 14598663e7d11e2794b12e10caae75935290a096. Both share 766b87eb12fe8aaa85abe81434e55cd9e9526702 and modify disjoint files. This branch contains both exact changes, including inspection controls, Android boundary, Pages overlay and optimized normal atlas. No deployment and no automatic new workflow, to avoid adding another runner backlog. The manual full-native workflow adds an exact fourteen-suite receipt after concurrent regressions; the existing primary receipt is intentionally unchanged for compatibility.

Existing runs 49457645270, 49458171812, 49458171683, 49459826717 and 49460686866 remained queued at last inspection. None is evidence for the merged SHA. Resume by obtaining their native/runtime evidence, then run the combined candidate's manual workflow on this branch and inspect actual frames, browser and APK results. Artistic approval and main integration remain blocked. No user action required for ordinary work.

## Full native evidence gate hardening

The unified verifier now requires the complete primary source inventory, actual PNG dimensions and format, decoded RGBA digest, color diversity, faction/pose distinctions and exact restoration, all fourteen suite outcomes, strict primary pass markers and no runtime errors. It records hashes of all PNGs, logs and source files. Local tests: 14/14 synthetic cases (one positive, thirteen rejection cases); the published Git blobs match the locally tested bytes. The manual workflow runs the tests with system Python/Pillow before Godot import. No native or art approval claimed.

## Exact candidate orchestration

The unified workflow is now triggered only by its own workflow-file changes on the release-candidate branch (or manual dispatch). After native success, it invokes the existing reusable browser and Android workflows on the same commit, then checks all three artifact identities, compares seven A03 source hashes across native/Web/APK receipts, and independently hashes the signed APK artifact. No secrets are inherited, no main update or Pages deployment is triggered. Older queued runs remain untouched. Android job success means export/packaging checks, not device runtime. Artistic approval remains false.

## User-authorized development closure — 2026-12-15

The owner explicitly requested incorporation and closure rather than waiting for queued native jobs. Integrate the exact production art, playback, tactical bridges, shared factory, Android boundary, Pages overlay and tests from candidate `2166667f7f7e3394bcf170c4076c276ed40395e0` into main, retaining the nine branch-only experimental workflows on their original branches. The shared Android workflow retains its original PR/manual triggers and A03 package verification. Main's existing Pages publication workflow includes A03 and still requires its actual WebGL gate before deployment. No claim of native execution, art approval based on Godot images, Android device runtime, or successful public deployment is made. The six existing runs remain available, including the unified candidate run 49465169377. Follow-up defects, if any, are ordinary post-integration QA; do not reopen development merely because a runner is unavailable.
