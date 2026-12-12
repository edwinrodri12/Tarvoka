#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.m03tacticalqa
OUT=artifacts/android_m03_tactical
mkdir -p "$OUT/runtime"
trap 'adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true' EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
grep -Ex '33[[:space:]]*' "$OUT/device_sdk.txt"
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then exit 1; fi
adb install build/TARVOKA-m03-tactical-qa.apk | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
adb shell settings put secure immersive_mode_confirmations confirmed
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt"
passed=0
for i in $(seq 1 180); do
  adb logcat -d -v brief > "$OUT/runtime-logcat.txt"
  if grep -Fq M03_ANDROID_TACTICAL_FAIL "$OUT/runtime-logcat.txt"; then break; fi
  if grep -Fq M03_ANDROID_TACTICAL_PASS "$OUT/runtime-logcat.txt"; then passed=1; break; fi
  sleep 2
done
# Retain partial files even on a failed assertion. Never treat a shell error as a PNG/JSON.
for name in fleet.png combat.png receipt.json; do
  adb exec-out run-as "$PKG" cat "files/m03-tactical-qa/$name" > "$OUT/runtime/$name.tmp" 2>/dev/null || true
  if python3 - "$OUT/runtime/$name.tmp" "$name" <<'PY'
from pathlib import Path
import json,sys
data=Path(sys.argv[1]).read_bytes()
try:
    if sys.argv[2].endswith(".png"):
        assert data.startswith(b"\x89PNG\r\n\x1a\n") and len(data)>100
    else:
        assert isinstance(json.loads(data),dict)
except (AssertionError,ValueError):
    sys.exit(1)
PY
  then
    mv "$OUT/runtime/$name.tmp" "$OUT/runtime/$name"
  else
    rm -f "$OUT/runtime/$name.tmp"
  fi
done
adb exec-out screencap -p > "$OUT/device-final.png" || true
test "$passed" -eq 1
if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|M03 battle:' "$OUT/runtime-logcat.txt"; then exit 1; fi
for name in fleet.png combat.png receipt.json; do test -s "$OUT/runtime/$name"; done
python3 -B tools/verify_m03_android_tactical.py "$OUT" tests/test_m03_tactical_v1.gd | tee "$OUT/independent.json.log"
adb shell am force-stop "$PKG"
