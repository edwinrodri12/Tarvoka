"""Synthetic filesystem tests; actual master verification is a separate CI gate."""
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import build_ost43_review as review


class ReviewArchiveTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.music = self.root / 'repo/assets/audio/music'
        self.music.mkdir(parents=True)
        self.output = self.root / 'output/review.zip'
        self.tracks = []
        for i in range(43):
            name = f'track_{i:02d}'
            raw = f'OGG fixture {i}'.encode()
            (self.music/(name+'.ogg')).write_bytes(raw)
            self.tracks.append(dict(id=name,title=name,category='fixture',context='fixture',
                seconds=10.0,loop=i<29,gain_db=-2.0,sha256=hashlib.sha256(raw).hexdigest()))
        self.write_manifest()
        self.receipt = {'tracks':[dict(id=t['id'],sha256=t['sha256']) for t in self.tracks]}
        mock = patch.object(review,'verify',return_value=self.receipt)
        mock.start()
        self.addCleanup(mock.stop)

    def write_manifest(self):
        (self.music/'soundtrack_manifest.json').write_text(json.dumps({'tracks':self.tracks}),encoding='utf-8')

    def build(self, output=None):
        review.build(self.root/'repo', output or self.output)

    def assert_no_temps(self):
        self.assertEqual(list(self.output.parent.glob('.ost43-review-*')),[])

    def test_complete_deterministic_zip(self):
        self.build()
        second = self.output.with_name('second.zip')
        self.build(second)
        self.assertEqual(self.output.read_bytes(),second.read_bytes())
        with zipfile.ZipFile(self.output) as z:
            self.assertIsNone(z.testzip())
            self.assertEqual(len(z.namelist()),47)
            self.assertEqual(z.read('music/track_00.ogg'),b'OGG fixture 0')
            self.assertIn(b'track_42',z.read('index.html'))
        self.assert_no_temps()

    def test_existing_output_untouched(self):
        self.output.parent.mkdir()
        self.output.write_bytes(b'prior')
        with self.assertRaises(FileExistsError):
            self.build()
        self.assertEqual(self.output.read_bytes(),b'prior')
        self.assert_no_temps()

    def test_dangling_output_link_untouched(self):
        self.output.parent.mkdir()
        target=self.output.with_name('missing.zip')
        self.output.symlink_to(target)
        with self.assertRaises(FileExistsError):
            self.build()
        self.assertTrue(self.output.is_symlink())
        self.assertFalse(target.exists())
        self.assert_no_temps()

    def test_master_changed_during_build(self):
        (self.music/'track_42.ogg').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Original changed'):
            self.build()
        self.assertFalse(self.output.exists())
        self.assert_no_temps()

    def test_manifest_hash_changed(self):
        self.tracks[-1]['sha256']='0'*64
        self.write_manifest()
        with self.assertRaisesRegex(ValueError,'Original changed'):
            self.build()
        self.assertFalse(self.output.exists())
        self.assert_no_temps()

    def test_duplicate_track(self):
        self.tracks[-1]=self.tracks[0].copy()
        self.write_manifest()
        with self.assertRaisesRegex(ValueError,'Incorrect original catalog'):
            self.build()
        self.assertFalse(self.output.exists())
        self.assert_no_temps()

    def test_failed_write_cleans_stage(self):
        with patch.object(zipfile.ZipFile,'writestr',side_effect=OSError('disk write failed')):
            with self.assertRaisesRegex(OSError,'disk write failed'):
                self.build()
        self.assertFalse(self.output.exists())
        self.assert_no_temps()

    def test_concurrent_publish_preserved(self):
        link=os.link
        def race(src,dst):
            Path(dst).write_bytes(b'concurrent output')
            link(src,dst)
        with patch.object(review.os,'link',side_effect=race):
            with self.assertRaises(FileExistsError):
                self.build()
        self.assertEqual(self.output.read_bytes(),b'concurrent output')
        self.assert_no_temps()


if __name__=='__main__':
    unittest.main()
