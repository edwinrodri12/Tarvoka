#!/usr/bin/env bash
# Disposable QA APK only, never installs or clears the production package.
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.audioqa
APK="${1:?QA APK required}"
OUT="${2:?evidence directory required}"
MODE="${3:?originals or fixtures required}"
[[ "$MODE" == originals || "$MODE" == fixtures ]]
mkdir -p "$OUT"
AAPT="$ANDROID_HOME/build-tools/34.0.0/aapt"
"$AAPT" dump badging "$APK" > "$OUT/badging.txt"
grep -F "package: name='$PKG' " "$OUT/badging.txt"
ACTIVITY=$(sed -n "s/^launchable-activity: name='\([^']*\)'.*/\1/p" "$OUT/badging.txt")
[[ "$ACTIVITY" =~ ^[A-Za-z0-9_.]+$ ]]
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
# Refuse physical devices even if they expose x86_64. All data clearing is QA-only.
qemu="$(adb shell getprop ro.kernel.qemu | tr -d '\r')"
boot_qemu="$(adb shell getprop ro.boot.qemu | tr -d '\r')"
[[ "$qemu" == 1 || "$boot_qemu" == 1 ]]
printf '%s\n' "ro.kernel.qemu=$qemu" "ro.boot.qemu=$boot_qemu" > "$OUT/emulator_identity.txt"
adb install -r "$APK"
adb shell am force-stop "$PKG"
adb shell pm clear "$PKG" | grep -F Success
adb logcat -c
adb shell am start -W -n "$PKG/$ACTIVITY" > "$OUT/launch.txt"
PID=""
collect() {
  if [[ -n "$PID" ]]; then adb logcat -d --pid="$PID" -v brief > "$OUT/logcat.txt" 2>/dev/null || true; fi
  adb exec-out run-as "$PKG" cat files/ost43_android_receipt.json > "$OUT/receipt.json.tmp" 2>/dev/null && mv "$OUT/receipt.json.tmp" "$OUT/receipt.json" || true
}
trap collect EXIT
for _ in $(seq 1 30); do
  PID=$(adb shell pidof -s "$PKG" | tr -d '\r' || true)
  [[ "$PID" =~ ^[0-9]+$ ]] && break
  sleep 1
done
[[ "$PID" =~ ^[0-9]+$ ]]
wait_log() {
  local marker="$1"
  for _ in $(seq 1 90); do
    adb logcat -d --pid="$PID" -v brief > "$OUT/logcat.txt"
    if grep -Eq 'OST43_ANDROID_FAIL|OST43_ANDROID_CHECK:|SCRIPT ERROR:|FATAL EXCEPTION' "$OUT/logcat.txt"; then cat "$OUT/logcat.txt" >&2; return 1; fi
    [[ "$(adb shell pidof -s "$PKG" | tr -d '\r')" == "$PID" ]] || return 1
    if grep -Fq "$marker" "$OUT/logcat.txt"; then return 0; fi
    sleep 1
  done
  echo "Timeout waiting for $marker" >&2
  return 1
}
for phase in battle intro manual_pause; do
  wait_log "OST43_ANDROID_READY $phase"
  adb shell input keyevent KEYCODE_HOME
  wait_log "OST43_ANDROID_PAUSE $phase"
  sleep 2
  adb shell am start -W -n "$PKG/$ACTIVITY" >> "$OUT/launch.txt"
  wait_log "OST43_ANDROID_RESUMED $phase"
done
wait_log OST43_ANDROID_PASS
collect
sed -n -E 's/^.*(OST43_ANDROID_(READY|PAUSE|RESUMED) (battle|intro|manual_pause)).*$/\1/p' "$OUT/logcat.txt" > "$OUT/events.txt"
python3 tools/qa/verify_android_ost43_receipt.py "$OUT/receipt.json" "$OUT/events.txt" --mode "$MODE" | tee "$OUT/validation.txt"
adb exec-out screencap -p > "$OUT/final_screen.png"
test -s "$OUT/final_screen.png"
trap - EXIT
adb shell am force-stop "$PKG"
