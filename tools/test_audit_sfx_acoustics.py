#!/usr/bin/env python3
"""Host-only regression fixtures; do not certify generated game waveforms."""
import array
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

import audit_sfx_acoustics as audit


class AcousticReview(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.archive = self.root / "source.zip"
        self.manifest = self.root / "manifest.json"
        self.reference = self.root / "reference.json"
        self.original = array.array("h", [1000, 2000, 3000, 4000] * 8)
        self.wav = audit.wav_bytes(self.original)
        pcm, _ = audit.read_wav(self.wav, "loop", len(self.original))
        row = {"bytes": len(pcm), "pcm_sha256": hashlib.sha256(pcm).hexdigest()}
        rows = {"loop": row}
        self.manifest.write_text(json.dumps(dict(schema=1, count=1, loops=1, pcm_bytes=len(pcm), cues={"loop": dict(row, loop=True)})))
        self.reference.write_text(json.dumps(dict(schema=1, sample_rate=22050, count=1, pcm_bytes=len(pcm), identity_sha256=hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode()).hexdigest())))
        self.write_archive({"loop.wav": self.wav})

    def write_archive(self, entries):
        with zipfile.ZipFile(self.archive, "w") as z:
            for name, raw in entries.items():
                z.writestr(name, raw)

    def test_exact_source_and_dc_candidate(self):
        report, audition = audit.audit(self.archive, self.manifest, self.reference)
        self.assertEqual(report["count"], 1)
        self.assertEqual(report["candidate_count"], 1)
        self.assertEqual(audition["loop/original.wav"], self.wav)
        _, candidate = audit.read_wav(audition["loop/dc_centered_review_only.wav"], "loop", len(self.original))
        self.assertEqual(sum(candidate), 0)
        self.assertLessEqual(max(map(abs, candidate)), max(map(abs, self.original)))
        self.assertEqual(report["clipped_samples"], 0)

    def test_bad_reference(self):
        ref = json.loads(self.reference.read_text())
        ref["identity_sha256"] = "0" * 64
        self.reference.write_text(json.dumps(ref))
        with self.assertRaisesRegex(ValueError, "pinned native PCM differs"):
            audit.audit(self.archive, self.manifest, self.reference)

    def test_missing_cue(self):
        self.write_archive({})
        with self.assertRaisesRegex(ValueError, "inventory differs"):
            audit.audit(self.archive, self.manifest, self.reference)

    def test_changed_pcm(self):
        changed = bytearray(self.wav)
        changed[-1] ^= 1
        self.write_archive({"loop.wav": changed})
        with self.assertRaisesRegex(ValueError, "manifest PCM differs"):
            audit.audit(self.archive, self.manifest, self.reference)

    def test_refuse_original_overwrite(self):
        before = self.archive.read_bytes()
        result = subprocess.run([sys.executable, str(Path(audit.__file__)), "--wavs", str(self.archive), "--manifest", str(self.manifest), "--reference", str(self.reference), "--output", str(self.archive)], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("refuse to overwrite", result.stderr)
        self.assertEqual(before, self.archive.read_bytes())


if __name__ == "__main__":
    unittest.main()
