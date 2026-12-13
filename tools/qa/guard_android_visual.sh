#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.guardvisualqa
OUT=artifacts/android_guard_visual
mkdir -p "$OUT/runtime/tactical"
# This disposable run owns only its known outputs. Never retain an old PASS
# or stale partial frame if a new attempt fails before launching the app.
rm -f "$OUT/independent-audit.json" "$OUT/independent-audit.json.part" "$OUT/independent-audit.failed.txt" "$OUT/device-screen.png" "$OUT/device-screen.png.part" "$OUT/runtime-logcat.txt" "$OUT/runtime-logcat.txt.part" "$OUT/final-logcat.txt"
rm -f "$OUT/independent-audit.stderr.txt" "$OUT/final-logcat.txt.part" "$OUT/device_abis.txt" "$OUT/device_sdk.txt" "$OUT/initial-packages.txt" "$OUT/install.txt" "$OUT/launch.txt" "$OUT/startup.txt"
rm -f "$OUT/runtime/receipt.json" "$OUT/runtime/receipt.json.part" "$OUT/runtime/"*.png "$OUT/runtime/"*.png.part
rm -f "$OUT/runtime/tactical/"*.png "$OUT/runtime/tactical/"*.png.part
: > "$OUT/collected.txt"
: > "$OUT/missing.txt"
: > "$OUT/collection-errors.txt"
: > "$OUT/poll-errors.txt"
installed=0
cleanup() {
  local result=$?
  trap - EXIT
  # Preserve the original result even if the emulator has disconnected.
  timeout --kill-after=2s 15s adb logcat -d -v brief > "$OUT/final-logcat.txt.part" 2>> "$OUT/poll-errors.txt" && mv "$OUT/final-logcat.txt.part" "$OUT/final-logcat.txt" || rm -f "$OUT/final-logcat.txt.part"
  if [ "$installed" -eq 1 ]; then
    timeout --kill-after=2s 15s adb shell am force-stop "$PKG" >> "$OUT/cleanup.txt" 2>&1 || true
  fi
  exit "$result"
}
trap cleanup EXIT
: > "$OUT/cleanup.txt"
timeout --kill-after=2s 15s adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
timeout --kill-after=2s 15s adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
grep -Ex '33[[:space:]]*' "$OUT/device_sdk.txt"
timeout --kill-after=2s 15s adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then exit 1; fi
timeout --kill-after=2s 120s adb install build/TARVOKA-guard-visual-qa.apk | tee "$OUT/install.txt"
grep -Fxq Success "$OUT/install.txt"
installed=1
# A failed preparation must not accept an old PASS marker. Do not launch
# until logcat was cleared; still collect whatever the fresh install contains.
launch_ok=0
: > "$OUT/startup.txt"
if timeout --kill-after=2s 15s adb shell settings put secure immersive_mode_confirmations confirmed >> "$OUT/startup.txt" 2>&1 && timeout --kill-after=2s 15s adb logcat -c >> "$OUT/startup.txt" 2>&1; then
  if timeout --kill-after=2s 30s adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.txt" 2>> "$OUT/poll-errors.txt"; then
    launch_ok=1
  fi
else
  printf 'device preparation failed; launch skipped\n' >> "$OUT/startup.txt"
fi
passed=0
poll_failures=0
# Overall wall-clock bound plus per-command bound; never discard the last
# complete log merely because the next ADB request was interrupted.
deadline=$((SECONDS+420))
if [ "$launch_ok" -eq 1 ]; then
  while [ "$SECONDS" -lt "$deadline" ]; do
    if timeout --kill-after=2s 15s adb logcat -d -v brief > "$OUT/runtime-logcat.txt.part" 2>> "$OUT/poll-errors.txt"; then
      mv "$OUT/runtime-logcat.txt.part" "$OUT/runtime-logcat.txt"
      poll_failures=0
      if grep -Fq GUARD_ANDROID_VISUAL_FAIL "$OUT/runtime-logcat.txt"; then break; fi
      if grep -Fq GUARD_ANDROID_VISUAL_PASS "$OUT/runtime-logcat.txt"; then passed=1; break; fi
    else
      rm -f "$OUT/runtime-logcat.txt.part"
      poll_failures=$((poll_failures+1))
      printf 'logcat failure %s\n' "$poll_failures" >> "$OUT/poll-errors.txt"
      if [ "$poll_failures" -ge 3 ]; then break; fi
    fi
    sleep 1
  done
fi
# Preserve all available evidence before enforcing the pass condition.
collect_failed=0
# Keep time for uploading partial evidence even after a sustained transport
# failure. Mark every skipped file missing instead of silently truncating.
collection_limit="${TARVOKA_QA_COLLECTION_SECONDS:-360}"
[[ "$collection_limit" =~ ^[1-9][0-9]{0,3}$ ]] && [ "$collection_limit" -le 3600 ] || exit 1
collection_deadline=$((SECONDS+collection_limit))
collection_deadline_hit=0
bounded_collect() {
  local remaining=$((collection_deadline-SECONDS))
  if [ "$remaining" -le 0 ]; then
    if [ "$collection_deadline_hit" -eq 0 ]; then
      printf 'collection deadline reached\n' >&2
      collection_deadline_hit=1
    fi
    return 124
  fi
  if [ "$remaining" -gt 15 ]; then remaining=15; fi
  timeout --kill-after=2s "${remaining}s" adb "$@"
}
collect_runtime() {
  local name="$1" dest="$OUT/runtime/$1"
  rm -f "$dest" "$dest.part"
  if bounded_collect exec-out run-as "$PKG" cat "files/guard-android-visual/$name" > "$dest.part" 2>> "$OUT/collection-errors.txt" && test -s "$dest.part"; then
    mv "$dest.part" "$dest"
    printf '%s\n' "$name" >> "$OUT/collected.txt"
  else
    rm -f "$dest.part"
    printf '%s\n' "$name" >> "$OUT/missing.txt"
    collect_failed=1
  fi
}
if bounded_collect exec-out screencap -p > "$OUT/device-screen.png.part" 2>> "$OUT/collection-errors.txt" && test -s "$OUT/device-screen.png.part"; then
  mv "$OUT/device-screen.png.part" "$OUT/device-screen.png"
else
  rm -f "$OUT/device-screen.png.part"
  printf '%s\n' 'device-screen.png' >> "$OUT/missing.txt"
  collect_failed=1
fi
collect_runtime receipt.json
for i in $(seq 0 7); do
  for state in original candidate warm restored warm_again arm mixed_full mixed_restored final terminal_attack terminal_fallen terminal_late terminal_recovered; do
    collect_runtime "f${i}_${state}.png"
  done
done
for name in eight_original.png eight_candidate.png eight_restored.png; do
  collect_runtime "$name"
done
for state in original active restored reactivated final peer selected selected_restored; do
  collect_runtime "tactical/map_${state}.png"
done
test "$launch_ok" -eq 1
test "$passed" -eq 1
if grep -Ei 'SCRIPT ERROR:|Parse Error:|Assertion failed|GUARD_ANDROID_CHECK:' "$OUT/runtime-logcat.txt"; then exit 1; fi
test "$collect_failed" -eq 0
# Publish a success receipt only after the independent audit exits cleanly.
if python3 -B tools/review_guard_android_visual.py "$OUT" --commit "$(cat "$OUT/source_commit.txt")" --apk build/TARVOKA-guard-visual-qa.apk > "$OUT/independent-audit.json.part" 2> "$OUT/independent-audit.stderr.txt"; then
  mv "$OUT/independent-audit.json.part" "$OUT/independent-audit.json"
  cat "$OUT/independent-audit.json"
else
  audit_status=$?
  mv "$OUT/independent-audit.json.part" "$OUT/independent-audit.failed.txt"
  printf '\nAudit exit status: %s\n' "$audit_status" >> "$OUT/independent-audit.failed.txt"
  cat "$OUT/independent-audit.stderr.txt" >&2
  exit "$audit_status"
fi
