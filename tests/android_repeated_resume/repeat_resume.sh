#!/usr/bin/env bash
set -euo pipefail
# Run the exact, previously exercised setup and launch function, without its
# original single-resume execution tail. Never use this on a physical device.
HARNESS="$(cd ../harness && pwd)"
export PYTHONPATH="$HARNESS/tests/android_repeated_resume:$PWD/tools/qa"
test "$(git hash-object tools/qa/android_playable_smoke.sh)" = f9e2b636ce01bfce69d62c3fc450ed2a6558f1f1
python3 - <<'PY'
from pathlib import Path
source = Path("tools/qa/android_playable_smoke.sh").read_text()
anchor = "\nlaunch launch\n"
assert source.count(anchor) == 1
Path("/tmp/tarvoka-repeat-host-prefix.sh").write_text(source.split(anchor)[0] + "\n")
PY
source /tmp/tarvoka-repeat-host-prefix.sh
ROOT="$OUT"
launch launch
ORIGINAL_PID="$(cat "$ROOT/launch-pid.txt")"
for cycle in 01 02 03; do
  OUT="$ROOT/cycle-$cycle"
  mkdir -p "$OUT"
  adb shell input keyevent KEYCODE_HOME
  sleep 2
  adb shell dumpsys activity activities > "$OUT/background-activities.txt"
  grep -E 'mResumedActivity|topResumedActivity|ResumedActivity:' "$OUT/background-activities.txt" > "$OUT/background-resumed.txt"
  if grep -F "$PKG/" "$OUT/background-resumed.txt"; then
    echo 'Home key did not move game to background' >&2
    exit 1
  fi
  [[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$ORIGINAL_PID" ]]
  launch resume
  cmp "$ROOT/launch-pid.txt" "$OUT/resume-pid.txt"
  transition="$HARNESS/tests/android_repeated_resume/check_android_menu_transition.py"
  python3 "$transition" "$OUT" "$ROOT/launch.png" home "$PKG" "$ORIGINAL_PID"
  # Pinned screenshot geometry: 2280x1080, AJUSTES at (456,750).
  # Do not click any preference toggle. Back is the upper-right button.
  adb shell input tap 456 750
  python3 "$transition" "$OUT" "$ROOT/launch.png" settings "$PKG" "$ORIGINAL_PID"
  adb shell input tap 2160 60
  python3 "$transition" "$OUT" "$ROOT/launch.png" return "$PKG" "$ORIGINAL_PID"
  foreground navigation
  cmp "$ROOT/launch-pid.txt" "$OUT/navigation-pid.txt"
  adb shell dumpsys window displays > "$OUT/navigation-displays.txt"
  grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/navigation-displays.txt" | grep -F "$PKG/"
  adb logcat -d --pid="$ORIGINAL_PID" -v brief > "$OUT/navigation-process-logcat.txt"
  if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script|SceneShaderGLES3: Program linking failed|shader failed to compile' "$OUT/navigation-process-logcat.txt"; then
    echo "Runtime error after navigation in cycle $cycle" >&2
    exit 1
  fi
  printf '%s\n' "PASS repeated resume and visual navigation cycle $cycle"
done
OUT="$ROOT"
adb shell am force-stop "$PKG"
test -z "$(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' || true)"
launch relaunch
if cmp -s "$ROOT/launch-pid.txt" "$ROOT/relaunch-pid.txt"; then
  echo 'Expected independent cold relaunch' >&2
  exit 1
fi
adb logcat -d -b events -v brief > "$ROOT/events.txt"
if grep -E 'am_crash|am_anr' "$ROOT/events.txt" | grep -F "$PKG"; then
  echo 'Android reported crash or ANR for QA package' >&2
  exit 1
fi
printf '%s\n' 'PASS Android repeated lifecycle: three same-process resumes and visual menu transitions; inspect settings captures; not physical certification'
