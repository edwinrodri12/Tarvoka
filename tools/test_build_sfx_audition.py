import base64
import hashlib
import json
import re
import tempfile
import unittest
from pathlib import Path
from build_sfx_audition import build
from export_sfx_reference import render, specs, write_wav

class AuditionTest(unittest.TestCase):
    def test_portable_subset_and_provenance(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for cue in ("impact_airframe", "jet_light"):
                write_wav(root / (cue + ".wav"), render(cue, specs()[cue]))
            out = root / "audition.html"
            rows = build(root, out, "reference", "<revision>", ["impact_airframe", "jet_light"])
            page = out.read_text(encoding="utf-8")
            embedded = json.loads(re.search(r'<script id="bank" type="application/json">(.*?)</script>', page, re.S).group(1))
            self.assertEqual(rows, embedded)
            self.assertIn("Referencia portable (no captura Godot)", page)
            self.assertIn("&lt;revision&gt;", page)
            self.assertEqual([r["loop"] for r in rows], [False, True])
            for row in rows:
                raw = base64.b64decode(row["wav"], validate=True)
                self.assertEqual(raw, (root / (row["id"] + ".wav")).read_bytes())
                self.assertEqual(hashlib.sha256(raw).hexdigest(), row["sha256"])
            with self.assertRaises(ValueError):
                build(root, out, "godot", "test", ["jet_light"])
            with self.assertRaises(ValueError):
                build(root, out, "reference", "test", ["unknown"])
            with self.assertRaises(FileNotFoundError):
                build(root, out, "reference", "test", ["rifle"])

if __name__ == "__main__":
    unittest.main()
