#!/usr/bin/env bash
# Disposable emulator only; no input until authenticated package admission.
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1
[[ $# == 3 ]] || { echo 'usage: collect|replay EVIDENCE_DIRECTORY LEGACY_CHECKOUT' >&2; exit 2; }
mode="$1"
trial="${TRIAL:?Missing trial}"
case "$trial" in active|pending) ;; *) exit 2 ;; esac
d="$(realpath "$2")"
legacy="$(realpath "$3")"
h="$(cd "$(dirname "$0")" && pwd)"
run="$(cat "$d/build-run.txt")"
head="$(cat "$d/build-head.txt")"
[[ "$run" =~ ^[1-9][0-9]*$ && "$head" =~ ^[0-9a-f]{40}$ ]]
args=("$mode" "$trial" --run "$d/run.json" --jobs "$d/jobs.json" --artifacts "$d/artifacts.json" --archive "$d/lab.zip" --expected-admission "$d/input-admission.json" --build-run "$run" --build-head "$head" --legacy-root "$legacy" --out "$d/android")
case "$mode" in
  collect)
    mkdir -p "$d/device"
    trap 'code=$?; printf "%s\n" "$code" > "$d/device/driver-exit.txt"; if ((code != 0)); then adb logcat -d -t 500 > "$d/device/failure-logcat.txt" 2>&1 || true; fi' EXIT
    adb get-state | tr -d '\r' | tee "$d/device/adb-state.txt" | grep -Fx device
    adb shell getprop sys.boot_completed | tr -d '\r' | tee "$d/device/boot.txt" | grep -Fx 1
    python3 "$h/run_integrated_api36_runtime.py" "${args[@]}" 2>&1 | tee "$d/device/calibration.log"
    cmp "$d/input-admission.json" "$d/android/admission.json"
    ;;
  replay)
    cmp "$d/input-admission.json" "$d/android/admission.json"
    python3 "$h/run_integrated_api36_runtime.py" "${args[@]}" | tee "$d/replay.json"
    ;;
  *) exit 2 ;;
esac
