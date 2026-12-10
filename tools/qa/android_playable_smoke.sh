#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.playableqa
APK=build/TARVOKA-playable-emulator-qa.apk
OUT=artifacts/android_playable
mkdir -p "$OUT"
collect() {
  adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true
  adb shell dumpsys activity activities > "$OUT/final-activities.txt" 2>/dev/null || true
}
trap collect EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device-abis.txt"
grep -F x86_64 "$OUT/device-abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device-sdk.txt"
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then
  echo 'Refusing a previously installed isolated QA package' >&2
  exit 1
fi
adb install --no-incremental --no-streaming "$APK" | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PKG" > "$OUT/launcher.txt"
COMPONENT=$(tail -n 1 "$OUT/launcher.txt" | tr -d '\r')
case "$COMPONENT" in "$PKG/"*) ;; *) echo 'Launcher resolution failed' >&2; exit 1;; esac
adb logcat -c
foreground() {
  local stage="$1" pid
  adb shell dumpsys activity activities > "$OUT/$stage-activities.txt"
  grep -E 'mResumedActivity|topResumedActivity|ResumedActivity:' "$OUT/$stage-activities.txt" | grep -F "$PKG/"
  pid=$(adb shell pidof "$PKG" | tr -d '\r')
  [[ "$pid" =~ ^[0-9]+$ ]]
  printf '%s\n' "$pid" > "$OUT/$stage-pid.txt"
}
launch() {
  local stage="$1"
  adb shell am start -W -n "$COMPONENT" | tee "$OUT/$stage-start.txt"
  grep -E '^Status: ok' "$OUT/$stage-start.txt"
  # Allow the real Main scene, not a test scene, to initialize.
  sleep 12
  foreground "$stage"
  adb exec-out screencap -p > "$OUT/$stage.png"
  test -s "$OUT/$stage.png"
  sleep 4
  [[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$(cat "$OUT/$stage-pid.txt")" ]]
  adb logcat -d --pid="$(cat "$OUT/$stage-pid.txt")" -v brief > "$OUT/$stage-process-logcat.txt"
  if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script|SceneShaderGLES3: Program linking failed|shader failed to compile' "$OUT/$stage-process-logcat.txt"; then
    echo "Runtime error in $stage" >&2
    return 1
  fi
}
launch launch
# Background/resume the same process, without reinstalling.
adb shell input keyevent KEYCODE_HOME
sleep 2
adb shell dumpsys activity activities > "$OUT/background-activities.txt"
grep -E 'mResumedActivity|topResumedActivity|ResumedActivity:' "$OUT/background-activities.txt" > "$OUT/background-resumed.txt"
if grep -F "$PKG/" "$OUT/background-resumed.txt"; then
  echo 'Home key did not move game to background' >&2
  exit 1
fi
[[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$(cat "$OUT/launch-pid.txt")" ]]
launch resume
cmp "$OUT/launch-pid.txt" "$OUT/resume-pid.txt"
adb shell am force-stop "$PKG"
test -z "$(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' || true)"
launch relaunch
if cmp -s "$OUT/launch-pid.txt" "$OUT/relaunch-pid.txt"; then
  echo 'Expected independent cold relaunch' >&2
  exit 1
fi
adb logcat -d -b events -v brief > "$OUT/events.txt"
if grep -E 'am_crash|am_anr' "$OUT/events.txt" | grep -F "$PKG"; then
  echo 'Android reported crash or ANR for QA package' >&2
  exit 1
fi
python3 tools/qa/check_android_playable_frames.py "$OUT"
printf '%s\n' 'PASS Android playable lifecycle: real Main startup, foreground resume and cold relaunch; not physical device or gameplay certification'
