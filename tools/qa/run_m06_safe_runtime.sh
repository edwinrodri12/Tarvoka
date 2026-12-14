#!/usr/bin/env bash
# The emulator action executes each input line in its own shell. This file
# is deliberately invoked once; never inline shell assignments into that input.
set -euo pipefail
: "$RUNNER_TEMP" "$TARVOKA_QA_EXPECTED_SDK" "$TARVOKA_MENU_PROOF"
d="$RUNNER_TEMP/m06-safe-runtime"
p="$RUNNER_TEMP/m06-safe-apk"
h="$RUNNER_TEMP/certified-harness/tools/qa"
test "$TARVOKA_QA_EXPECTED_SDK" = 36
test -d "$d/device"
test -f "$p/TARVOKA-playable-emulator-qa.apk"
test -f "$p/pending-reference.json"
test -f "$h/android_pending_order_trial.py"
args=(--cancel-with-edge --expected-sdk 36 --safe-layout-proof)
case "$TARVOKA_MENU_PROOF" in
  true) args+=(--safe-menu-proof) ;;
  false) ;;
  *) echo "Invalid menu proof option" >&2; exit 2 ;;
esac
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee "$d/device/sdk.txt" | grep -Fx 36
adb shell settings get secure navigation_mode | tr -d '\r' | tee "$d/device/navigation-mode.txt" | grep -Fx 2
adb shell getprop ro.product.cpu.abilist > "$d/device/abi.txt"
grep -Eq '(^|,)x86_64(,|$)' "$d/device/abi.txt"
adb shell getconf PAGE_SIZE | tr -d '\r' > "$d/device/page-size.txt"
grep -Fx 4096 "$d/device/page-size.txt"
python3 "$h/android_pending_order_trial.py" "$p/TARVOKA-playable-emulator-qa.apk" "$p/pending-reference.json" "$d/android" "${args[@]}"
