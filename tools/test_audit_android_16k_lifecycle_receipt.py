import hashlib
import json
from pathlib import Path
import tempfile
import unittest

from collect_android_16k_lifecycle import collect, foreground_component, PACKAGE
from test_collect_android_16k_lifecycle import FakeDevice
from audit_android_16k_lifecycle_receipt import audit


class LabReplayTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def fixture(self, fatal=False):
        d = FakeDevice()
        d.fatal = fatal
        self.r = collect(d.run, d.capture, self.root, pause=lambda _:None)
        self.r["serial_sha256"] = "a" * 64
        self.save()

    def save(self):
        (self.root / "receipt.json").write_text(json.dumps(self.r))

    def rewrite_boundary(self, prefix, row, kind, data):
        (self.root / (prefix+"-"+kind+".txt")).write_bytes(data)
        row["files"][kind] = hashlib.sha256(data).hexdigest()
        self.save()

    def test_valid_full_replay(self):
        self.fixture()
        result = audit(self.root)
        self.assertEqual(result["files_verified"], 51)
        self.assertEqual(result["boundaries_verified"], 14)
        self.assertTrue(result["evidence_pass"])
        self.assertFalse(result["runtime_certified"])
        self.assertEqual(result["distinct_screenshot_hashes"], 1)

    def test_lost_focus_after_capture_blocks_home(self):
        d = FakeDevice()
        def run(*args):
            value = d.run(*args)
            if args[:2] == ("logcat", "-d"):
                d.foreign_focus = True
            return value
        with self.assertRaisesRegex(ValueError, "did not settle"):
            collect(run, d.capture, self.root, pause=lambda _:None)
        self.assertEqual(d.homes, 0)

    def test_pre_home_boundary_required(self):
        self.fixture()
        (self.root/"pre-home-2-pid.txt").unlink()
        with self.assertRaisesRegex(ValueError, "Missing or unsafe evidence file"):
            audit(self.root)

    def test_png_tampering(self):
        self.fixture()
        p = self.root / "resume-2.png"
        p.write_bytes(p.read_bytes()+b"tamper")
        with self.assertRaisesRegex(ValueError, "Screenshot identity"):
            audit(self.root)

    def test_log_tampering(self):
        self.fixture()
        (self.root/"cold-launch-process.log").write_text("unexpected")
        with self.assertRaisesRegex(ValueError, "Log identity"):
            audit(self.root)

    def test_rehashed_pid_mutation(self):
        self.fixture()
        self.rewrite_boundary("resume-1-after", self.r["stages"][1]["after"], "pid", b"100\n")
        with self.assertRaisesRegex(ValueError, "Boundary PID changed"):
            audit(self.root)

    def test_rehashed_focus_mismatch(self):
        self.fixture()
        self.rewrite_boundary("resume-1-before", self.r["stages"][1]["before"], "displays",
                              b"mCurrentFocus=Window{com.android.launcher/.Launcher}\n")
        with self.assertRaisesRegex(ValueError, "focus disagree"):
            audit(self.root)

    def test_background_is_not_game(self):
        self.fixture()
        row = self.r["backgrounds"][0]
        for kind, data in (("activities", "topResumedActivity="+PACKAGE+"/.GodotApp"),
                           ("displays", "mCurrentFocus=Window{"+PACKAGE+"/.GodotApp}")):
            self.rewrite_boundary("background-1", row, kind, data.encode())
        row["component"] = PACKAGE+"/"+PACKAGE+".GodotApp"
        self.save()
        with self.assertRaisesRegex(ValueError, "Incorrect foreground state"):
            audit(self.root)

    def test_fatal_preserved_not_promoted(self):
        self.fixture(fatal=True)
        self.assertFalse(audit(self.root)["evidence_pass"])
        self.r["no_fatal_patterns_observed"]=True
        self.save()
        with self.assertRaisesRegex(ValueError, "inconsistent summary"):
            audit(self.root)

    def test_extra_file_rejected(self):
        self.fixture()
        (self.root/"extra").write_text("foreign")
        with self.assertRaisesRegex(ValueError, "Unexpected evidence inventory"):
            audit(self.root)

    def test_mixed_and_obstructed_focus_denied(self):
        a = "topResumedActivity="+PACKAGE+"/.GodotApp"
        w = "mCurrentFocus=Window{"+PACKAGE+"/.GodotApp}"
        self.assertEqual(foreground_component(a,w), PACKAGE+"/"+PACKAGE+".GodotApp")
        for bad in (w+"\nmCurrentFocus=Window{com.android.launcher/.Launcher}",
                    w+"\nmCurrentFocus=null", "mCurrentFocus=Window{Application Not Responding: "+PACKAGE+"/.GodotApp}"):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                foreground_component(a,bad)


if __name__ == "__main__":
    unittest.main(verbosity=2)
