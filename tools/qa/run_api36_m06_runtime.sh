#!/usr/bin/env bash
# One explicit Bash process: emulator-runner executes each script line in
# an independent /bin/sh, so assignments on preceding lines do not persist.
set -euo pipefail
if [[ $# -ne 4 ]]; then
    echo "usage: $0 APK_DIRECTORY HARNESS_DIRECTORY EVIDENCE_DIRECTORY hud|menu" >&2
    exit 2
fi
p="$(realpath "$1")"
h="$(realpath "$2")"
mkdir -p "$3"
d="$(realpath "$3")"
mode="$4"
case "$mode" in
    hud) extra=() ;;
    menu) extra=(--safe-menu-proof) ;;
    *) echo "Unknown runtime mode: $mode" >&2; exit 2 ;;
esac
mkdir -p "$d/device"
trap 'code=$?; printf "%s\n" "$code" > "$d/device/driver-exit.txt"; if ((code != 0)); then adb logcat -d -t 500 > "$d/device/failure-logcat.txt" 2>&1 || true; fi' EXIT
test -f "$p/TARVOKA-playable-emulator-qa.apk"
test -f "$p/pending-reference.json"
test -f "$h/android_pending_order_trial.py"
adb get-state | tr -d '\r' | tee "$d/device/adb-state.txt" | grep -Fx device
adb shell getprop sys.boot_completed | tr -d '\r' | tee "$d/device/boot.txt" | grep -Fx 1
adb shell getprop ro.build.version.sdk | tr -d '\r' | tee "$d/device/sdk.txt" | grep -Fx 36
adb shell settings get secure navigation_mode | tr -d '\r' | tee "$d/device/navigation-mode.txt" | grep -Fx 2
adb shell getprop ro.product.cpu.abilist | tr -d '\r' | tee "$d/device/abi.txt" | grep -E '(^|,)x86_64(,|$)'
adb shell getconf PAGE_SIZE | tr -d '\r' | tee "$d/device/page-size.txt" | grep -Fx 4096
printf '%s\n' "$mode" > "$d/device/trial-mode.txt"
python3 "$h/android_pending_order_trial.py" "$p/TARVOKA-playable-emulator-qa.apk" "$p/pending-reference.json" "$d/android" --cancel-with-edge --expected-sdk 36 --safe-layout-proof "${extra[@]}" 2>&1 | tee "$d/device/trial.log"
