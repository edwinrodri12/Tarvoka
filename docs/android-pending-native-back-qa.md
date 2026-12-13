# Staged native Back cancellation trial

The existing pending-order trial certifies the on-screen cancel action. This optional variant replaces only cancel_a with a real Android KEYCODE_BACK, preserving the selected unit, the subsequent restaging and confirmation, same-PID resume, cold discard and both legal moves. It does not modify production code or the currently running #1747 CI.

Once the exact Back-enabled APK and matching pending reference have been built, run on a fresh disposable API 33 x86_64 emulator (never on a player's device):

    python3 tools/qa/android_pending_order_trial.py APK REFERENCE OUT --cancel-with-back
    python3 tools/qa/audit_android_pending_order.py APK REFERENCE OUT --cancel-with-back

Run the default trial separately in a fresh emulator without the flag; legacy receipt schema 4 and 14 taps remain supported. The explicit native variant requires schema 5, 13 taps and one Back event, with no physical coordinates for the key. The receipt is written only after dispatch and post-action focus checks. The audit must be given the same explicit flag, so a legacy receipt cannot satisfy a native Back request. Same-PID focus, action captures and all 15 state checkpoints remain required.

Host-only regression commands:

    python3 tools/qa/test_android_pending_back_action.py
    python3 tools/qa/test_android_pending_order_host.py
    python3 tools/qa/test_android_pending_order_audit.py

Local tests: six isolated action-helper tests, all 17 pending-order host tests and all 17 archive audit fixtures passed. The trial, audit and their changed test files were reconstructed byte-for-byte from the GitHub blobs. The local dependency slice included the actual used battle functions, exact focus/startup helpers, image inspector and transition detector; unused active-battle NetworkProof was explicitly stubbed. This is a host-only test, not full active-battle regression or Android execution. Do not run the variant against an older APK without the native Back route, or weaken evidence to make a failing trial pass. Integrate after review of #1747 and concurrent pending-order work; do not overwrite it.

## Build and real archived compatibility evidence

PR #1747 run 49086442278 build-once job 150992854692 SUCCESS. Its Godot headless run emitted the native Back receipt: one deferred navigation, cancel-only modals, unchanged battle and save bytes. The resulting shared APK archive 16665965159 SHA-256 63dc1a5daa69ce684841b2cc5cb39367ec029657ecef8d23c5c42ab49be6e7f1 and build evidence 16665213455 SHA-256 6d47699210ba43d78029a37b32d8913fdbf0ecf31fc6ed3b5b8426457cdfdbae passed external digest and ZIP CRC verification. APK 33,987,134 bytes, 1320 inner entries CRC OK, SHA-256 947c9a99badd2107a800d00d783d8cd68aa966a8e23591fba9e6d017b3a7071d, merge checkout a219b10afd8dd7d3f12314e62df48901dbfe3fd6. The two source manifests match and contain 78 entries. Pending reference SHA-256 a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6 matches historical #1741 byte-for-byte.

The updated auditor independently replayed actual historical #1741 artifact 16661646814, SHA-256 d0baa080320f92f2edfab387393a4bd4ebd2ac1372d9f64d751d639cdd20a567 (217 entries CRC OK), using its exact historical APK c5d868feb0292c7bca5cd3fd1c8ba993784c3bc9af5ead8bc1dd1aedb9bd665d. Legacy audit PASS: 14 touches, 15 checkpoints, 12 stages, 30 frame attempts, 70 focus samples, PID5010 to 7719. No historical native Back evidence is inferred.

## Staged CI matrix

The pending-orders job now defines touch and native-back variants, each with a fresh emulator and the single shared APK/reference from build-once. Touch keeps its original artifact name and audit report. The native branch publishes playable-pending-native-back-evidence and must pass a separate audit with --cancel-with-back after checking the same five provenance receipts. The source manifest includes both new Python files and the preflight invokes the new helper tests. Expected declared source count is 80 with the current five tracked helpers. This workflow is staged only; it has not run. Do not start another full matrix until #1747 is reviewed and coordinated. No production code changed in this extension.
