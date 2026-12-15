"""Synthetic package fixtures, not a Godot export or a browser run."""
import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import archive_sfx_web_candidate as a


class ArchiveTest(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        base = Path(self.temp.name)
        self.web, self.checkers, self.root = base/'web', base/'tools', base/'archive'
        self.web.mkdir(); self.checkers.mkdir()
        for name in a.REQUIRED - {'studio-version.json'} | {'index.audio.worklet.js'}:
            (self.web/name).write_bytes(name.encode())
        (self.web/'unrelated.txt').write_text('not part of root runtime')
        self.source = 'a'*40
        self.bundle = a.sha(self.web/'index.pck')
        self.manifest = {'source_commit':self.source,'bundle_sha256':self.bundle,'m06_entry':'?unidad=m06','m06_revision':'1.0','m06_source_sha256':'b'*64,'m06_combat_source_sha256':'c'*64}
        self.save_manifest()
        for name in a.CHECKERS:
            (self.checkers/name).write_text(name)

    def save_manifest(self):
        (self.web/'studio-version.json').write_text(json.dumps(self.manifest))

    def capture(self):
        return a.capture(self.web,self.checkers,self.root,self.source,self.bundle)

    def verify(self):
        return a.verify(self.root,self.source,self.bundle)

    def test_exact_archive(self):
        result = self.capture()
        self.assertEqual(result,self.verify())
        self.assertEqual(result['status'],'UNTESTED_DIAGNOSTIC_PACKAGE')
        self.assertFalse(result['release_approved'])
        self.assertFalse(result['published'])
        self.assertNotIn('unrelated.txt',result['web'])
        self.assertEqual(result['web']['index.pck'],self.bundle)
        self.assertIn('index.audio.worklet.js',result['web'])
        with self.assertRaises(ValueError): self.capture()

    def test_source_manifest_mismatch(self):
        for key, value in [('source_commit','f'*40),('bundle_sha256','f'*64),('m06_entry','?unidad=wrong'),('m06_combat_source_sha256','')]:
            original = self.manifest[key]; self.manifest[key] = value; self.save_manifest()
            with self.subTest(key=key), self.assertRaises(ValueError): self.capture()
            self.manifest[key] = original
        self.assertFalse(self.root.exists())

    def test_missing_or_corrupt_package(self):
        (self.web/'index.pck').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'PCK differs'): self.capture()
        (self.web/'index.pck').write_bytes(b'index.pck')
        (self.web/'index.wasm').unlink()
        with self.assertRaisesRegex(ValueError,'incomplete'): self.capture()
        self.assertFalse(self.root.exists())

    def test_symlink_rejected(self):
        (self.web/'index.js').unlink()
        (self.web/'index.js').symlink_to(self.web/'index.pck')
        with self.assertRaises(ValueError): self.capture()
        self.assertFalse(self.root.exists())

    def test_checker_missing(self):
        (self.checkers/'naval_pause_audio.cjs').unlink()
        with self.assertRaises(ValueError): self.capture()
        self.assertFalse(self.root.exists())

    def test_mutated_archive(self):
        self.capture()
        checker = self.root/'checker'/'check_m06_studio.cjs'
        checker.write_text('modified')
        with self.assertRaisesRegex(ValueError,'receipt differs'): self.verify()
        checker.write_text(checker.name)
        (self.root/'web'/'index.extra.js').write_text('unexpected')
        with self.assertRaisesRegex(ValueError,'receipt differs'): self.verify()
        (self.root/'web'/'index.extra.js').unlink()
        p = self.root/'receipt.json'; data = json.loads(p.read_text()); data['release_approved'] = True; p.write_text(json.dumps(data))
        with self.assertRaisesRegex(ValueError,'receipt differs'): self.verify()

    def test_duplicate_manifest(self):
        (self.web/'studio-version.json').write_text('{"source_commit":"a","source_commit":"b"}')
        with self.assertRaisesRegex(ValueError,'duplicate'): self.capture()


if __name__ == '__main__':
    unittest.main()
