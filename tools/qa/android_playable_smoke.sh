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
# Network changes below are permitted only in this disposable CI emulator.
adb shell getprop ro.kernel.qemu > "$OUT/device-qemu.txt"
adb shell getprop ro.boot.qemu >> "$OUT/device-qemu.txt"
grep -Eq '^1[[:space:]]*$' "$OUT/device-qemu.txt"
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
# Android CTS disables this first-use system overlay for window tests.
# https://android.googlesource.com/platform/cts.git/+/0c55e5e18e604b0b890dc73e2d63a0cd6f2b1159/tests/inputmethod/util/src/android/view/inputmethod/cts/util/DisableImmersiveModeConfirmationRule.java
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings get secure immersive_mode_confirmations > "$OUT/immersive-confirmation.txt"
grep -Eq '^confirmed[[:space:]]*$' "$OUT/immersive-confirmation.txt"
# Android ConnectivityService exposes explicit airplane-mode and default
# network evidence. Do not infer offline operation merely from a failed ping.
# Reference: https://android.googlesource.com/platform/packages/modules/Connectivity/+/a88b07db09/service/src/com/android/server/ConnectivityService.java
offline_snapshot() {
  local stage="$1"
  adb shell cmd connectivity airplane-mode > "$OUT/$stage-airplane.txt" || return 1
  adb shell settings get global wifi_on > "$OUT/$stage-wifi.txt" || return 1
  adb shell dumpsys connectivity > "$OUT/$stage-connectivity.txt" || return 1
  grep -Eq '^enabled[[:space:]]*$' "$OUT/$stage-airplane.txt" &&
    grep -Eq '^0[[:space:]]*$' "$OUT/$stage-wifi.txt" &&
    grep -Eq '^[[:space:]]*Active default network: none[[:space:]]*$' "$OUT/$stage-connectivity.txt" &&
    [[ "$(grep -Ec '^[[:space:]]*Active default network:' "$OUT/$stage-connectivity.txt")" == 1 ]]
}
adb shell cmd connectivity airplane-mode enable
adb shell svc wifi disable
adb shell svc data disable
offline_ready=0
for attempt in $(seq 1 30); do
  if offline_snapshot before-launch; then
    offline_ready=1
    break
  fi
  sleep 2
done
if [[ "$offline_ready" != 1 ]]; then
  echo 'Could not establish offline emulator state' >&2
  exit 1
fi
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
  # Activity launch does not mean the Godot menu has rendered yet.
  sleep 2
  foreground "$stage"
  # Android 13 DisplayContent reports mCurrentFocus in the displays dump,
  # not the windows-only dump. Preserve both views for forensic evidence.
  adb shell dumpsys window displays > "$OUT/$stage-displays.txt"
  adb shell dumpsys window windows > "$OUT/$stage-windows.txt"
  if ! grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-displays.txt" | grep -F "$PKG/"; then
    adb exec-out screencap -p > "$OUT/$stage-focus-failure.png" || true
    echo "Game window focus not confirmed: $stage" >&2
    return 1
  fi
  if grep -E 'Window\{[^}]*ImmersiveModeConfirmation' "$OUT/$stage-windows.txt"; then
    echo 'Immersive confirmation obstructs the game surface' >&2
    return 1
  fi
  offline_snapshot "$stage"
  # Poll the same process, preserving every rejected frame. A timeout is a
  # real failure; do not proceed to HOME while Godot still shows its splash.
  if ! python3 tools/qa/check_android_playable_frames.py "$OUT" --wait-stage "$stage" \
      --package "$PKG" --pid "$(cat "$OUT/$stage-pid.txt")"; then
    adb logcat -d --pid="$(cat "$OUT/$stage-pid.txt")" -v brief > "$OUT/$stage-process-logcat.txt" || true
    return 1
  fi
  adb shell dumpsys window displays > "$OUT/$stage-ready-displays.txt"
  grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-ready-displays.txt" | grep -F "$PKG/"
  adb shell dumpsys window windows > "$OUT/$stage-ready-windows.txt"
  if grep -E 'Window\{[^}]*ImmersiveModeConfirmation' "$OUT/$stage-ready-windows.txt"; then
    echo 'Immersive confirmation obstructs the ready game surface' >&2
    return 1
  fi
  [[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$(cat "$OUT/$stage-pid.txt")" ]]
  offline_snapshot "$stage-after"
  # Diagnostic evidence only, not a mobile performance threshold.
  adb shell dumpsys meminfo "$PKG" > "$OUT/$stage-meminfo.txt"
  adb shell dumpsys gfxinfo "$PKG" > "$OUT/$stage-gfxinfo.txt"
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
offline_snapshot final
python3 tools/qa/check_android_playable_frames.py "$OUT"
printf '%s\n' 'PASS Android offline lifecycle: airplane mode enabled, Wi-Fi disabled and no active default network at every launch boundary'
printf '%s\n' 'PASS Android playable lifecycle: real Main startup, foreground resume and cold relaunch; not physical device or gameplay certification'
