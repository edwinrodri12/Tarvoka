#!/usr/bin/env bash
set -euo pipefail
PKG=com.edwinrodri12.tarvoka.updateqa
OUT=artifacts/android_update
mkdir -p "$OUT"
files=(tarvoka_battle_v1.json tarvoka_autosave_v1.json tarvoka_autosave_v1.json.bak tarvoka_display_preferences_v1.cfg)
collect() {
  adb logcat -d -v brief > "$OUT/final-logcat.txt" 2>/dev/null || true
}
trap collect EXIT
adb shell getprop ro.product.cpu.abilist > "$OUT/device_abis.txt"
grep -F x86_64 "$OUT/device_abis.txt"
adb shell getprop ro.build.version.sdk > "$OUT/device_sdk.txt"
adb shell getprop ro.build.type > "$OUT/device_build_type.txt"
adb shell getprop ro.debuggable > "$OUT/device_debuggable.txt"
adb version > "$OUT/adb-version.txt"
# This job must start with a fresh isolated QA package. Never clear or uninstall
# an existing package to manufacture successful persistence.
adb shell pm list packages "$PKG" > "$OUT/initial-packages.txt"
if grep -Fxq "package:$PKG" "$OUT/initial-packages.txt"; then
  echo 'Refusing preinstalled QA package' >&2
  exit 1
fi
version() {
  local stage="$1" expected="$2"
  adb shell dumpsys package "$PKG" > "$OUT/$stage-package.txt"
  grep -Eq "versionCode=$expected([[:space:]]|$)" "$OUT/$stage-package.txt"
}
snapshot() {
  local stage="$1"
  mkdir -p "$OUT/$stage"
  for name in "${files[@]}"; do
    adb exec-out run-as "$PKG" cat "files/$name" > "$OUT/$stage/$name"
    test -s "$OUT/$stage/$name"
  done
  (cd "$OUT/$stage" && sha256sum "${files[@]}") > "$OUT/$stage.sha256"
}
reject_install() {
  local stage="$1" apk="$2" error="$3" expected_version="$4" baseline="$5"
  # Exit status and the PackageManager's specific reason are both required.
  # Never add -d, uninstall, or clear app data to make the test pass.
  if adb install --no-incremental --no-streaming -r "$apk" > "$OUT/$stage-install.txt" 2>&1; then
    cat "$OUT/$stage-install.txt" >&2
    adb shell dumpsys package "$PKG" > "$OUT/$stage-unexpected-package.txt" || true
    snapshot "$stage-unexpected" || true
    echo "Unexpected successful incompatible installation: $stage" >&2
    return 1
  fi
  if ! grep -F "$error" "$OUT/$stage-install.txt"; then
    echo "Wrong installation rejection reason: $stage" >&2
    return 1
  fi
  version "$stage" "$expected_version"
  snapshot "$stage"
  cmp "$OUT/$baseline.sha256" "$OUT/$stage.sha256"
}
# Android says that it has booted before its home screen is there. An app
# opened in between never started: home came to the front, `monkey` said that
# all was well and nobody answered for three minutes. Three equal looks.
home_is_ready() {
  local line previous="" streak=0
  for _ in $(seq 1 45); do
    line=$(adb shell dumpsys window displays | grep -E '^[[:space:]]*mCurrentFocus=Window\{' | head -n 1 || true)
    if [[ -n "$line" && "$line" == "$previous" ]]; then
      streak=$((streak + 1))
    else
      streak=1
    fi
    previous="$line"
    if [[ -n "$line" && "$streak" -ge 3 ]]; then
      printf '%s\n' "$line" > "$OUT/home.txt"
      return 0
    fi
    sleep 2
  done
  echo 'EMULATOR_INFRASTRUCTURE_FAILURE: the home screen never settled' >&2
  return 1
}
launch() {
  local stage="$1" passed=0 component
  component=$(adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PKG" | tail -n 1 | tr -d '\r')
  case "$component" in "$PKG/"*) ;; *) echo "No launcher activity: $component" >&2; return 1;; esac
  adb logcat -c
  # Opened once: an app that does not start, or that falls, still fails.
  adb shell am start -W -n "$component" | tee "$OUT/$stage-launch.txt"
  grep -E '^Status: ok' "$OUT/$stage-launch.txt"
  for i in $(seq 1 90); do
    adb logcat -d -v brief > "$OUT/$stage-logcat.txt"
    if grep -Fq 'UPDATE_ANDROID_QA_FAIL' "$OUT/$stage-logcat.txt"; then
      grep -F 'UPDATE_ANDROID_QA_' "$OUT/$stage-logcat.txt" >&2
      return 1
    fi
    if grep -Fq "UPDATE_ANDROID_QA_PASS $stage" "$OUT/$stage-logcat.txt"; then
      passed=1
      break
    fi
    sleep 2
  done
  if test "$passed" -ne 1; then
    # Still a failure: this only leaves the reason in the log of the job.
    {
      echo "No answer from $stage after 180 s"
      echo "process: $(adb shell pidof "$PKG" || true)"
      adb shell dumpsys window | grep -E "mCurrentFocus|mFocusedApp" || true
      grep -Ei "godot|AndroidRuntime|FATAL|ANR in|lowmemorykiller|$PKG" "$OUT/$stage-logcat.txt" | tail -n 60 || true
    } >&2
    return 1
  fi
  if grep -Ei 'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|UPDATE_ANDROID_QA_CHECK:' "$OUT/$stage-logcat.txt"; then
    return 1
  fi
  adb exec-out run-as "$PKG" cat "files/update_qa_${stage}_receipt.json" > "$OUT/$stage-receipt.json"
  test -s "$OUT/$stage-receipt.json"
  adb shell am force-stop "$PKG"
}
adb install --no-incremental --no-streaming build/TARVOKA-update-qa-v1.apk | tee "$OUT/install-v1.txt"
grep -Fxq Success "$OUT/install-v1.txt"
version seed 1
home_is_ready
launch seed
snapshot seed
reject_install wrong-signer build/TARVOKA-update-qa-wrong-key.apk INSTALL_FAILED_UPDATE_INCOMPATIBLE 1 seed
# No clear/uninstall/downgrade flags: real Android PackageManager update.
adb install --no-incremental --no-streaming -r build/TARVOKA-update-qa-v2.apk | tee "$OUT/install-v2.txt"
grep -Fxq Success "$OUT/install-v2.txt"
version upgrade 2
snapshot before-launch
cmp "$OUT/seed.sha256" "$OUT/before-launch.sha256"
launch upgrade
snapshot upgrade
cmp "$OUT/seed/tarvoka_battle_v1.json" "$OUT/upgrade/tarvoka_battle_v1.json"
cmp "$OUT/seed/tarvoka_display_preferences_v1.cfg" "$OUT/upgrade/tarvoka_display_preferences_v1.cfg"
cmp "$OUT/seed/tarvoka_autosave_v1.json" "$OUT/upgrade/tarvoka_autosave_v1.json.bak"
if cmp -s "$OUT/seed/tarvoka_autosave_v1.json" "$OUT/upgrade/tarvoka_autosave_v1.json"; then
  echo 'No new committed autosave after upgrade' >&2
  exit 1
fi
launch relaunch
snapshot relaunch
cmp "$OUT/upgrade.sha256" "$OUT/relaunch.sha256"
reject_install downgrade build/TARVOKA-update-qa-v1.apk INSTALL_FAILED_VERSION_DOWNGRADE 2 relaunch
python3 - "$OUT" <<'PY'
import hashlib
import json
from pathlib import Path
import sys
out = Path(sys.argv[1])
for stage, phase in (("seed",1),("upgrade",2),("relaunch",2)):
    receipt = json.loads((out / f"{stage}-receipt.json").read_text())
    assert receipt["schema"] == 1 and receipt["stage"] == stage
    assert receipt["build_phase"] == phase and receipt["status"] == "PASS"
    assert receipt["runtime_os"] == "Android" and receipt["android_feature"] is True
    assert receipt["physical_phone"] is False and receipt["failures"] == []
    files = {p.name: hashlib.sha256(p.read_bytes()).hexdigest()
             for p in (out / stage).iterdir() if p.is_file()}
    assert len(files) == 4 and files == receipt["hashes"], (stage, files)
print("PASS Android emulator update: two versions, four unchanged prelaunch files, legal action and exact relaunch")
print("PASS Android emulator rejection: wrong signer and downgrade rejected; player data unchanged")
PY
