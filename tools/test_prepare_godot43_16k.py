"""Synthetic source tests; CI additionally validates the exact real upstream blobs."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import prepare_godot43_16k as lab


class PrepareTests(unittest.TestCase):
    def setUp(self):
        self.sources = {
            lab.DETECT: b'def get_ndk_version():\n    return "23.2.8568313"\n',
            lab.SCSUB: ('if True:\n' + lab.OLD_STL + '\n').encode(),
            lab.CONFIG: b"    ndkVersion         : '23.2.8568313',\n",
        }
        self.pins = {name: lab.blob(data) for name, data in self.sources.items()}

    def test_patch_all_exact_anchors(self):
        with patch.object(lab, 'BLOBS', self.pins):
            result = lab.patch_sources(self.sources)
        self.assertIn(lab.NDK.encode(), result[lab.DETECT])
        self.assertIn(lab.NDK.encode(), result[lab.CONFIG])
        self.assertIn(b'aarch64-linux-android/libc++_shared.so', result[lab.SCSUB])
        self.assertNotIn(b'sources/cxx-stl', result[lab.SCSUB])
        compile(result[lab.DETECT], lab.DETECT, 'exec')
        compile(result[lab.SCSUB], lab.SCSUB, 'exec')
        self.assertIn(lab.OLD_NDK.encode(), self.sources[lab.DETECT])

    def test_wrong_blob_rejected(self):
        with patch.object(lab, 'BLOBS', self.pins):
            with self.assertRaisesRegex(ValueError, 'Unexpected upstream blob'):
                lab.patch_sources({**self.sources, lab.DETECT: self.sources[lab.DETECT] + b'\n'})

    def test_wrong_file_set(self):
        for sources in ({}, {**self.sources, 'extra': b'x'}):
            with self.assertRaisesRegex(ValueError, 'file set'):
                lab.patch_sources(sources)

    def test_ambiguous_and_missing_anchors(self):
        for source in ('old old', 'other'):
            with self.assertRaisesRegex(ValueError, 'anchor'):
                lab.replace_once(source, 'old', 'new')

    def test_actual_pin_fixture_is_not_accepted(self):
        with self.assertRaisesRegex(ValueError, 'Unexpected upstream blob'):
            lab.patch_sources(self.sources)

    def test_wrong_revision_and_dirty_tree_rejected_before_writing(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            for answers, error in [([str(root), '0'*40], 'Wrong Godot'),
                                   ([str(root), lab.UPSTREAM, ' M source'], 'must be clean')]:
                with patch.object(lab, 'git', side_effect=answers):
                    with self.assertRaisesRegex(ValueError, error):
                        lab.prepare(root)
            self.assertEqual(list(root.iterdir()), [])

    def test_successful_prepare_records_only_three_paths(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory).resolve()
            for path, data in self.sources.items():
                target = root / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
            answers = [str(root), lab.UPSTREAM, '', '\n'.join(self.pins)]
            with patch.object(lab, 'BLOBS', self.pins), patch.object(lab, 'git', side_effect=answers):
                result = lab.prepare(root)
            self.assertEqual(set(result['files']), set(self.pins))
            self.assertFalse(result['runtime_certified'])
            self.assertFalse(result['native_build_certified'])
            for path, item in result['files'].items():
                self.assertEqual(item['before'], self.pins[path])
                self.assertEqual(item['after'], lab.blob((root / path).read_bytes()))


if __name__ == '__main__':
    unittest.main(verbosity=2)
