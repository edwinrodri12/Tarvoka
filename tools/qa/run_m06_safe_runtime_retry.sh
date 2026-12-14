#!/usr/bin/env bash
# One invocation from android-emulator-runner: its multiline script input
# runs each line in a separate shell. Keep variables and pipefail here.
set -euo pipefail
[[ $# -eq 4 ]] || { echo 'usage: runtime.sh EVIDENCE PAYLOAD HARNESS_QA tactical|menu' >&2; exit 2; }
d=$1
p=$2
h=$3
scope=$4
case "$scope" in
    tactical) apk_sha=7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643; extra=() ;;
    menu) apk_sha=3b4449c171d69aecaa971478e3547a10ae575b13b1dd2e6c14bc870ac0120ca5; extra=(--safe-menu-proof) ;;
    *) echo 'invalid runtime scope' >&2; exit 2 ;;
esac
for dir in "$d" "$p" "$h"; do
    [[ "$dir" = /* && -d "$dir" ]] || { echo "missing absolute runtime directory: $dir" >&2; exit 2; }
done
[[ ! -e "$d/android" ]] || { echo 'refusing to reuse prior runtime evidence' >&2; exit 2; }
mkdir -p "$d/device"
# Authenticate the exact APK and pending reference before invoking adb.
printf '%s  %s\n' "$apk_sha" "$p/TARVOKA-playable-emulator-qa.apk" bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2 "$p/pending-reference.json" | sha256sum -c -
[[ -f "$h/android_pending_order_trial.py" ]]
printf '%s\n' "$scope" > "$d/runtime-scope.txt"
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee "$d/device/sdk.txt" | grep -Fx 36
adb shell settings get secure navigation_mode | tr -d '\r' | tee "$d/device/navigation-mode.txt" | grep -Fx 2
adb shell getprop ro.product.cpu.abilist | tr -d '\r' > "$d/device/abi.txt"
grep -Eq '(^|,)x86_64(,|$)' "$d/device/abi.txt"
adb shell getconf PAGE_SIZE | tr -d '\r' > "$d/device/page-size.txt"
grep -Fx 4096 "$d/device/page-size.txt"
# These are the original arguments and original pinned harness. No weakened gate.
python3 "$h/android_pending_order_trial.py" "$p/TARVOKA-playable-emulator-qa.apk" "$p/pending-reference.json" "$d/android" --cancel-with-edge --expected-sdk 36 --safe-layout-proof "${extra[@]}"
