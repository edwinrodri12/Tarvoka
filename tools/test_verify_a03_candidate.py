#!/usr/bin/env python3
"""Synthetic integration gate tests; no native or artistic approval."""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from PIL import Image

import verify_a03_candidate as gate
from review_a03_frames import digest, GROUPS


class GateTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        base = Path(self.temp.name)
        self.repo, self.evidence = base / "repo", base / "evidence"
        self.repo.mkdir()
        self.complete, self.native = self.evidence / "a03-complete", self.evidence / "a03-v1"
        self.complete.mkdir(parents=True)
        self.native.mkdir()
        for name in gate.source_files(self.repo) | {"scripts/ui/A03LoiteringArtV1.gd", "tools/test_a03_art_geometry.cjs"}:
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(name)
        def git(*args):
            return subprocess.check_output(["git", "-C", str(self.repo), *args], text=True).strip()
        git("init", "-q")
        git("add", ".")
        git("-c", "user.name=QA", "-c", "user.email=qa@example.invalid", "commit", "-qm", "fixture")
        self.sha = git("rev-parse", "HEAD")
        self.combined = {"source_commit": self.sha, "status": "v16_review_native_pass", "suites": gate.SUITES,
                         "art_frames": 28, "artistic_approval": False, "android_runtime_tested": False,
                         "publication_verified": False,
                         "source_sha256": {n: digest((self.repo / n).read_bytes()) for n in gate.source_files(self.repo)}}
        self.write_combined()
        (self.complete / "outcomes.tsv").write_text("\n".join(n + "\t0" for n in gate.SUITES) + "\n")
        self.frames = {}
        for i, tag in enumerate(t for group in GROUPS.values() for t in group):
            if tag in ("faction_restored", "idle_d0"):
                continue
            im = Image.new("RGBA", (40, 40))
            im.putdata([((n+i) % 256, n % 256, i, 255) for n in range(1600)])
            self.frames[tag] = im
        self.frames["faction_restored"] = self.frames["idle_d0"] = self.frames["faction_0"].copy()
        self.receipt = {"source_commit": self.sha, "revision": "1.6.0", "inventory": gate.INVENTORY, "artistic_approval": False}
        self.mock = patch.object(gate, "load_verified", return_value=(self.receipt, self.frames))
        self.mock.start()
        self.addCleanup(self.mock.stop)

    def write_combined(self):
        (self.complete / "receipt.json").write_text(json.dumps(self.combined))

    def verify(self):
        return gate.verify(self.repo, self.evidence, self.sha)

    def test_valid(self):
        self.assertEqual(self.verify()["status"], "evidence_verified")

    def test_end_to_end_native_evidence_contract(self):
        self.mock.stop()
        metadata, pixels = {}, {}
        for tag, frame in self.frames.items():
            im = frame.resize((960, 720), Image.Resampling.NEAREST)
            path = self.native / (tag + ".png")
            im.save(path)
            metadata[tag] = {"width": 960, "height": 720, "png_sha256": digest(path.read_bytes())}
            pixels[tag] = digest(im.tobytes())
        (self.native / "receipt.json").write_text(json.dumps(dict(self.receipt, failures=0, variants=27, frames=metadata)))
        (self.native / "audit.json").write_text(json.dumps({"source_commit": self.sha, "status": "native_evidence_pass", "rgba_sha256": pixels}))
        self.assertEqual(self.verify()["frames"], 28)

    def test_wrong_commit(self):
        with self.assertRaisesRegex(ValueError, "Checkout commit mismatch"):
            gate.verify(self.repo, self.evidence, "a" * 40)

    def test_dirty(self):
        (self.repo / "scripts/ui/A03LoiteringArtV1.gd").write_text("changed")
        with self.assertRaisesRegex(ValueError, "dirty"):
            self.verify()

    def test_missing_source(self):
        self.combined["source_sha256"].pop("scripts/ui/A03LoiteringArtV1.gd")
        self.write_combined()
        with self.assertRaisesRegex(ValueError, "Source inventory mismatch"):
            self.verify()

    def test_wrong_hash(self):
        self.combined["source_sha256"]["scripts/ui/A03LoiteringArtV1.gd"] = "0" * 64
        self.write_combined()
        with self.assertRaisesRegex(ValueError, "Source digest mismatch"):
            self.verify()

    def test_suite_failure(self):
        (self.complete / "outcomes.tsv").write_text("failed\t1\n")
        with self.assertRaisesRegex(ValueError, "Suite outcomes"):
            self.verify()

    def test_false_approval(self):
        self.combined["artistic_approval"] = True
        self.write_combined()
        with self.assertRaisesRegex(ValueError, "approval claim"):
            self.verify()

    def test_native_mismatch(self):
        self.receipt["revision"] = "1.5.0"
        with self.assertRaisesRegex(ValueError, "Native revision mismatch"):
            self.verify()

    def test_duplicate_faction(self):
        self.frames["faction_1"] = self.frames["faction_0"].copy()
        with self.assertRaisesRegex(ValueError, "Faction frames duplicate"):
            self.verify()


if __name__ == "__main__":
    unittest.main()
