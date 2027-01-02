#!/usr/bin/env bash
# Open the game cold and come back to it three times, again and again. On the
# first return that is not drawn in landscape, say what Android and the game
# ask for, and whether it mends by itself or with another return.
set -uo pipefail
PKG=com.edwinrodri12.tarvoka.playableqa
OUT=artifacts/portrait; mkdir -p "$OUT"
adb install --no-incremental --no-streaming lifecycle-input/TARVOKA-playable-emulator-qa.apk || exit 1
adb shell cmd locale set-app-locales "$PKG" --locales es-ES
adb shell settings put secure immersive_mode_confirmations confirmed
COMPONENT=$(adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PKG" | tail -n 1 | tr -d '\r')
cat > /tmp/seen.py <<'PY'
import sys
from pathlib import Path
from PIL import Image
sys.path.insert(0, "tools/qa")
import check_android_playable_frames as q
path = Path(sys.argv[1])
try:
    size = Image.open(path).size
    q.inspect(path)
    print("ok", size)
except Exception as why:
    print("no", locals().get("size"), str(why)[:90])
PY
seen() { adb exec-out screencap -p > "$OUT/now.png"; python3 /tmp/seen.py "$OUT/now.png"; }
report() {
  echo "===== $1 pid $(adb shell pidof "$PKG" | tr -d '\r') :: $(seen)"
  cp "$OUT/now.png" "$OUT/$1.png"
  echo "--- display"; adb shell dumpsys window displays | grep -E 'mCurrentFocus|mFocusedApp|init=|cur=|otation|rientation|freez|frozen|AppTransition|mWaiting' | head -50
  echo "--- activity"; adb shell dumpsys activity activities | grep -E "ResumedActivity|ActivityRecord|rientation|state=|Config|mHaveState|nowVisible" | head -50
  echo "--- window"; adb shell dumpsys window windows | grep -A45 -F "$PKG/" | grep -E 'Window #|mHasSurface|isOnScreen|mDrawState|isVisible|Frames|Requested|mGlobalConfig|mLastReported|mOrientationChanging|mSeq' | head -24
  echo "--- layers"; adb shell dumpsys SurfaceFlinger --list | grep -iE "$PKG|rotation|screenshot" | head
  echo "--- log"; adb logcat -d -v time | grep -E 'ActivityTaskManager|WindowManager|ActivityManager|SurfaceGuard|WindowOrientation|DisplayRotation|ANR|godot|Godot' | tail -70
}
await() { # stage, seconds
  local end=$((SECONDS+$2)) from=$SECONDS state=""
  while [ "$SECONDS" -lt "$end" ]; do
    sleep 1; state=$(seen)
    case "$state" in ok*) echo "$1 after $((SECONDS-from)) s"; return 0;; esac
  done
  echo "$1 NOT READY after $2 s: $state"; return 1
}
bad=0; returns=0
# The runs that failed had a very slow emulator: the host is kept busy.
for hog in $(seq 1 "$HOGS"); do (while :; do :; done) & done
trap 'kill $(jobs -p) 2>/dev/null' EXIT
for round in $(seq 1 "$ROUNDS"); do
  adb shell am force-stop "$PKG"; adb logcat -c
  adb shell am start -W -n "$COMPONENT" > /dev/null
  if ! await "round $round launch" 300; then report "r$round-launch"; continue; fi
  for back in 1 2 3; do
    adb shell input keyevent KEYCODE_HOME; sleep 2
    adb shell am start -W -n "$COMPONENT" > /dev/null; returns=$((returns+1))
    if ! await "round $round return $back" 90; then
      bad=$((bad+1)); report "r$round-b$back"
      await "round $round return $back later" 75 || true
      adb shell input keyevent KEYCODE_HOME; sleep 2; adb shell am start -W -n "$COMPONENT" > /dev/null
      await "round $round return $back again" 30 || report "r$round-b$back-again"
      break
    fi
  done
  adb logcat -d -s SurfaceGuard | grep -F 'The frame ended' | sed 's/^/GUARD /'
  adb logcat -d | grep -E 'ANR in' | sed 's/^/ANR /'
done
echo "RETURNS $returns BAD $bad"
[ "$bad" -eq 0 ]