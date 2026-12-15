#!/usr/bin/env python3
"""Synthetic transport contract: no music assets or network needed."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from reconstruct_ost43_transport import assemble

def fixture():
    parts = [b"first\x00", b"second\xff"]
    bundle = b"".join(parts)
    digest = hashlib.sha256(bundle).hexdigest()
    chunks = []
    files = {}
    for i, data in enumerate(parts):
        path = f"ost43_transfer/part-{i:03d}.bin"
        files[path] = data
        chunks.append({"index": i, "path": path, "bytes": len(data),
                       "sha256": hashlib.sha256(data).hexdigest(),
                       "sha": hashlib.sha1(f"blob {len(data)}\0".encode()+data).hexdigest()})
    index = {"bundle_sha256": digest, "bundle_bytes": len(bundle), "chunks": chunks}
    return files, index, bundle, digest

class TransportTest(unittest.TestCase):
    def run_case(self, mutate=None, fail=False, existing=False):
        files, index, bundle, digest = fixture()
        if mutate:
            mutate(files, index)
        files["ost43_transfer/index.json"] = json.dumps(index).encode()
        with tempfile.TemporaryDirectory() as root:
            dest = Path(root) / "original.bundle"
            if existing:
                dest.write_bytes(b"keep")
            if fail:
                with self.assertRaises((ValueError, KeyError, FileExistsError)):
                    assemble(files.__getitem__, dest, digest, len(bundle), 2)
                if existing:
                    self.assertEqual(dest.read_bytes(), b"keep")
                else:
                    self.assertFalse(dest.exists())
                self.assertEqual(list(Path(root).glob(".ost43-*")), [])
            else:
                assemble(files.__getitem__, dest, digest, len(bundle), 2)
                self.assertEqual(dest.read_bytes(), bundle)

    def test_exact(self):
        self.run_case()
    def test_missing(self):
        self.run_case(lambda f,i: f.pop("ost43_transfer/part-001.bin"), True)
    def test_corrupt(self):
        self.run_case(lambda f,i: f.update({"ost43_transfer/part-001.bin": b"corrupt"}), True)
    def test_wrong_blob(self):
        self.run_case(lambda f,i: i["chunks"][0].update(sha="0"*40), True)
    def test_wrong_path(self):
        self.run_case(lambda f,i: i["chunks"][0].update(path="../escape"), True)
    def test_reordered(self):
        self.run_case(lambda f,i: i["chunks"].reverse(), True)
    def test_wrong_bundle(self):
        self.run_case(lambda f,i: i.update(bundle_sha256="0"*64), True)
    def test_no_overwrite(self):
        self.run_case(fail=True, existing=True)

if __name__ == "__main__":
    unittest.main()
