import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from godot_process_engine import GodotProcessEngine


class ProcessEngineTests(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.script = Path(self.folder.name) / "peer.py"

    def engine(self, program, timeout=3):
        self.script.write_text(program)
        return GodotProcessEngine([sys.executable, str(self.script)], timeout)

    def test_real_process_exchange(self):
        engine = self.engine('''import json, sys, pathlib
source, target = map(pathlib.Path, sys.argv[1:])
data = json.loads(source.read_text())
assert data == {"snapshot":"private", "seat":1, "revision":7, "order":"{}"}
assert source.stat().st_mode & 0o077 == 0
target.write_text(json.dumps({"ok":True,"code":"accepted","revision":8,"snapshot":"next"}))
''')
        self.assertEqual(engine.apply("private", 1, 7, "{}"),
                         {"ok": True, "code": "accepted", "revision": 8, "snapshot": "next"})

    def test_missing_response(self):
        with self.assertRaises(ValueError):
            self.engine("pass").apply("{}", 0, 0, "{}")

    def test_bad_response(self):
        with self.assertRaises(ValueError):
            self.engine("import pathlib,sys; pathlib.Path(sys.argv[2]).write_text('[]')").apply("{}", 0, 0, "{}")

    def test_nonzero_exit(self):
        with self.assertRaises(subprocess.CalledProcessError):
            self.engine("raise SystemExit(2)").apply("{}", 0, 0, "{}")

    def test_timeout(self):
        with self.assertRaises(subprocess.TimeoutExpired):
            self.engine("import time; time.sleep(5)", 0.2).apply("{}", 0, 0, "{}")

    def test_reject_symlink(self):
        with self.assertRaises(ValueError):
            self.engine("import pathlib,sys; pathlib.Path(sys.argv[2]).symlink_to(sys.argv[1])").apply("{}", 0, 0, "{}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
