#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.m03renderqa
OUT=artifacts/android_m03
mkdir -p "$OUT/runtime"
trap 'adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true' EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
grep -Ex '33[[:space:]]*' "$OUT/device_sdk.txt"
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then
  echo "Unexpected existing isolated QA package" >&2
  exit 1
fi
adb install build/TARVOKA-m03-render-qa.apk | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
adb shell dumpsys package "$PKG" > "$OUT/package.txt"
grep -Eq 'versionCode=1([[:space:]]|$)' "$OUT/package.txt"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt"
passed=0
for i in $(seq 1 120); do
  adb logcat -d -v brief > "$OUT/runtime-logcat.txt"
  if grep -Fq M03_ANDROID_QA_FAIL "$OUT/runtime-logcat.txt"; then break; fi
  if grep -Fq M03_ANDROID_QA_PASS "$OUT/runtime-logcat.txt"; then passed=1; break; fi
  sleep 2
done
test "$passed" -eq 1
if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|M03_ANDROID_QA_CHECK:' "$OUT/runtime-logcat.txt"; then exit 1; fi
for name in healthy navigate stopped attack attack-restored bullet bullet-restored explosive explosive-restored critical sinking sunk repaired tactical6 tactical8; do
  adb exec-out run-as "$PKG" cat "files/m03-render-qa/$name.png" > "$OUT/runtime/$name.png"
  test -s "$OUT/runtime/$name.png"
done
adb exec-out run-as "$PKG" cat files/m03-render-qa/receipt.json > "$OUT/runtime/receipt.json"
python3 -B tools/verify_m03_android_render.py "$OUT/runtime" | tee "$OUT/independent.json.log"
adb shell am force-stop "$PKG"
