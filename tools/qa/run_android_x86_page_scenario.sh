#!/usr/bin/env bash
# One fresh GitHub-hosted x86_64 emulator per scenario. Never a user device.
set -euo pipefail
fail() { printf 'Page trial refused: %s\n' "$*" >&2; exit 2; }
[[ $# == 5 ]] || fail 'usage: scenario apk reference expected-apk-sha256 evidence-dir'
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted ]] || fail 'requires disposable GitHub-hosted CI'
[[ -n ${RUNNER_TEMP:-} && -d $RUNNER_TEMP && -n ${ANDROID_HOME:-} && -d $ANDROID_HOME ]] || fail 'missing runner or SDK directory'
[[ -z ${ANDROID_SERIAL:-} ]] || fail 'refusing a preselected device'
scenario=$1; apk=$2; reference=$3; pin=$4; out=$5
release=0; guest_memory=4096; recovery_mode=""
case "$scenario" in
  release-16k-headroom) page=16384; tag=google_apis_ps16k; release=1; guest_memory=6144; recovery_mode=headroom ;;
  release-16k-process-loss) page=16384; tag=google_apis_ps16k; release=1; guest_memory=6144; recovery_mode=process-loss ;;
  release-4k) page=4096; tag=google_apis; release=1 ;;
  release-16k) page=16384; tag=google_apis_ps16k; release=1 ;;
  control-4k|backport-4k) page=4096; tag=google_apis ;;
  backport-16k) page=16384; tag=google_apis_ps16k ;;
  *) fail 'unknown scenario' ;;
esac
[[ -f $apk && -f $reference && $pin =~ ^[0-9a-f]{64}$ ]] || fail 'missing input or invalid SHA-256'
[[ $(sha256sum "$apk" | cut -d' ' -f1) == "$pin" ]] || fail 'APK SHA-256 differs from trusted receipt'
[[ $(sha256sum "$reference" | cut -d' ' -f1) == 1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5 ]] || fail 'reference SHA-256 mismatch'
[[ ! -e $out && -d $(dirname "$out") ]] || fail 'evidence directory must be fresh'
[[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]] || fail 'KVM unavailable'
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
sdkmanager="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
avdmanager="$ANDROID_HOME/cmdline-tools/latest/bin/avdmanager"
adb="$ANDROID_HOME/platform-tools/adb"
emulator="$ANDROID_HOME/emulator/emulator"
for tool in "$sdkmanager" "$avdmanager" "$adb" "$emulator"; do [[ -x $tool ]] || fail "missing SDK tool: $tool"; done
export PATH="$ANDROID_HOME/platform-tools:$PATH"
mkdir "$out"
"$adb" devices > "$out/devices-before.txt"
[[ $(sed '1d;/^[[:space:]]*$/d' "$out/devices-before.txt" | wc -l) == 0 ]] || fail 'existing adb device'
work=$(mktemp -d "$RUNNER_TEMP/tarvoka-x86-page.XXXXXX")
export ANDROID_AVD_HOME="$work/avd"
mkdir "$ANDROID_AVD_HOME"
image="system-images;android-36;$tag;x86_64"
printf '%s\n' "$image" > "$out/system-image.txt"
"$sdkmanager" --install "$image" 2>&1 | tee "$out/sdk-install.log"
cp "$ANDROID_HOME/system-images/android-36/$tag/x86_64/source.properties" "$out/image-source.properties"
"$emulator" -version > "$out/emulator-version.txt" 2>&1
printf 'no\n' | "$avdmanager" create avd -n tarvoka_page_trial --package "$image" --device pixel_4 > "$out/avd-create.log" 2>&1
"$adb" devices > "$out/devices-prelaunch.txt"
[[ $(sed '1d;/^[[:space:]]*$/d' "$out/devices-prelaunch.txt" | wc -l) == 0 ]] || fail 'device appeared before launch'
free -m > "$out/host-memory-before.txt"
"$emulator" -port 5554 -avd tarvoka_page_trial -memory "$guest_memory" -accel on -no-window -gpu lavapipe -no-snapshot -noaudio -no-boot-anim > "$out/emulator.log" 2>&1 &
emulator_pid=$!
cleanup() {
  if kill -0 "$emulator_pid" 2>/dev/null; then kill "$emulator_pid" || true; fi
  wait "$emulator_pid" 2>/dev/null || true
}
trap cleanup EXIT
export ANDROID_SERIAL=emulator-5554
A=("$adb" -s "$ANDROID_SERIAL")
timeout 360s "${A[@]}" wait-for-device
booted=0
for ((i=0;i<120;i++)); do
  kill -0 "$emulator_pid" 2>/dev/null || fail 'emulator process exited'
  if [[ $("${A[@]}" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r') == 1 ]]; then booted=1; break; fi
  sleep 3
done
[[ $booted == 1 ]] || fail 'emulator boot timeout'
read_prop() { "${A[@]}" shell getprop "$1" | tr -d '\r'; }
[[ $("${A[@]}" get-serialno) == "$ANDROID_SERIAL" && $(read_prop ro.build.version.sdk) == 36 ]] || fail 'wrong serial or API'
[[ $(read_prop ro.kernel.qemu) == 1 || $(read_prop ro.boot.qemu) == 1 ]] || fail 'not an emulator'
[[ $("${A[@]}" shell uname -m | tr -d '\r') == x86_64 && $("${A[@]}" shell getconf PAGE_SIZE | tr -d '\r') == "$page" ]] || fail 'wrong native kernel architecture/page size'
if [[ $page == 16384 ]]; then
  "${A[@]}" root | tee "$out/adb-root.log"
  timeout 60s "${A[@]}" wait-for-device
  [[ $("${A[@]}" shell id -u | tr -d '\r') == 0 && $(read_prop ro.build.version.sdk) == 36 && $("${A[@]}" shell getconf PAGE_SIZE | tr -d '\r') == 16384 ]] || fail 'cannot safely disable compatibility mode'
  "${A[@]}" shell setprop bionic.linker.16kb.app_compat.enabled false
  "${A[@]}" shell setprop pm.16kb.app_compat.disabled true
  "${A[@]}" unroot | tee "$out/adb-unroot.log"
  timeout 60s "${A[@]}" wait-for-device
fi
if [[ $release == 1 ]]; then
  # The guest is fresh, local, userdebug and contains no user data.
  [[ $(read_prop ro.debuggable) == 1 ]] || fail 'release observation requires userdebug emulator'
  "${A[@]}" root | tee "$out/release-adb-root.log"
  timeout 60s "${A[@]}" wait-for-device
  [[ $("${A[@]}" shell id -u | tr -d '\r') == 0 && $("${A[@]}" get-serialno) == "$ANDROID_SERIAL" && $(read_prop ro.build.version.sdk) == 36 && $("${A[@]}" shell getconf PAGE_SIZE | tr -d '\r') == "$page" ]] || fail 'wrong disposable release observer identity'
fi
# Recheck all device fields and clean package inventory before touching settings.
PYTHONPATH="$root/tools/qa" python3 - "$page" "$release" <<'PY' > "$out/device-preflight.json"
import json,os,subprocess,sys
from android_x86_page_device import DeviceContract, PACKAGE, RELEASE
contract=DeviceContract(os.environ['ANDROID_SERIAL'],36,int(sys.argv[1]),RELEASE if sys.argv[2]=='1' else PACKAGE)
def query(*args):
    return subprocess.check_output(['adb','-s',contract.serial,*args],timeout=30,text=True).strip()
row=contract.inspect(query)
contract.ensure_clean(query)
print(json.dumps(row,indent=2))
PY
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do
  "${A[@]}" shell settings put global "$scale" 0
 done
"${A[@]}" shell wm size > "$out/display-size.txt"
grep -Fx 'Physical size: 1080x2280' "$out/display-size.txt" || fail 'unexpected emulator viewport'
"${A[@]}" shell wm density > "$out/display-density.txt"
"${A[@]}" shell cat /proc/meminfo > "$out/guest-memory-before.txt"
printf '%s\n' "$guest_memory" > "$out/requested-memory-mib.txt"
if [[ -n $recovery_mode ]]; then
  awk '$1=="MemTotal:" && $2>=5767168 {good=1} END{exit !good}' "$out/guest-memory-before.txt" || fail '6GiB-class guest memory not available'
fi
"${A[@]}" shell input keyevent 82
# Existing battle harness retains its visual/save checks and verifies installed SHA.
extra=()
if [[ $release == 1 ]]; then extra+=(--release-emulator); fi
if [[ -n $recovery_mode ]]; then extra+=(--release-recovery-mode "$recovery_mode"); fi
python3 "$root/tools/qa/android_active_battle_lifecycle.py" "$apk" "$reference" "$out/battle" --experimental-sdk 36 --experimental-page-size "$page" "${extra[@]}" 2>&1 | tee "$out/battle.log"
python3 - "$out/battle/active-battle-receipt.json" "$pin" "$page" "$release" "$recovery_mode" <<'PY'
import json,sys
from pathlib import Path
row=json.loads(Path(sys.argv[1]).read_text())
if row.get('status')!='PASS' or row.get('apk_sha256')!=sys.argv[2] or row.get('page_size_trial',{}).get('after',{}).get('page_size')!=sys.argv[3]:
    raise SystemExit('Missing exact experimental battle PASS receipt')
if sys.argv[4]=='1' and row.get('release_observer',{}).get('status')!='PASS':
    raise SystemExit('Missing genuine nondebuggable release observer proof')
mode=sys.argv[5]
if mode and row.get('release_mode')!=mode:
    raise SystemExit('Missing exact recovery scenario')
if mode=='process-loss' and (row.get('process_loss_trial',{}).get('status')!='PASS' or row['process_loss_trial']['restarted_pid']==row['original_pid']):
    raise SystemExit('Missing deliberate distinct process-loss proof')
if mode!='process-loss' and 'process_loss_trial' in row:
    raise SystemExit('Process-loss proof cannot satisfy same-PID scenario')
PY
