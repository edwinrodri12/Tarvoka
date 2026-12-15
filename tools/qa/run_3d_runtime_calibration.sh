#!/usr/bin/env bash
# Single process for emulator-runner; no changes to Android navigation policy.
set -euo pipefail
# Import the pinned worktree read-only; replay must see the same clean checkout.
export PYTHONDONTWRITEBYTECODE=1
if [[ $# != 3 ]]; then
    echo "usage: $0 collect|replay EVIDENCE_DIRECTORY LEGACY_CHECKOUT" >&2
    exit 2
fi
mode="$1"
trial="${TARVOKA_TRIAL:-pending}"
case "$trial" in
    pending|active) ;;
    *) echo "Unknown calibration trial: $trial" >&2; exit 2 ;;
esac
protocol="${TARVOKA_SURFACE_PROTOCOL:-legacy}"
case "$protocol" in
    legacy) surface_args=() ;;
    MEASURED_3D_V1) surface_args=(--measured-surfaces) ;;
    *) echo "Unknown surface protocol: $protocol" >&2; exit 2 ;;
esac
d="$(realpath "$2")"
legacy="$(realpath "$3")"
h="$(cd "$(dirname "$0")" && pwd)"
mapfile -t identity < <(python3 - "$d/runtime-input.json" "$h" "$protocol" <<'PY'
import re,sys
from pathlib import Path
sys.path.insert(0,sys.argv[2])
import android_3d_measured_protocol as protocol
r=protocol.surface.unique_json(Path(sys.argv[1]).read_bytes())
# Reject source/protocol mismatch before even probing ADB. The collector
# independently authenticates the APK; this preflight is not admission.
protocol.require_mode(r,sys.argv[3]==protocol.MODE)
for key,pattern in [('archive_sha256',r'[0-9a-f]{64}'),('archive_size',r'[1-9][0-9]*'),('build_harness',r'[0-9a-f]{40}')]:
    value=str(r[key])
    if not re.fullmatch(pattern,value):raise SystemExit('Invalid runtime identity '+key)
    print(value)
PY
)
test "${#identity[@]}" -eq 3
args=("$d/build.zip" --archive-sha256 "${identity[0]}" --archive-size "${identity[1]}" --build-harness "${identity[2]}" --legacy-root "$legacy" "${surface_args[@]}")
case "$mode" in
    collect)
        mkdir -p "$d/device"
        trap 'code=$?; printf "%s\n" "$code" > "$d/device/driver-exit.txt"; if ((code != 0)); then adb logcat -d -t 500 > "$d/device/failure-logcat.txt" 2>&1 || true; fi' EXIT
        adb get-state | tr -d '\r' | tee "$d/device/adb-state.txt" | grep -Fx device
        adb shell getprop sys.boot_completed | tr -d '\r' | tee "$d/device/boot.txt" | grep -Fx 1
        if [[ "$trial" == active ]]; then
            python3 "$h/collect_android_3d_active.py" collect "${args[@]}" --native-archive "$d/native.zip" --out "$d/android" 2>&1 | tee "$d/device/calibration.log"
        else
            python3 "$h/collect_android_3d_calibration.py" "${args[@]}" --out "$d/android" 2>&1 | tee "$d/device/calibration.log"
        fi
        ;;
    replay)
        if [[ "$trial" == active ]]; then
            python3 "$h/collect_android_3d_active.py" replay "${args[@]}" --native-archive "$d/native.zip" --out "$d/android" | tee "$d/calibration-replay.json"
        else
            python3 "$h/audit_3d_runtime_calibration.py" "${args[@]}" --root "$d/android" | tee "$d/calibration-replay.json"
        fi
        ;;
    *) echo "Unknown calibration mode: $mode" >&2; exit 2 ;;
esac
