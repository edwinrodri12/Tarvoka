"""Exercise the actual three-cycle host with simulated ADB, never Android."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image, ImageDraw
from check_android_menu_identity import TEMPLATES, unpack_mask
from check_android_menu_tap import replay, replay_system_back
from audit_android_lifecycle_artifacts import APK, audit_mode

HERE = Path(__file__).resolve().parent
MOCK = r'''#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$QA_STATE/trace"
pkg=com.edwinrodri12.tarvoka.playableqa
case "$*" in
  'shell getprop ro.kernel.qemu') echo 1 ;;
  'shell getprop ro.boot.qemu') echo 0 ;;
  'shell getprop ro.product.cpu.abilist') echo x86_64 ;;
  'shell getprop ro.build.version.sdk') echo 33 ;;
  'shell pm list packages '*) ;;
  'install '*) echo Success ;;
  'shell cmd package resolve-activity '*) echo "$pkg/GodotApp" ;;
  'shell settings put secure immersive_mode_confirmations confirmed') ;;
  'shell settings get secure immersive_mode_confirmations') echo confirmed ;;
  'shell cmd connectivity airplane-mode enable'|'shell svc wifi disable'|'shell svc data disable') ;;
  'shell cmd connectivity airplane-mode') echo enabled ;;
  'shell settings get global wifi_on') echo 0 ;;
  'shell dumpsys connectivity')
    if [[ "$QA_MODE" == reconnect_in_settings && $(cat "$QA_STATE/view") == settings ]]; then echo 'Active default network: 123'
    else echo 'Active default network: none'; fi ;;
  'shell dumpsys meminfo '*|'shell dumpsys gfxinfo '*) echo 'mock diagnostics' ;;
  'shell dumpsys window displays') echo "mCurrentFocus=Window{1 u0 $pkg/GodotApp}" ;;
  'shell dumpsys window windows') echo "Window #9 Window{1 u0 $pkg/GodotApp}:" ;;
  'shell am start '*)
    count=$(cat "$QA_STATE/count"); pid=$(cat "$QA_STATE/pid")
    if [[ "$pid" == 0 || ( "$QA_MODE" == restart_on_resume && "$count" == 1 ) ]]; then
      echo "$((100 + count))" > "$QA_STATE/pid"
    fi
    echo "$((count + 1))" > "$QA_STATE/count"; echo 0 > "$QA_STATE/captures"; echo 1 > "$QA_STATE/foreground"; echo 'Status: ok' ;;
  'shell input keyevent KEYCODE_HOME') if [[ "$QA_MODE" != no_background ]]; then echo 0 > "$QA_STATE/foreground"; fi ;;
  'shell input keyevent KEYCODE_BACK')
    if [[ "$QA_MODE" == back_exits ]]; then
      echo 0 > "$QA_STATE/pid"; echo 0 > "$QA_STATE/foreground"
    elif [[ "$QA_MODE" != back_ignored ]]; then
      echo home > "$QA_STATE/view"
    fi ;;
  'shell am force-stop '*) echo 0 > "$QA_STATE/pid"; echo 0 > "$QA_STATE/foreground"; echo home > "$QA_STATE/view" ;;
  'shell dumpsys activity activities')
    if [[ $(cat "$QA_STATE/foreground") == 1 ]]; then echo "mResumedActivity: ActivityRecord $pkg/GodotApp"; else echo 'mResumedActivity: ActivityRecord com.android.launcher/.Home'; fi ;;
  'shell pidof '*) pid=$(cat "$QA_STATE/pid"); if [[ "$pid" == 0 ]]; then exit 1; fi; echo "$pid" ;;
  'shell input tap 456 750') echo 0 > "$QA_STATE/captures"; if [[ "$QA_MODE" != stuck_home ]]; then echo settings > "$QA_STATE/view"; fi ;;
  'shell input tap 2160 60') echo 0 > "$QA_STATE/captures"; if [[ "$QA_MODE" != stuck_settings ]]; then echo home > "$QA_STATE/view"; fi ;;
  'exec-out screencap -p')
    count=$(cat "$QA_STATE/count")
    captures=$(cat "$QA_STATE/captures")
    captures=$((captures + 1)); echo "$captures" > "$QA_STATE/captures"
    view=$(cat "$QA_STATE/view")
    if [[ "$QA_MODE" == black_second_resume && "$count" == 3 ]]; then cat "$QA_BLANK"
    elif [[ "$QA_MODE" == wrong_pre_settings && "$count" == 2 && "$view" == home && "$captures" == 3 ]]; then cat "$QA_SETTINGS"
    elif [[ "$QA_MODE" == wrong_pre_return && "$view" == settings && "$captures" == 3 ]]; then cat "$QA_IMAGE"
    elif [[ "$QA_MODE" == wrong_pre_back && "$count" == 4 && "$view" == settings && "$captures" == 3 && $(grep -c "shell input tap 2160 60" "$QA_STATE/trace") == 3 ]]; then cat "$QA_IMAGE"
    elif [[ "$view" == settings ]]; then cat "$QA_SETTINGS"
    else cat "$QA_IMAGE"; fi ;;
  'logcat '*)
    if [[ "$QA_MODE" == anr && "$*" == *events* ]]; then echo "am_anr: $pkg"; fi
    if [[ "$QA_MODE" == back_runtime_error && "$*" == *--pid=* ]] && grep -q 'shell input keyevent KEYCODE_BACK' "$QA_STATE/trace"; then echo 'SCRIPT ERROR: after Back'; fi ;;
  *) echo "Unexpected mocked ADB command: $*" >&2; exit 88 ;;
esac
'''
FAST_PYTHON = '''#!/bin/sh
if [ "$1" = "-" ]; then exec "$QA_PYTHON" "$@"; fi
exec "$QA_PYTHON" -c 'import os, runpy, sys, time; time.sleep=lambda seconds: None; sys.argv=sys.argv[1:]; sys.path.insert(0, os.path.dirname(os.path.abspath(sys.argv[0]))); runpy.run_path(sys.argv[0], run_name="__main__")' "$@"
'''


class RepeatedHostFixtures(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="tarvoka-repeat-mock-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        tools = self.root / "tools/qa"
        tools.mkdir(parents=True)
        for name in ("check_android_menu_transition.py", "check_android_playable_frames.py", "check_android_menu_identity.py", "android_playable_smoke.sh",
                     "check_android_menu_tap.py", "android_qa_focus.py"):
            shutil.copyfile(HERE / name, tools / name)
        self.host = tools / "android_playable_smoke.sh"
        binary = self.root / "bin"
        binary.mkdir()
        for name, data in (("adb", MOCK), ("python3", FAST_PYTHON), ("sleep", "#!/bin/sh\nexit 0\n")):
            path = binary / name
            path.write_text(data)
            path.chmod(0o755)
        state = self.root / "state"
        state.mkdir()
        for name in ("pid", "count", "foreground", "captures"):
            (state / name).write_text("0\n")
        (state / "view").write_text("home\n")
        self.trace = state / "trace"
        for name, variant in (("home", False), ("settings", True)):
            image = Image.new("RGB", (2280, 1080), (12, 24, 38))
            draw = ImageDraw.Draw(image)
            for y in range(0, 1080, 32):
                for x in range(0, 2280, 48):
                    shade = 50 + (x * 7 + y * 3) % 140
                    color = (shade, 25, 200) if variant else (25, shade, 45)
                    draw.rectangle((x, y, x + 39, y + 27), fill=color)
            for _, box, color, size, encoded in TEMPLATES[name]:
                image.paste((10,20,32), box)
                mask = Image.new("L", size)
                for xy in unpack_mask(encoded, size):
                    mask.putpixel(xy, 255)
                mask = mask.resize((box[2]-box[0],box[3]-box[1]),Image.Resampling.NEAREST)
                image.paste((235,235,235) if color == "white" else (240,195,40),box,mask)
            image.save(self.root / (name + ".png"))
        Image.new("RGB", (2280, 1080), "black").save(self.root / "black.png")
        self.env = dict(os.environ, PATH=str(binary) + os.pathsep + os.environ["PATH"],
                        QA_STATE=str(state), QA_IMAGE=str(self.root / "home.png"),
                        QA_SETTINGS=str(self.root / "settings.png"), QA_BLANK=str(self.root / "black.png"),
                        QA_PYTHON=sys.executable)

    def run_case(self, mode, expected_cycles, error=None, network="normal"):
        result = subprocess.run(["bash", str(self.host)], cwd=self.root,
                                env=dict(self.env, QA_MODE=mode, TARVOKA_QA_NETWORK_MODE=network,
                                         TARVOKA_QA_CYCLES="3"), capture_output=True,
                                text=True, timeout=60)
        log = result.stdout + result.stderr
        self.assertEqual(result.returncode == 0, mode == "ok", log)
        self.assertEqual("PASS Android repeated lifecycle:" in log, mode == "ok", log)
        self.assertEqual("PASS Android offline lifecycle" in log, mode == "ok" and network == "offline", log)
        self.assertEqual(log.count("PASS repeated resume and visual navigation cycle"), expected_cycles, log)
        self.assertNotIn("Unexpected mocked ADB command", log)
        if error:
            self.assertIn(error, log)
        return self.trace.read_text()

    def audit_evidence(self, out, mode):
        # Bind simulated host evidence to disposable fixture metadata, then
        # replay the same independent auditor used by CI, without new ADB runs.
        checkout, apk_sha = 'a' * 40, 'b' * 64
        (out / 'source_commit.txt').write_text(checkout + '\n')
        (out / 'apk.sha256').write_text(apk_sha + '  ' + APK + '\n')
        report = audit_mode(out, mode, checkout, apk_sha)
        self.assertEqual(report['pid'], '100')
        self.assertNotEqual(report['relaunch_pid'], report['pid'])
        self.assertEqual(len(report['cycles']), 3)
        self.assertEqual(report['offline_snapshots'], 24 if mode == 'offline' else 0)
        self.assertEqual(report['system_back']['actions']['settings']['method'], 'KEYCODE_BACK')
        return report

    def test_three_cycles_complete(self):
        trace = self.run_case("ok", 3)
        self.assertEqual(trace.count("shell input tap 456 750\n"), 4)
        self.assertEqual(trace.count("shell input keyevent KEYCODE_BACK\n"), 1)
        self.assertEqual(trace.count("shell input tap 2160 60\n"), 3)
        self.assertNotIn("airplane-mode", trace)
        self.assertNotIn("dumpsys connectivity", trace)
        out = self.root / "artifacts/android_playable"
        self.assertEqual(len(replay(out)["touches"]), 6)
        self.assertEqual(replay_system_back(out/"system-back", "100")["settings"]["method"], "KEYCODE_BACK")
        self.audit_evidence(out, "normal")

    def test_three_cycles_offline(self):
        trace = self.run_case("ok", 3, network="offline")
        self.assertEqual(trace.count("shell dumpsys connectivity\n"), 24)
        self.assertEqual(trace.count("shell input keyevent KEYCODE_BACK\n"), 1)
        out = self.root / "artifacts/android_playable"
        self.assertEqual(len(replay(out)["touches"]), 6)
        self.assertEqual(replay_system_back(out/"system-back", "100")["settings"]["method"], "KEYCODE_BACK")
        self.audit_evidence(out, "offline")
        self.assertEqual((out / "resume.png").read_bytes(), (out / "cycle-03/resume.png").read_bytes())
        self.assertEqual((out / "resume-last-cycle.txt").read_text().strip(), "cycle-03/resume.png")
        for cycle in ("01", "02", "03"):
            self.assertTrue((out / f"cycle-{cycle}/settings-connectivity.txt").exists())
            self.assertTrue((out / f"cycle-{cycle}/return-connectivity.txt").exists())

    def test_back_ignored_never_certifies(self):
        trace = self.run_case("back_ignored", 3, "Navigation target did not render: return")
        self.assertIn("shell input keyevent KEYCODE_BACK", trace)
        self.assertNotIn("shell am force-stop", trace)

    def test_back_runtime_error_never_certifies(self):
        trace = self.run_case("back_runtime_error", 3, "Runtime error after system Back")
        self.assertIn("shell input keyevent KEYCODE_BACK", trace)
        self.assertNotIn("shell am force-stop", trace)

    def test_back_exits_never_certifies(self):
        trace = self.run_case("back_exits", 3)
        self.assertIn("shell input keyevent KEYCODE_BACK", trace)
        self.assertNotIn("shell am force-stop", trace)

    def test_network_reconnect_during_navigation(self):
        trace = self.run_case("reconnect_in_settings", 0, network="offline")
        self.assertIn("shell input tap 456 750", trace)
        self.assertNotIn("shell input tap 2160 60", trace)

    def test_invalid_network_or_cycle_before_adb(self):
        for network, cycles in (("invalid", "3"), ("normal", "4")):
            result = subprocess.run(["bash", str(self.host)], cwd=self.root,
                                    env=dict(self.env, QA_MODE="ok", TARVOKA_QA_NETWORK_MODE=network,
                                             TARVOKA_QA_CYCLES=cycles), capture_output=True, text=True, timeout=10)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Invalid", result.stderr)
        self.assertFalse(self.trace.exists())

    def test_wrong_screen_before_settings_touch(self):
        trace = self.run_case("wrong_pre_settings", 0, "Unexpected home header")
        self.assertNotIn("shell input tap", trace)

    def test_wrong_screen_before_return_touch(self):
        trace = self.run_case("wrong_pre_return", 0, "Unexpected settings header")
        self.assertEqual(trace.count("shell input tap 456 750\n"), 1)
        self.assertNotIn("shell input tap 2160 60", trace)

    def test_wrong_screen_before_system_back(self):
        trace = self.run_case("wrong_pre_back", 3, "Unexpected settings header")
        self.assertNotIn("shell input keyevent KEYCODE_BACK", trace)
        self.assertNotIn("shell am force-stop", trace)

    def test_unresponsive_home(self):
        self.run_case("stuck_home", 0, "Navigation target did not render: settings")

    def test_unresponsive_settings(self):
        self.run_case("stuck_settings", 0, "Navigation target did not render: return")

    def test_black_second_resume(self):
        self.run_case("black_second_resume", 1, "Surface did not become ready within bound")

    def test_process_restarted(self):
        self.run_case("restart_on_resume", 0)

    def test_home_key_not_backgrounded(self):
        self.run_case("no_background", 0, "Home key did not move")

    def test_anr_at_end(self):
        self.run_case("anr", 3, "Android reported crash or ANR")


if __name__ == "__main__":
    unittest.main(verbosity=2)
