#!/usr/bin/env bash
# The game on an Android 16 emulator: opens, draws, answers Back, comes back
# from the background and writes no error. Pictures are kept to be looked at.
set -euo pipefail
apk="$1"; out="$2"; pkg=com.edwinrodri12.tarvoka.android16
mkdir -p "$out"
adb shell wm size 1080x2316
adb shell wm density 420
adb install --no-streaming "$apk"
# The notice of Android about full screen would take every touch.
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
trap 'adb logcat -d -v brief > "$out/logcat.txt" 2>/dev/null || true' EXIT
shot() { adb exec-out screencap -p > "$out/$1.png"; test -s "$out/$1.png"; }
alive() { adb shell pidof "$pkg" > /dev/null || { echo "The game is not running: $1" >&2; exit 1; }; }
front() { adb shell dumpsys activity activities | grep -E 'ResumedActivity' | grep -Fq "$pkg"; }
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
sleep 45; alive opening; front; shot 1-home
size="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print(*struct.unpack(">II",d[16:24]))' "$out/1-home.png")"
read -r w h <<< "$size"
echo "screen ${w}x${h}"; test "$w" -gt "$h"
tap() { adb shell input tap $((w*$1/1000)) $((h*$2/1000)); }
same() { cmp -s "$out/$1.png" "$out/$2.png"; }
# Settings, in the home menu; and Back to it.
tap "${TAP_X:-200}" "${TAP_Y:-675}"; sleep 12; alive tap; shot 2-after-tap
if same 1-home 2-after-tap; then echo "The touch did nothing" >&2; exit 1; fi
adb shell input keyevent KEYCODE_BACK; sleep 8; alive back; shot 3-after-back
if same 2-after-tap 3-after-back; then echo "Back did nothing" >&2; exit 1; fi
front || { echo 'Back closed the game' >&2; exit 1; }
adb shell input keyevent KEYCODE_HOME; sleep 4
adb shell monkey -p "$pkg" -c android.intent.category.LAUNCHER 1
sleep 10; alive resume; front; shot 4-after-resume
adb logcat -d -v brief > "$out/logcat.txt"
if grep -E 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Fatal signal' "$out/logcat.txt"; then exit 1; fi
echo PASS