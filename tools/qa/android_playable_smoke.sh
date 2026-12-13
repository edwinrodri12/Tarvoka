#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.playableqa
APK=build/TARVOKA-playable-emulator-qa.apk
OUT=artifacts/android_playable
ROOT="$OUT"
NETWORK_MODE="$(printenv TARVOKA_QA_NETWORK_MODE || echo offline)"
CYCLES="$(printenv TARVOKA_QA_CYCLES || echo 1)"
case "$NETWORK_MODE" in normal|offline) ;; *) echo 'Invalid network mode' >&2; exit 1;; esac
case "$CYCLES" in 1|3) ;; *) echo 'Invalid lifecycle cycle count' >&2; exit 1;; esac
mkdir -p "$OUT"
# The workflow pre-populates only these immutable build receipts. Never reuse
# a lifecycle evidence directory from a previous or partial run.
if [[ -n "$(find "$OUT" -mindepth 1 -maxdepth 1 ! -name apk.sha256 ! -name source_commit.txt ! -name main-source.sha256 -print -quit)" ]]; then
  echo 'Refusing nonempty lifecycle evidence directory' >&2
  exit 1
fi
printf '%s\n' "$NETWORK_MODE" > "$OUT/network-mode.txt"
printf '%s\n' "$CYCLES" > "$OUT/requested-cycles.txt"
collect() {
  adb logcat -d -v brief > "$ROOT/final-logcat.txt" 2>/dev/null || true
  adb shell dumpsys activity activities > "$ROOT/final-activities.txt" 2>/dev/null || true
  adb logcat -d -b events -v brief > "$ROOT/final-events.txt" 2>/dev/null || true
}
# Network changes below are permitted only in this disposable CI emulator.
adb shell getprop ro.kernel.qemu > "$OUT/device-qemu.txt"
adb shell getprop ro.boot.qemu >> "$OUT/device-qemu.txt"
grep -Eq '^1[[:space:]]*$' "$OUT/device-qemu.txt"
adb shell getprop ro.product.cpu.abilist > "$OUT/device-abis.txt"
grep -Eq '(^|,)x86_64(,|[[:space:]]*$)' "$OUT/device-abis.txt" || { echo 'Refusing non-x86_64 QA emulator' >&2; exit 1; }
adb shell getprop ro.build.version.sdk > "$OUT/device-sdk.txt"
grep -Eq '^33[[:space:]]*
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
network_snapshot() {
  if [[ "$NETWORK_MODE" == offline ]]; then
    offline_snapshot "$1"
  fi
}
if [[ "$NETWORK_MODE" == offline ]]; then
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
fi
# Distinguish a foreign system ANR from a game fault. Never dismiss
# dialogs or restart an app to manufacture a passing lifecycle.
focus_dialog_guard() {
  local file="$1" line
  line=$(grep -E '^[[:space:]]*mCurrentFocus=' "$file" || true)
  case "$line" in
    *"Application Not Responding:"*|*"Application Error:"*)
      if [[ "$line" == *"$PKG"* ]]; then
        echo "TARVOKA_RUNTIME_FAILURE: $line" >&2
      else
        echo "EMULATOR_INFRASTRUCTURE_FAILURE: $line" >&2
      fi
      return 1 ;;
  esac
}
# After boot/network changes allow the launcher window to settle. Three
# identical non-null focus samples, not a blind fixed-delay workaround.
preflight_focus() {
  local attempt file line previous="" streak=0
  for attempt in $(seq 1 15); do
    file="$ROOT/preflight-focus-$(printf '%02d' "$attempt").txt"
    adb shell dumpsys window displays > "$file"
    if ! focus_dialog_guard "$file"; then
      adb exec-out screencap -p > "$ROOT/preflight-focus-failure.png" || true
      return 1
    fi
    line=$(grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$file" || true)
    if [[ -n "$line" && "$line" == "$previous" ]]; then
      streak=$((streak + 1))
    elif [[ -n "$line" ]]; then
      streak=1
    else
      streak=0
    fi
    previous="$line"
    if [[ "$streak" == 3 ]]; then return 0; fi
    sleep 2
  done
  echo 'Emulator preflight focus never stabilized' >&2
  adb exec-out screencap -p > "$ROOT/preflight-focus-failure.png" || true
  return 1
}
preflight_focus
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
  local attempt focus_ready=0 expected_pid
  expected_pid=$(cat "$OUT/$stage-pid.txt")
  for attempt in $(seq 1 15); do
    adb shell dumpsys window displays > "$OUT/$stage-displays.txt"
    cp "$OUT/$stage-displays.txt" "$OUT/$stage-focus-attempt-$(printf '%02d' "$attempt").txt"
    if ! focus_dialog_guard "$OUT/$stage-displays.txt"; then
      adb shell dumpsys window windows > "$OUT/$stage-windows.txt" || true
      adb exec-out screencap -p > "$OUT/$stage-focus-failure.png" || true
      return 1
    fi
    [[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$expected_pid" ]] || {
      echo "Process changed during launch focus wait: $stage" >&2
      return 1
    }
    if grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-displays.txt" | grep -F "$PKG/"; then
      focus_ready=1
      break
    fi
    sleep 2
  done
  adb shell dumpsys window windows > "$OUT/$stage-windows.txt"
  if [[ "$focus_ready" != 1 ]]; then
    adb exec-out screencap -p > "$OUT/$stage-focus-failure.png" || true
    echo "Game window focus not confirmed: $stage" >&2
    return 1
  fi
  if grep -E 'Window\{[^}]*ImmersiveModeConfirmation' "$OUT/$stage-windows.txt"; then
    echo 'Immersive confirmation obstructs the game surface' >&2
    return 1
  fi
  network_snapshot "$stage"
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
  network_snapshot "$stage-after"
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
ORIGINAL_PID="$(cat "$ROOT/launch-pid.txt")"
for ((cycle=1; cycle<=CYCLES; cycle++)); do
  if [[ "$CYCLES" == 3 ]]; then
    OUT="$ROOT/cycle-$(printf '%02d' "$cycle")"
    mkdir -p "$OUT"
  fi
  # Background/resume the same process, without reinstalling.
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
  if [[ "$CYCLES" == 3 ]]; then
    transition=tools/qa/check_android_menu_transition.py
    python3 "$transition" "$OUT" "$ROOT/launch.png" home "$PKG" "$ORIGINAL_PID"
    network_snapshot before-navigation
    # Fixed emulator geometry is checked by the home transition helper.
    # Read-only navigation: never press the setting toggles.
    python3 tools/qa/check_android_menu_tap.py "$OUT" --target home --pid "$ORIGINAL_PID"
    python3 "$transition" "$OUT" "$ROOT/launch.png" settings "$PKG" "$ORIGINAL_PID"
    network_snapshot settings
    python3 tools/qa/check_android_menu_tap.py "$OUT" --target settings --pid "$ORIGINAL_PID"
    python3 "$transition" "$OUT" "$ROOT/launch.png" return "$PKG" "$ORIGINAL_PID"
    network_snapshot return
    foreground navigation
    cmp "$ROOT/launch-pid.txt" "$OUT/navigation-pid.txt"
    adb shell dumpsys window displays > "$OUT/navigation-displays.txt"
    grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/navigation-displays.txt" | grep -F "$PKG/"
    adb logcat -d --pid="$ORIGINAL_PID" -v brief > "$OUT/navigation-process-logcat.txt"
    if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script|SceneShaderGLES3: Program linking failed|shader failed to compile' "$OUT/navigation-process-logcat.txt"; then
      echo "Runtime error after navigation in cycle $cycle" >&2
      exit 1
    fi
    printf '%s\n' "PASS repeated resume and visual navigation cycle $(printf '%02d' "$cycle")"
  fi
done
if [[ "$CYCLES" == 3 ]]; then
  # The original frame checker expects a root resume image. Preserve all
  # cycle-local receipts and identify this exact last-cycle copy.
  cp "$OUT/resume.png" "$ROOT/resume.png"
  printf '%s\n' 'cycle-03/resume.png' > "$ROOT/resume-last-cycle.txt"
  # Independent actual Android Back trial after all three original touch
  # cycles; it never substitutes Back for the existing return button test.
  OUT="$ROOT/system-back"
  mkdir -p "$OUT"
  back_focus() {
    local stage="$1"
    foreground "$stage"
    cmp "$ROOT/launch-pid.txt" "$OUT/$stage-pid.txt"
    adb shell dumpsys window displays > "$OUT/$stage-displays.txt"
    focus_dialog_guard "$OUT/$stage-displays.txt"
    [[ "$(grep -Ec '^[[:space:]]*mCurrentFocus=' "$OUT/$stage-displays.txt")" == 1 ]]
    grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-displays.txt" | grep -F "$PKG/"
  }
  back_identity() {
    python3 - "$1" "$2" <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, "tools/qa")
from check_android_menu_identity import check
check(Path(sys.argv[1]), sys.argv[2])
PY
  }
  back_focus before
  adb exec-out screencap -p > "$OUT/resume.png"
  python3 "$transition" "$OUT" "$ROOT/launch.png" home "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/resume.png" home
  back_focus before
  network_snapshot before-navigation
  python3 tools/qa/check_android_menu_tap.py "$OUT" --target home --pid "$ORIGINAL_PID"
  python3 "$transition" "$OUT" "$ROOT/launch.png" settings "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/settings.png" settings
  back_focus settings
  network_snapshot settings
  python3 tools/qa/check_android_menu_tap.py "$OUT" --target settings --pid "$ORIGINAL_PID" --system-back
  printf '%s\n' 'KEYCODE_BACK' > "$OUT/return-method.txt"
  python3 "$transition" "$OUT" "$ROOT/launch.png" return "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/return.png" home
  back_focus navigation
  network_snapshot return
  printf '%s\n' 'PASS Android system Back: Settings to Home, same process'
fi
OUT="$ROOT"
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
network_snapshot final
python3 tools/qa/check_android_playable_frames.py "$OUT"
if [[ "$NETWORK_MODE" == offline ]]; then
  printf '%s\n' 'PASS Android offline lifecycle: airplane mode enabled, Wi-Fi disabled and no active default network at every launch boundary'
fi
if [[ "$CYCLES" == 3 ]]; then
  printf '%s\n' 'PASS Android repeated lifecycle: three same-process resumes and visual menu transitions; inspect settings captures; not physical certification'
fi
printf '%s\n' 'PASS Android playable lifecycle: real Main startup, foreground resume and cold relaunch; not physical device or gameplay certification'
 "$OUT/device-sdk.txt" || { echo 'Refusing non-API-33 QA emulator' >&2; exit 1; }
trap collect EXIT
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
network_snapshot() {
  if [[ "$NETWORK_MODE" == offline ]]; then
    offline_snapshot "$1"
  fi
}
if [[ "$NETWORK_MODE" == offline ]]; then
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
fi
# Distinguish a foreign system ANR from a game fault. Never dismiss
# dialogs or restart an app to manufacture a passing lifecycle.
focus_dialog_guard() {
  local file="$1" line
  line=$(grep -E '^[[:space:]]*mCurrentFocus=' "$file" || true)
  case "$line" in
    *"Application Not Responding:"*|*"Application Error:"*)
      if [[ "$line" == *"$PKG"* ]]; then
        echo "TARVOKA_RUNTIME_FAILURE: $line" >&2
      else
        echo "EMULATOR_INFRASTRUCTURE_FAILURE: $line" >&2
      fi
      return 1 ;;
  esac
}
# After boot/network changes allow the launcher window to settle. Three
# identical non-null focus samples, not a blind fixed-delay workaround.
preflight_focus() {
  local attempt file line previous="" streak=0
  for attempt in $(seq 1 15); do
    file="$ROOT/preflight-focus-$(printf '%02d' "$attempt").txt"
    adb shell dumpsys window displays > "$file"
    if ! focus_dialog_guard "$file"; then
      adb exec-out screencap -p > "$ROOT/preflight-focus-failure.png" || true
      return 1
    fi
    line=$(grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$file" || true)
    if [[ -n "$line" && "$line" == "$previous" ]]; then
      streak=$((streak + 1))
    elif [[ -n "$line" ]]; then
      streak=1
    else
      streak=0
    fi
    previous="$line"
    if [[ "$streak" == 3 ]]; then return 0; fi
    sleep 2
  done
  echo 'Emulator preflight focus never stabilized' >&2
  adb exec-out screencap -p > "$ROOT/preflight-focus-failure.png" || true
  return 1
}
preflight_focus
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
  local attempt focus_ready=0 expected_pid
  expected_pid=$(cat "$OUT/$stage-pid.txt")
  for attempt in $(seq 1 15); do
    adb shell dumpsys window displays > "$OUT/$stage-displays.txt"
    cp "$OUT/$stage-displays.txt" "$OUT/$stage-focus-attempt-$(printf '%02d' "$attempt").txt"
    if ! focus_dialog_guard "$OUT/$stage-displays.txt"; then
      adb shell dumpsys window windows > "$OUT/$stage-windows.txt" || true
      adb exec-out screencap -p > "$OUT/$stage-focus-failure.png" || true
      return 1
    fi
    [[ "$(adb shell pidof "$PKG" | tr -d '\r')" == "$expected_pid" ]] || {
      echo "Process changed during launch focus wait: $stage" >&2
      return 1
    }
    if grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-displays.txt" | grep -F "$PKG/"; then
      focus_ready=1
      break
    fi
    sleep 2
  done
  adb shell dumpsys window windows > "$OUT/$stage-windows.txt"
  if [[ "$focus_ready" != 1 ]]; then
    adb exec-out screencap -p > "$OUT/$stage-focus-failure.png" || true
    echo "Game window focus not confirmed: $stage" >&2
    return 1
  fi
  if grep -E 'Window\{[^}]*ImmersiveModeConfirmation' "$OUT/$stage-windows.txt"; then
    echo 'Immersive confirmation obstructs the game surface' >&2
    return 1
  fi
  network_snapshot "$stage"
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
  network_snapshot "$stage-after"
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
ORIGINAL_PID="$(cat "$ROOT/launch-pid.txt")"
for ((cycle=1; cycle<=CYCLES; cycle++)); do
  if [[ "$CYCLES" == 3 ]]; then
    OUT="$ROOT/cycle-$(printf '%02d' "$cycle")"
    mkdir -p "$OUT"
  fi
  # Background/resume the same process, without reinstalling.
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
  if [[ "$CYCLES" == 3 ]]; then
    transition=tools/qa/check_android_menu_transition.py
    python3 "$transition" "$OUT" "$ROOT/launch.png" home "$PKG" "$ORIGINAL_PID"
    network_snapshot before-navigation
    # Fixed emulator geometry is checked by the home transition helper.
    # Read-only navigation: never press the setting toggles.
    python3 tools/qa/check_android_menu_tap.py "$OUT" --target home --pid "$ORIGINAL_PID"
    python3 "$transition" "$OUT" "$ROOT/launch.png" settings "$PKG" "$ORIGINAL_PID"
    network_snapshot settings
    python3 tools/qa/check_android_menu_tap.py "$OUT" --target settings --pid "$ORIGINAL_PID"
    python3 "$transition" "$OUT" "$ROOT/launch.png" return "$PKG" "$ORIGINAL_PID"
    network_snapshot return
    foreground navigation
    cmp "$ROOT/launch-pid.txt" "$OUT/navigation-pid.txt"
    adb shell dumpsys window displays > "$OUT/navigation-displays.txt"
    grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/navigation-displays.txt" | grep -F "$PKG/"
    adb logcat -d --pid="$ORIGINAL_PID" -v brief > "$OUT/navigation-process-logcat.txt"
    if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script|SceneShaderGLES3: Program linking failed|shader failed to compile' "$OUT/navigation-process-logcat.txt"; then
      echo "Runtime error after navigation in cycle $cycle" >&2
      exit 1
    fi
    printf '%s\n' "PASS repeated resume and visual navigation cycle $(printf '%02d' "$cycle")"
  fi
done
if [[ "$CYCLES" == 3 ]]; then
  # The original frame checker expects a root resume image. Preserve all
  # cycle-local receipts and identify this exact last-cycle copy.
  cp "$OUT/resume.png" "$ROOT/resume.png"
  printf '%s\n' 'cycle-03/resume.png' > "$ROOT/resume-last-cycle.txt"
  # Independent actual Android Back trial after all three original touch
  # cycles; it never substitutes Back for the existing return button test.
  OUT="$ROOT/system-back"
  mkdir -p "$OUT"
  back_focus() {
    local stage="$1"
    foreground "$stage"
    cmp "$ROOT/launch-pid.txt" "$OUT/$stage-pid.txt"
    adb shell dumpsys window displays > "$OUT/$stage-displays.txt"
    focus_dialog_guard "$OUT/$stage-displays.txt"
    [[ "$(grep -Ec '^[[:space:]]*mCurrentFocus=' "$OUT/$stage-displays.txt")" == 1 ]]
    grep -E '^[[:space:]]*mCurrentFocus=Window\{' "$OUT/$stage-displays.txt" | grep -F "$PKG/"
  }
  back_identity() {
    python3 - "$1" "$2" <<'PY'
import sys
from pathlib import Path
sys.path.insert(0, "tools/qa")
from check_android_menu_identity import check
check(Path(sys.argv[1]), sys.argv[2])
PY
  }
  back_focus before
  adb exec-out screencap -p > "$OUT/resume.png"
  python3 "$transition" "$OUT" "$ROOT/launch.png" home "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/resume.png" home
  back_focus before
  network_snapshot before-navigation
  python3 tools/qa/check_android_menu_tap.py "$OUT" --target home --pid "$ORIGINAL_PID"
  python3 "$transition" "$OUT" "$ROOT/launch.png" settings "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/settings.png" settings
  back_focus settings
  network_snapshot settings
  python3 tools/qa/check_android_menu_tap.py "$OUT" --target settings --pid "$ORIGINAL_PID" --system-back
  printf '%s\n' 'KEYCODE_BACK' > "$OUT/return-method.txt"
  python3 "$transition" "$OUT" "$ROOT/launch.png" return "$PKG" "$ORIGINAL_PID"
  back_identity "$OUT/return.png" home
  back_focus navigation
  network_snapshot return
  printf '%s\n' 'PASS Android system Back: Settings to Home, same process'
fi
OUT="$ROOT"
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
network_snapshot final
python3 tools/qa/check_android_playable_frames.py "$OUT"
if [[ "$NETWORK_MODE" == offline ]]; then
  printf '%s\n' 'PASS Android offline lifecycle: airplane mode enabled, Wi-Fi disabled and no active default network at every launch boundary'
fi
if [[ "$CYCLES" == 3 ]]; then
  printf '%s\n' 'PASS Android repeated lifecycle: three same-process resumes and visual menu transitions; inspect settings captures; not physical certification'
fi
printf '%s\n' 'PASS Android playable lifecycle: real Main startup, foreground resume and cold relaunch; not physical device or gameplay certification'
