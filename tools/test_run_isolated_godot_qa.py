import contextlib
import io
import json
from pathlib import Path
import sys
import subprocess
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
    stream.write(json.dumps([script, str(profile), sys.argv[1:-1]]) + "\\n")
mode = os.environ.get("MODE", "ok")
if script.endswith("IsolatedProfileProbe.gd"):
    if mode == "probe_timeout":
        print("probe still initializing", flush=True)
        print("probe diagnostic", file=sys.stderr, flush=True)
        time.sleep(5)
    if mode == "probe_exit": sys.exit(2)
    if mode != "probe_missing": print("PASS isolated QA profile probe")
    if mode == "probe_error": print("SCRIPT ERROR: bad probe")
    if mode == "probe_only": print("PASS test_a complete")
else:
    (Path(os.environ["XDG_DATA_HOME"]) / "tarvoka_autosave_v1.json").write_text("fixture")
    if mode == "test_exit": sys.exit(2)
    if mode == "test_error": print("SCRIPT ERROR: bad test")
    if mode == "timeout":
        print("last reached tactical stage", flush=True)
        print("SCRIPT ERROR: failing pending reference", file=sys.stderr, flush=True)
        print("PASS test_a complete", flush=True)
        time.sleep(5)
    receipt = "PASS " + Path(script).stem + " complete"
    if mode == "receipt_prefix": print("prefix " + receipt)
    elif mode == "receipt_suffix": print(receipt + " suffix")
    elif mode == "receipt_stderr": print(receipt, file=sys.stderr)
    elif mode == "receipt_wrong_process": print("PASS test_b complete")
    elif mode not in ("receipt_missing", "probe_only"): print(receipt)
    if mode == "receipt_extra": print("PASS additional evidence")
''')
        self.engine.chmod(0o700)
        self.env = {"PATH": "/usr/bin:/bin", "XDG_DATA_HOME": str(self.original), "TRACE": str(self.trace)}

    def invoke(self, mode="ok", names=("tests/test_a.gd", "tests/test_b.gd"), timeout=3, renderer="headless", verbose=False, requirements=None):
        stdout, stderr = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            result = runner.run(self.project, self.engine, names, timeout, {**self.env, "MODE": mode},
                                renderer=renderer, verbose=verbose, requirements=requirements)
        self.stdout, self.stderr = stdout.getvalue(), stderr.getvalue()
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

    def test_timeout_retains_both_streams_and_never_accepts_receipt(self):
        result, records = self.invoke("timeout", names=("tests/test_a.gd",), timeout=1,
                                      requirements=[("tests/test_a.gd","PASS test_a complete")])
        self.assertEqual(result,1)
        self.assertEqual(len(records),2)
        self.assertIn("QA timeout partial test stdout:",self.stdout)
        self.assertIn("last reached tactical stage",self.stdout)
        self.assertIn("PASS test_a complete",self.stdout)
        self.assertIn("QA timeout partial test stderr:",self.stderr)
        self.assertIn("SCRIPT ERROR: failing pending reference",self.stderr)
        self.assertIn("test timed out",self.stderr)

    def test_probe_timeout_retains_diagnostics_without_starting_test(self):
        result, records = self.invoke("probe_timeout",timeout=1)
        self.assertEqual(result,1)
        self.assertEqual(len(records),1)
        self.assertIn("QA timeout partial profile probe stdout:",self.stdout)
        self.assertIn("probe still initializing",self.stdout)
        self.assertIn("probe diagnostic",self.stderr)
        self.assertIn("profile probe timed out",self.stderr)

    def test_timeout_output_decodes_invalid_utf8_and_bounds_each_stream(self):
        stdout,stderr=io.StringIO(),io.StringIO()
        error=subprocess.TimeoutExpired(["fake"],1,output=b"x"*70000+b"END\xff",stderr=b"ERR\xfe")
        with contextlib.redirect_stdout(stdout),contextlib.redirect_stderr(stderr):
            runner.timeout_output(error,"test")
        self.assertIn("characters omitted",stdout.getvalue())
        self.assertIn("END\ufffd",stdout.getvalue())
        self.assertLess(len(stdout.getvalue()),66000)
        self.assertIn("ERR\ufffd",stderr.getvalue())
        self.assertNotIn("characters omitted",stderr.getvalue())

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

    def test_gl_renderer_preserves_headless_probe_and_profile(self):
        result, records = self.invoke(renderer="gl_compatibility", verbose=True)
        self.assertEqual(result, 0)
        self.assertEqual(len(records), 4)
        for probe, test in zip(records[::2], records[1::2]):
            self.assertEqual(probe[1], test[1])
            self.assertIn("--headless", probe[2])
            self.assertNotIn("--rendering-method", probe[2])
            self.assertNotIn("--verbose", probe[2])
            self.assertNotIn("--headless", test[2])
            self.assertEqual(test[2][:5], ["--rendering-method", "gl_compatibility", "--audio-driver", "Dummy", "--verbose"])
        self.assertNotEqual(records[0][1], records[2][1])

    def test_gl_probe_failure_blocks_renderer(self):
        result, records = self.invoke(mode="probe_missing", renderer="gl_compatibility")
        self.assertEqual(result, 1)
        self.assertEqual(len(records), 1)
        self.assertIn("--headless", records[0][2])

    def test_invalid_renderer_rejected_before_engine(self):
        with self.assertRaises(ValueError):
            self.invoke(renderer="unknown")
        self.assertFalse(self.trace.exists())

    def test_exact_receipts_for_each_process(self):
        requirements = [("tests/test_a.gd", "PASS test_a complete"),
                        ("tests/test_b.gd", "PASS test_b complete")]
        result, records = self.invoke(requirements=requirements)
        self.assertEqual(result, 0)
        self.assertEqual(len(records), 4)
        self.trace.unlink()
        result, records = self.invoke(mode="receipt_extra", requirements=requirements + [
            ("tests/test_a.gd", "PASS additional evidence")])
        self.assertEqual(result, 0)
        self.assertEqual(len(records), 4)

    def test_receipt_failures_stop_before_next_process(self):
        requirements = [("tests/test_a.gd", "PASS test_a complete"),
                        ("tests/test_b.gd", "PASS test_b complete")]
        for mode in ("receipt_missing", "receipt_prefix", "receipt_suffix",
                     "receipt_stderr", "receipt_wrong_process", "probe_only"):
            with self.subTest(mode=mode):
                self.trace.unlink(missing_ok=True)
                result, records = self.invoke(mode=mode, requirements=requirements)
                self.assertEqual(result, 1)
                self.assertEqual(len(records), 2)
        self.trace.unlink()
        result, records = self.invoke(requirements=requirements + [
            ("tests/test_a.gd", "PASS additional evidence")])
        self.assertEqual(result, 1)
        self.assertEqual(len(records), 2)

    def test_invalid_receipt_plan_fails_before_engine(self):
        valid = [("tests/test_a.gd", "PASS test_a complete"),
                 ("tests/test_b.gd", "PASS test_b complete")]
        for plan in ([], valid[:1], valid + [valid[0]],
                     valid + [("tests/test_a.gd", runner.RECEIPT)],
                     valid + [("tests/test_a.gd", "PASS ")],
                     valid + [("tests/test_a.gd", "PASS line\nPASS other")],
                     valid + [("tests/test_a.gd", "not a receipt")],
                     valid + [("tests/test_a.gd", "PASS line ")],
                     valid + [("tests/test_a.gd", "PASS x\t")],
                     valid + [("tests/absent.gd", "PASS missing")]):
            with self.subTest(plan=plan):
                with self.assertRaises((ValueError, OSError)):
                    self.invoke(requirements=plan)
        # Existing but unrequested script must also be rejected.
        with self.assertRaises(ValueError):
            self.invoke(names=("tests/test_a.gd",), requirements=valid)
        self.assertFalse(self.trace.exists())

    def test_bad_timeout_and_no_tests_rejected(self):
        for names, timeout in (((), 3), (("tests/test_a.gd",), 0), (("tests/test_a.gd",), 601)):
            with self.subTest(names=names, timeout=timeout):
                with self.assertRaises(ValueError):
                    self.invoke(names=names, timeout=timeout)
        self.assertFalse(self.trace.exists())


if __name__ == "__main__":
    unittest.main()
