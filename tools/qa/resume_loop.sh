#!/usr/bin/env bash
# Leave and come back many times; on the first frozen or black return, say what
# is on the screen and what every thread of the game is doing.
set -uo pipefail
PKG=com.edwinrodri12.tarvoka.android16
OUT=artifacts/resume; mkdir -p "$OUT"
adb root || true
sleep 3
adb wait-for-device
adb install --no-incremental --no-streaming build/emulator.apk
adb shell cmd locale set-app-locales "$PKG" --locales es-ES
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell cmd connectivity airplane-mode enable
COMPONENT=$(adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PKG" | tail -n 1 | tr -d '\r')
adb logcat -c
cat > /tmp/look.py <<'PY'
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert("L")
rows = []
for r in range(4):
    rows.append(" ".join("%3d/%-2d" % (ImageStat.Stat(t).mean[0], ImageStat.Stat(t).stddev[0]) for t in [im.crop((im.width*c//8, im.height*r//4, im.width*(c+1)//8, im.height*(r+1)//4)) for c in range(8)]))
print("LOOK", im.size, " | ".join(rows))
PY
report() {
  local stage="$1" pid
  pid=$(adb shell pidof "$PKG" | tr -d '\r')
  echo "===== $stage pid $pid"
  adb exec-out screencap -p > "$OUT/$stage.png"
  python3 /tmp/look.py "$OUT/$stage.png"
  adb shell dumpsys window displays | grep -E 'mCurrentFocus|mFocusedApp'
  adb shell dumpsys activity activities | grep -E 'ResumedActivity'
  adb shell dumpsys SurfaceFlinger --list | grep -F "$PKG"
  adb shell dumpsys window windows | grep -A25 -F "$PKG/" | grep -E 'mHasSurface|isOnScreen|mDrawState|isVisible|Surface:' | head -12
  echo "--- cpu"; adb shell top -H -b -n 1 -p "$pid" | head -20
  echo "--- threads"; adb shell debuggerd -b "$pid" > "$OUT/$stage-native.txt" 2>&1
  grep -nE '^"|#0[0-9]' "$OUT/$stage-native.txt" | grep -A10 -E '"(edwinrodri|GLThread|VkThread|Thread-|godot|main|com\.)' | head -120
  adb shell debuggerd -j "$pid" > "$OUT/$stage-java.txt" 2>&1
  grep -A14 -E '^"(main|GLThread|VkThread)' "$OUT/$stage-java.txt" | head -60
  echo "--- log"; adb logcat -d -v time | grep -vE 'chatty|WifiHAL' | grep -iE "godot|$PKG|EGL|GLThread|Surface|BufferQueue|$pid" | tail -60
}
adb shell am start -W -n "$COMPONENT"
python3 tools/qa/check_android_playable_frames.py "$OUT" --wait-stage launch --package "$PKG" --pid "$(adb shell pidof "$PKG" | tr -d '\r')" || { report launch; exit 1; }
PID=$(adb shell pidof "$PKG" | tr -d '\r')
WAITS=(2 1 0.3 3 0.6)
for cycle in $(seq 1 "$CYCLES"); do
  adb shell input keyevent KEYCODE_HOME
  sleep "${WAITS[$((cycle % 5))]}"
  adb shell am start -W -n "$COMPONENT" > /dev/null
  ok=0
  for try in $(seq 1 12); do
    sleep 1
    adb exec-out screencap -p > "$OUT/now.png"
    if python3 -c 'import sys; sys.path.insert(0,"tools/qa"); from pathlib import Path; import check_android_playable_frames as q; q.inspect(Path(sys.argv[1]))' "$OUT/now.png" 2>/dev/null; then ok=1; break; fi
  done
  adb logcat -d -s SurfaceGuard | tail -n 2; echo "cycle $cycle wait ${WAITS[$((cycle % 5))]} tries $try ok $ok"
  if [ "$ok" = 0 ]; then
    report "stuck-$cycle"
    sleep 40
    report "stuck-$cycle-later"
    # Does a second return bring it back?
    adb shell input keyevent KEYCODE_HOME; sleep 2; adb shell am start -W -n "$COMPONENT" > /dev/null; sleep 6
    report "stuck-$cycle-again"
    echo "RESUME STUCK at cycle $cycle"
    exit 1
  fi
done
[ "$(adb shell pidof "$PKG" | tr -d '\r')" = "$PID" ] && echo "PASS resume loop $CYCLES"