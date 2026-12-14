"""Run the actual host script against a simulated ADB, never a real device."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
PKG = "com.edwinrodri12.tarvoka.playableqa"
MOCK = r'''#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$QA_STATE/trace"
pkg=com.edwinrodri12.tarvoka.playableqa
case "$*" in
  'shell getprop ro.kernel.qemu') [[ "$QA_MODE" != physical ]] && echo 1 || echo 0 ;;
  'shell getprop ro.boot.qemu') echo 0 ;;
  'shell getprop ro.product.cpu.abilist') if [[ "$QA_MODE" == wrong_abi ]]; then echo not_x86_64; else echo x86_64; fi ;;
  'shell getprop ro.build.version.sdk') if [[ "$QA_MODE" == wrong_sdk ]]; then echo 34; elif [[ "$QA_MODE" == api36 ]]; then echo 36; else echo 33; fi ;;
  'shell pm list packages '*) if [[ "$QA_MODE" == preinstalled ]]; then echo "package:$pkg"; fi ;;
  'install '*) echo Success ;;
  'shell cmd package resolve-activity '*)
    if [[ "$QA_MODE" == wrong_launcher ]]; then echo wrong.package/GodotApp; else echo "$pkg/GodotApp"; fi ;;
  'shell settings put secure immersive_mode_confirmations confirmed') ;;
  'shell settings get secure immersive_mode_confirmations')
    if [[ "$QA_MODE" == unconfirmed ]]; then echo null; else echo confirmed; fi ;;
  'shell dumpsys window displays')
    pid=$(cat "$QA_STATE/pid")
    if [[ "$pid" == 0 ]]; then
      if [[ "$QA_MODE" == external_anr_preflight ]]; then
        echo 'mCurrentFocus=Window{2 u0 Application Not Responding: com.google.android.apps.nexuslauncher}'
      else echo 'mCurrentFocus=Window{1 u0 com.android.launcher/.Home}'; fi
    elif [[ "$QA_MODE" == external_anr_launch ]]; then
      echo 'mCurrentFocus=Window{2 u0 Application Not Responding: com.google.android.apps.nexuslauncher}'
    elif [[ "$QA_MODE" == game_anr_launch ]]; then
      echo "mCurrentFocus=Window{2 u0 Application Not Responding: $pkg}"
    elif [[ "$QA_MODE" == transient_focus && ! -f "$QA_STATE/focus_seen" ]]; then
      touch "$QA_STATE/focus_seen"; echo 'mCurrentFocus=null'
    elif [[ "$QA_MODE" == wrong_focus || ( "$QA_MODE" == late_focus_loss && $(cat "$QA_STATE/captures") -gt 0 ) ]]; then
      echo 'mCurrentFocus=Window{1 u0 com.android.systemui/Dialog}'
    else echo "mCurrentFocus=Window{1 u0 $pkg/GodotApp}"; fi ;;
  'shell dumpsys window windows')
    echo "Window #9 Window{1 u0 $pkg/GodotApp}:"
    if [[ "$QA_MODE" == immersive_overlay ]]; then echo 'Window{2 u0 ImmersiveModeConfirmation}'; fi ;;
  'shell cmd connectivity airplane-mode enable'|'shell svc wifi disable'|'shell svc data disable') ;;
  'shell cmd connectivity airplane-mode')
    if [[ "$QA_MODE" == airplane_disabled ]]; then echo disabled; else echo enabled; fi
    if [[ "$QA_MODE" == adb_failure ]]; then exit 9; fi ;;
  'shell settings get global wifi_on') if [[ "$QA_MODE" == wifi_enabled ]]; then echo 1; else echo 0; fi ;;
  'shell dumpsys connectivity')
    count=$(cat "$QA_STATE/count")
    case "$QA_MODE" in
      connected) echo 'Active default network: 123' ;;
      missing_network) echo 'Connectivity state unavailable' ;;
      duplicate_network) printf '%s\n' 'Active default network: none' 'Active default network: 123' ;;
      reconnect) if (( count > 0 )); then echo 'Active default network: 123'; else echo 'Active default network: none'; fi ;;
      *) echo '  Active default network: none' ;;
    esac ;;
  'shell am start '*)
    count=$(cat "$QA_STATE/count"); pid=$(cat "$QA_STATE/pid")
    if [[ "$pid" == 0 || ( "$QA_MODE" == restart_on_resume && "$count" == 1 ) ]]; then
      echo "$((100 + count))" > "$QA_STATE/pid"
    fi
    echo "$((count + 1))" > "$QA_STATE/count"; echo 1 > "$QA_STATE/foreground"; echo 'Status: ok' ;;
  'shell input keyevent KEYCODE_HOME') if [[ "$QA_MODE" != no_background ]]; then echo 0 > "$QA_STATE/foreground"; fi ;;
  'shell am force-stop '*) echo 0 > "$QA_STATE/pid"; echo 0 > "$QA_STATE/foreground" ;;
  'shell dumpsys activity activities')
    if [[ $(cat "$QA_STATE/foreground") == 1 ]]; then echo "mResumedActivity: ActivityRecord $pkg/GodotApp"; else echo 'mResumedActivity: ActivityRecord com.android.launcher/.Home'; fi ;;
  'shell pidof '*) pid=$(cat "$QA_STATE/pid"); if [[ "$pid" == 0 ]]; then
    if [[ "$QA_MODE" == stop_adb_failure ]]; then exit 2; fi
    if [[ "$QA_MODE" == stop_adb_stderr ]]; then echo "error: device offline" >&2; exit 1; fi
    exit 1; fi; echo "$pid" ;;
  'exec-out screencap -p')
    captures=$(cat "$QA_STATE/captures"); echo "$((captures + 1))" > "$QA_STATE/captures"
    if [[ "$QA_MODE" == pid_during_capture ]]; then echo 999 > "$QA_STATE/pid"; fi
    if [[ "$QA_MODE" == blank || ( "$QA_MODE" == transient_blank && "$captures" == 0 ) ]]; then cat "$QA_BLANK"; else cat "$QA_IMAGE"; fi ;;
  'shell dumpsys meminfo '*|'shell dumpsys gfxinfo '*) echo 'mock diagnostics' ;;
  'logcat '*)
    if [[ "$QA_MODE" == runtime_error && "$*" == *--pid=* ]]; then echo 'SCRIPT ERROR: fixture'; fi
    if [[ "$QA_MODE" == anr && "$*" == *events* ]]; then echo "am_anr: $pkg"; fi
    if [[ "$*" == *events* ]]; then
      if [[ "$QA_MODE" == late_anr && $(grep -c 'logcat -d -b events' "$QA_STATE/trace") == 2 ]]; then echo "am_anr: $pkg"; fi
      if [[ "$QA_MODE" == final_events_failure && $(grep -c 'logcat -d -b events' "$QA_STATE/trace") == 2 ]]; then exit 2; fi
    fi
    if [[ "$*" == *--pid=* ]]; then
      count=$(grep -c "logcat -d --pid=$(cat "$QA_STATE/pid") -v brief" "$QA_STATE/trace" || true)
      if [[ "$QA_MODE" == late_runtime && $(cat "$QA_STATE/count") == 3 && "$count" == 2 ]]; then echo 'SCRIPT ERROR: final'; fi
      if [[ "$QA_MODE" == pre_stop_runtime && $(cat "$QA_STATE/count") == 2 && "$count" == 3 ]]; then echo 'SCRIPT ERROR: pre-stop'; fi
    fi ;;
  *) echo "Unexpected mocked ADB command: $*" >&2; exit 88 ;;
esac
'''


class HostFixtures(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="tarvoka-offline-host-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        binary = self.root / "bin"
        binary.mkdir()
        # Accelerate only this simulated subprocess, not production readiness.
        # The real Python helper/CLI still runs, with its attempt count bound.
        fast_python = """#!/bin/sh
if [ "$1" = "-" ]; then exec "$QA_PYTHON" "$@"; fi
exec "$QA_PYTHON" -c 'import runpy, sys, time; time.sleep=lambda seconds: None; sys.argv=sys.argv[1:]; runpy.run_path(sys.argv[0], run_name="__main__")' "$@"
"""
        for name, content in (("adb", MOCK), ("sleep", "#!/bin/sh\nexit 0\n"), ("python3", fast_python)):
            path = binary / name
            path.write_text(content)
            path.chmod(0o755)
        state = self.root / "state"
        state.mkdir()
        for name in ("pid", "count", "foreground", "captures"):
            (state / name).write_text("0\n")
        self.trace = state / "trace"
        self.out = self.root / "artifacts/android_playable"
        tools = self.root / "tools/qa"
        tools.mkdir(parents=True)
        for name in ("check_android_playable_frames.py", "android_qa_focus.py"):
            shutil.copyfile(HERE / name, tools / name)
        image = Image.new("RGB", (2280, 1080), (12, 20, 28))
        draw = ImageDraw.Draw(image)
        for y in range(0, 1080, 32):
            for x in range(0, 2280, 48):
                shade = 25 + (x * 7 + y * 3) % 160
                draw.rectangle((x, y, x + 28, y + 22), fill=(shade, shade // 2, 180 - shade // 2))
        good = self.root / "pattern.png"
        blank = self.root / "blank.png"
        image.save(good)
        Image.new("RGB", image.size, "black").save(blank)
        self.env = dict(os.environ, PATH=str(binary) + os.pathsep + os.environ["PATH"],
                        QA_STATE=str(state), QA_IMAGE=str(good), QA_BLANK=str(blank),
                        QA_PYTHON=sys.executable)

    def run_case(self, mode, expected=None, *, expected_sdk="33", success=None):
        if success is None:
            success = mode in ("ok", "transient_blank", "transient_focus")
        result = subprocess.run(["bash", str(HERE / "android_playable_smoke.sh")],
                                cwd=self.root, env=dict(self.env, QA_MODE=mode,TARVOKA_QA_EXPECTED_SDK=expected_sdk),
                                capture_output=True, text=True, timeout=30)
        log = result.stdout + result.stderr
        self.assertEqual(result.returncode == 0, success, log)
        self.assertNotIn("Unexpected mocked ADB command", log)
        if expected:
            self.assertIn(expected, log)
        self.assertEqual("PASS Android offline lifecycle" in log, success, log)
        self.assertEqual("PASS Android playable lifecycle" in log, success, log)
        return self.trace.read_text()

    def test_valid_offline_lifecycle(self):
        trace = self.run_case("ok")
        self.assertIn("shell svc data disable", trace)
        self.assertEqual(trace.count("shell dumpsys connectivity\n"), 8)
        for stage in ("launch", "resume", "relaunch"):
            self.assertIn("mock diagnostics", (self.out / f"{stage}-meminfo.txt").read_text())
            self.assertIn("mock diagnostics", (self.out / f"{stage}-gfxinfo.txt").read_text())
        self.assertTrue((self.out / "frame-receipt.json").exists())
        self.assertEqual((self.out / "stopped-pid-status.txt").read_text().strip(), "1")
        self.assertEqual((self.out / "final-pid.txt").read_bytes(), (self.out / "relaunch-pid.txt").read_bytes())
        self.assertEqual(trace.count("logcat -d -b events -v brief\n"), 2)
        for name in ("final-logcat.txt", "final-events.txt", "final-process-logcat.txt", "pre-stop-process-logcat.txt"):
            self.assertTrue((self.out / name).is_file())

    def test_physical_refused_before_network_changes(self):
        trace = self.run_case("physical")
        self.assertNotIn("airplane-mode enable", trace)
        self.assertNotIn("install ", trace)

    def test_wrong_sdk_refused_before_install(self):
        trace = self.run_case("wrong_sdk", "Refusing non-API-33")
        self.assertNotIn("install ", trace)
        self.assertNotIn("airplane-mode enable", trace)
        self.assertNotIn("logcat", trace)

    def test_api36_requires_opt_in(self):
        trace=self.run_case("api36","Refusing non-API-33")
        self.assertNotIn("install ",trace)

    def test_api36_exact_opt_in(self):
        trace=self.run_case("api36",expected_sdk="36",success=True)
        self.assertIn("install ",trace)
        self.assertEqual((self.out/"device-sdk.txt").read_text().strip(),"36")

    def test_api33_not_accepted_for_api36(self):
        trace=self.run_case("ok","Refusing non-API-36",expected_sdk="36",success=False)
        self.assertNotIn("install ",trace)

    def test_wrong_abi_refused_before_install(self):
        trace = self.run_case("wrong_abi", "Refusing non-x86_64")
        self.assertNotIn("install ", trace)
        self.assertNotIn("airplane-mode enable", trace)
        self.assertNotIn("logcat", trace)

    def test_stale_evidence_refused_before_adb(self):
        self.out.mkdir(parents=True)
        (self.out / "launch.png").write_bytes(b"previous attempt")
        result = subprocess.run(["bash", str(HERE / "android_playable_smoke.sh")],
                                cwd=self.root, env=dict(self.env, QA_MODE="ok"),
                                capture_output=True, text=True, timeout=30)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Refusing nonempty lifecycle evidence directory", result.stderr)
        self.assertFalse(self.trace.exists())
        self.assertEqual((self.out / "launch.png").read_bytes(), b"previous attempt")

    def test_preinstalled(self):
        self.run_case("preinstalled", "Refusing a previously installed")

    def test_wrong_launcher(self):
        self.run_case("wrong_launcher", "Launcher resolution failed")

    def test_airplane_disabled(self):
        self.run_case("airplane_disabled", "Could not establish offline")

    def test_wifi_enabled(self):
        self.run_case("wifi_enabled", "Could not establish offline")

    def test_connected(self):
        self.run_case("connected", "Could not establish offline")

    def test_missing_network(self):
        self.run_case("missing_network", "Could not establish offline")

    def test_duplicate_network(self):
        self.run_case("duplicate_network", "Could not establish offline")

    def test_adb_failure_with_valid_looking_stdout(self):
        self.run_case("adb_failure", "Could not establish offline")

    def test_reconnect_after_launch(self):
        self.run_case("reconnect")
        self.assertFalse((self.out / "launch.png").exists())

    def test_unconfirmed_immersive_mode(self):
        self.run_case("unconfirmed")

    def test_transient_focus_waits_without_relaunch(self):
        trace = self.run_case("transient_focus")
        self.assertEqual(trace.count("shell am start "), 3)
        self.assertTrue((self.out / "launch-focus-attempt-02.txt").exists())
        self.assertIn("mCurrentFocus=null", (self.out / "launch-focus-attempt-01.txt").read_text())

    def test_external_launcher_anr_before_launch(self):
        trace = self.run_case("external_anr_preflight", "EMULATOR_INFRASTRUCTURE_FAILURE")
        self.assertNotIn("shell am start", trace)
        self.assertTrue((self.out / "preflight-focus-failure.png").exists())

    def test_external_launcher_anr_after_launch(self):
        trace = self.run_case("external_anr_launch", "EMULATOR_INFRASTRUCTURE_FAILURE")
        self.assertEqual(trace.count("shell am start "), 1)
        self.assertNotIn("KEYCODE_HOME", trace)

    def test_game_anr_is_not_infrastructure(self):
        trace = self.run_case("game_anr_launch", "TARVOKA_RUNTIME_FAILURE")
        self.assertEqual(trace.count("shell am start "), 1)
        self.assertFalse((self.out / "launch.png").exists())

    def test_wrong_window_focus(self):
        self.run_case("wrong_focus", "Game window focus not confirmed")
        self.assertFalse((self.out / "launch.png").exists())
        self.assertTrue((self.out / "launch-focus-failure.png").exists())

    def test_immersive_overlay(self):
        self.run_case("immersive_overlay", "Immersive confirmation obstructs")
        self.assertFalse((self.out / "launch.png").exists())

    def test_no_background(self):
        self.run_case("no_background", "Home key did not move")

    def test_process_restarted(self):
        self.run_case("restart_on_resume")

    def test_runtime_error(self):
        self.run_case("runtime_error", "Runtime error")

    def test_blank_frame(self):
        trace = self.run_case("blank", "Surface did not become ready within bound")
        self.assertNotIn("KEYCODE_HOME", trace)
        self.assertFalse((self.out / "launch.png").exists())

    def test_transient_black_before_readiness(self):
        trace = self.run_case("transient_blank")
        self.assertEqual(trace.count("exec-out screencap -p\n"), 7)

    def test_process_changed_during_capture(self):
        self.run_case("pid_during_capture", "Process changed during capture")
        self.assertFalse((self.out / "launch.png").exists())

    def test_focus_lost_after_readiness(self):
        trace = self.run_case("late_focus_loss")
        self.assertNotIn("KEYCODE_HOME", trace)

    def test_anr(self):
        self.run_case("anr", "Android reported crash or ANR")

    def test_late_anr(self):
        self.run_case("late_anr", "Android reported crash or ANR at final boundary")
        self.assertIn("am_anr", (self.out / "final-events.txt").read_text())

    def test_final_events_failure(self):
        self.run_case("final_events_failure")
        self.assertTrue((self.out / "final-events.txt").exists())

    def test_late_runtime(self):
        self.run_case("late_runtime", "Runtime error at final boundary")

    def test_pre_stop_runtime(self):
        self.run_case("pre_stop_runtime", "Runtime error before cold stop")

    def test_stop_adb_failure(self):
        trace = self.run_case("stop_adb_failure", "Force-stop absence not confirmed")
        self.assertEqual(trace.count("shell am start "), 2)
        self.assertEqual((self.out / "stopped-pid-status.txt").read_text().strip(), "2")

    def test_stop_adb_stderr(self):
        trace = self.run_case("stop_adb_stderr", "Force-stop absence not confirmed")
        self.assertEqual(trace.count("shell am start "), 2)
        self.assertEqual((self.out / "stopped-pid-status.txt").read_text().strip(), "1")
        self.assertIn("device offline", (self.out / "stopped-pid-stderr.txt").read_text())


if __name__ == "__main__":
    unittest.main(verbosity=2)
