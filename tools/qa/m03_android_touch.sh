#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.m03touchqa
OUT=artifacts/android_m03_touch
mkdir -p "$OUT/runtime" "$OUT/requests"
trap 'adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true' EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
grep -Ex '33[[:space:]]*' "$OUT/device_sdk.txt"
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then exit 1; fi
adb install build/TARVOKA-m03-touch-qa.apk | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
# Disable the first-run immersive tutorial only in this disposable emulator.
# It intercepts touches before Godot; it is not a game UI element.
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell settings get secure immersive_mode_confirmations | tr -d '\r' > "$OUT/immersive-confirmation.txt"
grep -Fxq confirmed "$OUT/immersive-confirmation.txt"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt"
for step in $(seq 0 10); do
  name=$(printf 'step_%02d.json' "$step")
  received=0
  for i in $(seq 1 120); do
    if adb exec-out run-as "$PKG" cat "files/m03-touch-qa/$name" > "$OUT/requests/$name.tmp" 2>/dev/null && python3 - "$OUT/requests/$name.tmp" "$step" <<'PY'
import json,sys
from pathlib import Path
try:
    r=json.loads(Path(sys.argv[1]).read_text())
    assert isinstance(r,dict) and r['index']==int(sys.argv[2])
    assert type(r['x']) is int and type(r['y']) is int
    assert isinstance(r['screen'],list) and len(r['screen'])==2
    assert isinstance(r['viewport'],list) and len(r['viewport'])==4
    assert isinstance(r['scale'],list) and len(r['scale'])==2
except (ValueError,KeyError,TypeError,AssertionError):
    sys.exit(1)
PY
    then
      mv "$OUT/requests/$name.tmp" "$OUT/requests/$name"
      received=1
      break
    fi
    sleep 1
  done
  if [[ "$received" != 1 ]]; then
    echo "No valid native request for step $step" >&2
    adb logcat -d -v brief > "$OUT/request-timeout-$step.log" || true
    adb exec-out screencap -p > "$OUT/request-timeout-$step.png" || true
    exit 1
  fi
  # Match actual device screenshot dimensions to Godot's screen mapping.
  adb exec-out screencap -p > "$OUT/requests/step-$step-screen.png"
  read -r x y < <(python3 - "$OUT/requests/$name" "$OUT/requests/step-$step-screen.png" "$step" <<'PY'
import json,struct,sys
from pathlib import Path
r=json.loads(Path(sys.argv[1]).read_text())
png=Path(sys.argv[2]).read_bytes()
assert png[:8]==b'\x89PNG\r\n\x1a\n'
w,h=struct.unpack('>II',png[16:24])
assert r['index']==int(sys.argv[3]) and r['screen']==[w,h] and w>h
x,y=r['x'],r['y']
assert type(x) is int and type(y) is int and 0<=x<w and 0<=y<h
print(x,y)
PY
)
  # The driver never emits Godot signals or synthesizes events in the game.
  adb shell input touchscreen tap "$x" "$y"
  printf '%s %s %s\n' "$step" "$x" "$y" >> "$OUT/adb-taps.txt"
done
passed=0
for i in $(seq 1 60); do
  adb logcat -d -v brief > "$OUT/runtime-logcat.txt"
  if grep -Fq M03_ANDROID_NATURAL_FAIL "$OUT/runtime-logcat.txt"; then break; fi
  if grep -Fq M03_ANDROID_NATURAL_PASS "$OUT/runtime-logcat.txt"; then passed=1; break; fi
  sleep 1
done
test "$passed" -eq 1
if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|M03_ANDROID_QA_CHECK:' "$OUT/runtime-logcat.txt"; then exit 1; fi
for name in healthy navigate stopped attack attack-auto attack-restored bullet bullet-auto bullet-restored explosive explosive-auto explosive-restored sinking sunk repaired reset; do
  adb exec-out run-as "$PKG" cat "files/m03-touch-qa/$name.png" > "$OUT/runtime/$name.png"
  test -s "$OUT/runtime/$name.png"
done
adb exec-out run-as "$PKG" cat files/m03-touch-qa/receipt.json > "$OUT/runtime/receipt.json"
python3 -B tools/verify_m03_android_touch.py "$OUT" | tee "$OUT/independent.json.log"
adb shell am force-stop "$PKG"
