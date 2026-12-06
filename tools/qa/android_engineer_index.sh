#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.engineerqa
APK=build/TARVOKA-engineer-emulator-qa.apk
OUT=artifacts/engineer_android
mkdir -p "$OUT"
# Preserve receipts and any frames even on a failed rendering attempt.
collect() {
  adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null || true
  for file in engineer_android_receipt.json engineer_android_baseline.png engineer_android_baseline_repeat.png engineer_android_indexed.png engineer_android_warm_baseline.png engineer_android_warm_baseline_repeat.png engineer_android_warm.png; do
    if adb exec-out run-as "$PKG" cat "files/$file" > "$OUT/$file.tmp" 2>/dev/null && test -s "$OUT/$file.tmp"; then
      mv "$OUT/$file.tmp" "$OUT/$file"
    else
      rm -f "$OUT/$file.tmp"
    fi
  done
}
trap collect EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb install -r "$APK"
adb shell pm path "$PKG"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt"
passed=0
for i in $(seq 1 180); do
  adb logcat -d -v brief > "$OUT/logcat.txt" || true
  if grep -Fq ENGINEER_ANDROID_QA_FAIL "$OUT/logcat.txt"; then
    grep -E 'ENGINEER_ANDROID_QA_(CHECK|REPORT|FAIL)' "$OUT/logcat.txt" >&2
    exit 1
  fi
  if grep -Fq ENGINEER_ANDROID_QA_PASS "$OUT/logcat.txt"; then
    passed=1
    break
  fi
  if (( i % 10 == 0 )); then
    grep -F ENGINEER_ANDROID_QA_HEARTBEAT "$OUT/logcat.txt" | tail -2 || true
  fi
  sleep 3
done
test "$passed" -eq 1
# Fail closed on known shader/graphics errors even when the app emitted PASS.
if grep -Ei "SceneShaderGLES3: Program linking failed|Fragment shader active uniforms exceed|shader failed to compile|FATAL EXCEPTION|SCRIPT ERROR:" "$OUT/logcat.txt"; then
  echo "Android graphics/runtime errors invalidate acceptance" >&2
  exit 1
fi
for file in engineer_android_receipt.json engineer_android_baseline.png engineer_android_baseline_repeat.png engineer_android_indexed.png engineer_android_warm_baseline.png engineer_android_warm_baseline_repeat.png engineer_android_warm.png; do
  adb exec-out run-as "$PKG" cat "files/$file" > "$OUT/$file"
  test -s "$OUT/$file"
done
python3 - "$OUT" <<'PY'
import json, sys
from pathlib import Path
from PIL import Image
out = Path(sys.argv[1])
r = json.loads((out / "engineer_android_receipt.json").read_text())
assert r["status"] == "PASS" and r["runtime_os"] == "Android" and r["android_feature"] is True
assert r["physical_phone"] is False and r["failures"] == []
assert r["gpu_name"] and r["gpu_api"], "missing actual GPU identity"
rows = {row["kind"]: row for row in r["rows"]}
assert set(rows) == {"sparse", "cold", "warm", "close"}
assert rows["sparse"]["receipt"]["policy"] == "skip"
for k in ("cold", "warm"):
    row = rows[k]
    assert row["receipt"]["eligible"] == row["receipt"]["installed"] == 4
    assert row["receipt"]["rejected"] == 0 and row["exact_pixels"] is True
    assert 0 < row["receipt"]["frames"] <= 600
assert rows["warm"]["receipt"]["misses"] == 0 and rows["warm"]["unindexed_control_slots"] == 0
assert rows["close"]["retained_indexed"] == 0 and rows["close"]["state_unchanged"] is True
images = {}
for name in ("baseline", "baseline_repeat", "indexed", "warm_baseline", "warm_baseline_repeat", "warm"):
    with Image.open(out / f"engineer_android_{name}.png") as raw:
        assert raw.format == "PNG" and raw.size == (640, 400)
        img = raw.convert("RGBA")
    assert img.getchannel("A").getextrema() == (255, 255)
    assert any(lo != hi for lo, hi in img.convert("RGB").getextrema())
    images[name] = img.tobytes()
assert images["baseline"] == images["baseline_repeat"] == images["indexed"], "cold optimization raster drift"
assert images["warm_baseline"] == images["warm_baseline_repeat"] == images["warm"], "warm optimization raster drift"
cross_equal = images["baseline"] == images["warm_baseline"]
assert rows["warm"]["cross_generation_baseline_equal"] is cross_equal
cross_changed = sum(images["baseline"][i:i+4] != images["warm_baseline"][i:i+4] for i in range(0, len(images["baseline"]), 4))
print("Cross-generation unindexed baseline changed pixels:", cross_changed)
print("PASS real Android emulator: installed APK, 6 viewport captures, 4 same-generation exact comparisons and lifecycle")
PY
