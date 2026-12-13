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

Six isolated helper tests passed locally. The updated full trial/audit fixtures are staged for subsequent execution; they do not certify Android. Do not run the variant against an older APK without the native Back route, or weaken evidence to make a failing trial pass. Integrate after review of #1747 and concurrent pending-order work; do not overwrite it.
