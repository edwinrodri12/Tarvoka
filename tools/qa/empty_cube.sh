#!/usr/bin/env bash
# One cube of an empty Godot project: does this emulator draw it?
set -uo pipefail
adb install --no-incremental --no-streaming /tmp/cube/cube.apk || exit 1
sleep 20
adb logcat -c
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell am start -W -n org.example.cube/com.godot.game.GodotApp
sleep 45
adb exec-out screencap -p > /tmp/cube/shot.png
adb logcat -d -v brief > /tmp/cube/log.txt
echo "CUBE RESULT"
grep -E 'CUBE READY|OpenGL API' /tmp/cube/log.txt | head -3
echo "LINK ERRORS $(grep -c 'Program linking failed' /tmp/cube/log.txt) UNIFORMS $(grep -c 'GL_MAX_FRAGMENT_UNIFORM_VECTORS' /tmp/cube/log.txt)"
grep -E 'exceed|SCRIPT ERROR' /tmp/cube/log.txt | sort | uniq -c | head -5
python3 - <<'PY'
from PIL import Image
im = Image.open("/tmp/cube/shot.png").convert("RGB"); im.thumbnail((400, 400)); px = list(im.getdata())
green = sum(1 for r, g, b in px if g > 90 and g > r * 1.6 and g > b * 1.6)
blue = sum(1 for r, g, b in px if b > 90 and b > r * 1.6 and b > g * 1.6)
print("PICTURE", im.size, "green %.3f blue %.3f" % (green / len(px), blue / len(px)))
PY