import contextlib
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import run_isolated_godot_qa as runner


class RunnerTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.project = self.root / "project"
        (self.project / "tests/helpers").mkdir(parents=True)
        (self.project / "project.godot").touch()
        (self.project / runner.PROBE).touch()
        for name in ("test_a.gd", "test_b.gd"):
            (self.project / "tests" / name).touch()
        self.original = self.root / "real_data"
        self.original.mkdir()
        self.sentinel = self.original / "tarvoka_autosave_v1.json"
        self.sentinel.write_text("player save")
        self.trace = self.root / "trace.jsonl"
        self.engine = self.root / "fake-godot"
        self.engine.write_text("#!" + sys.executable + "\n" + '''import json, os, sys, time
from pathlib import Path
script = sys.argv[-1]
profile = Path(os.environ["TARVOKA_QA_PROFILE"])
keys = ["HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME", "TMPDIR"]
assert all(Path(os.environ[key]).is_relative_to(profile) and Path(os.environ[key]).is_dir() for key in keys)
with open(os.environ["TRACE"], "a") as stream:
    stream.write(json.dumps([script, str(profile)]) + "\\n")
mode = os.environ.get("MODE", "ok")
if script.endswith("IsolatedProfileProbe.gd"):
    if mode == "probe_exit": sys.exit(2)
    if mode != "probe_missing": print("PASS isolated QA profile probe")
    if mode == "probe_error": print("SCRIPT ERROR: bad probe")
else:
    (Path(os.environ["XDG_DATA_HOME"]) / "tarvoka_autosave_v1.json").write_text("fixture")
    if mode == "test_exit": sys.exit(2)
    if mode == "test_error": print("SCRIPT ERROR: bad test")
    if mode == "timeout": time.sleep(5)
''')
        self.engine.chmod(0o700)
        self.env = {"PATH": "/usr/bin:/bin", "XDG_DATA_HOME": str(self.original), "TRACE": str(self.trace)}

    def invoke(self, mode="ok", names=("tests/test_a.gd", "tests/test_b.gd"), timeout=3):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            result = runner.run(self.project, self.engine, names, timeout, {**self.env, "MODE": mode})
        self.assertEqual(self.sentinel.read_text(), "player save")
        records = [json.loads(line) for line in self.trace.read_text().splitlines()] if self.trace.exists() else []
        self.assertTrue(all(not Path(record[1]).exists() for record in records))
        return result, records

    def test_success_uses_new_profile_per_test(self):
        result, records = self.invoke()
        self.assertEqual(result, 0)
        self.assertEqual(len(records), 4)
        self.assertEqual(records[0][1], records[1][1])
        self.assertEqual(records[2][1], records[3][1])
        self.assertNotEqual(records[0][1], records[2][1])

    def test_probe_failure_stops_before_test(self):
        for mode in ("probe_exit", "probe_missing", "probe_error"):
            with self.subTest(mode=mode):
                self.trace.unlink(missing_ok=True)
                result, records = self.invoke(mode)
                self.assertEqual(result, 1)
                self.assertEqual(len(records), 1)

    def test_test_failure_stops_before_next_test(self):
        for mode in ("test_exit", "test_error", "timeout"):
            with self.subTest(mode=mode):
                self.trace.unlink(missing_ok=True)
                result, records = self.invoke(mode, timeout=1)
                self.assertEqual(result, 1)
                self.assertEqual(len(records), 2)

    def test_paths_and_symlink_escape_rejected_before_engine(self):
        outside = self.root / "test_outside.gd"
        outside.touch()
        (self.project / "tests/test_link.gd").symlink_to(outside)
        for path in (str(outside), "../test_outside.gd", "tests/test_link.gd", runner.PROBE, "project.godot", "tests/absent.gd"):
            with self.subTest(path=path):
                with self.assertRaises((ValueError, OSError)):
                    self.invoke(names=(path,))
        self.assertFalse(self.trace.exists())

    def test_unsupported_platform_rejected_before_engine(self):
        with patch.object(runner.sys, "platform", "win32"):
            with self.assertRaises(ValueError):
                self.invoke()
        self.assertFalse(self.trace.exists())

    def test_bad_timeout_and_no_tests_rejected(self):
        for names, timeout in (((), 3), (("tests/test_a.gd",), 0), (("tests/test_a.gd",), 601)):
            with self.subTest(names=names, timeout=timeout):
                with self.assertRaises(ValueError):
                    self.invoke(names=names, timeout=timeout)
        self.assertFalse(self.trace.exists())


if __name__ == "__main__":
    unittest.main()
