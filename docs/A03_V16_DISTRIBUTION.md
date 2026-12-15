# A03 V1.6 — distribution preparation

Baseline: ee188be8c709827b62ab2ade1500ede453459daf.
The art/native review branch remains untouched. This separate candidate adds
an Android-only inspection-controller exclusion, an APK resource gate, Web
compiled package identity, manifest and navigation entry, and isolated package
CI. All 14 synthetic Python tests passed locally, including missing/corrupt
gameplay modules and leaked inspection scripts; the Web delegation test uses
a mock parser. The existing PCK parser is reused in real CI and its allowlist
is extended with the A03 art and playback scripts.

The Android gate runs alongside the existing playable and build-identity audits.
The isolated Web export uses the shared Studio scene and does not deploy Pages.
Neither package verification nor synthetic tests prove device/browser runtime,
visual quality, or publication. The existing 14 native suites are still queued.
Do not merge until exact-revision native validation, actual browser and Android
checks, art inspection and current-main reconciliation are complete.
