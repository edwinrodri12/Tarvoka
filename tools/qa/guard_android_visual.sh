#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.guardvisualqa
OUT=artifacts/android_guard_visual
mkdir -p "$OUT/runtime"
trap 'adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true' EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
grep -Ex '33[[:space:]]*' "$OUT/device_sdk.txt"
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then exit 1; fi
adb install build/TARVOKA-guard-visual-qa.apk | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt"
passed=0
for i in $(seq 1 420); do
  adb logcat -d -v brief > "$OUT/runtime-logcat.txt"
  if grep -Fq GUARD_ANDROID_VISUAL_FAIL "$OUT/runtime-logcat.txt"; then break; fi
  if grep -Fq GUARD_ANDROID_VISUAL_PASS "$OUT/runtime-logcat.txt"; then passed=1; break; fi
  sleep 1
done
adb exec-out screencap -p > "$OUT/device-screen.png"
adb exec-out run-as "$PKG" cat files/guard-android-visual/receipt.json > "$OUT/runtime/receipt.json" || true
test "$passed" -eq 1
if grep -Ei 'SCRIPT ERROR:|Parse Error:|Assertion failed|GUARD_ANDROID_CHECK:' "$OUT/runtime-logcat.txt"; then exit 1; fi
test -s "$OUT/runtime/receipt.json"
for i in $(seq 0 7); do
  for state in original candidate warm restored warm_again arm mixed_full mixed_restored final; do
    name=f${i}_${state}.png
    adb exec-out run-as "$PKG" cat "files/guard-android-visual/$name" > "$OUT/runtime/$name"
    test -s "$OUT/runtime/$name"
  done
done
for name in eight_original.png eight_candidate.png eight_restored.png; do
  adb exec-out run-as "$PKG" cat "files/guard-android-visual/$name" > "$OUT/runtime/$name"
  test -s "$OUT/runtime/$name"
done
python3 -B tools/review_guard_android_visual.py "$OUT" --commit "$(cat "$OUT/source_commit.txt")" --apk build/TARVOKA-guard-visual-qa.apk | tee "$OUT/independent-audit.json"
adb shell am force-stop "$PKG"
