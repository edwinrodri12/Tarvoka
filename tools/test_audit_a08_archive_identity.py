"""Archive ingestion and provenance tests. Fixtures are synthetic, not Godot evidence."""
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile

from PIL import Image
import audit_a08_experiment as audit


class ArchiveIdentity(unittest.TestCase):
    SOURCE = 'a' * 40

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name) / 'test.zip'
        frame = {'width': 966, 'height': 720}
        model = {'frames': {angle: frame.copy() for angle in audit.ANGLES}}
        self.receipt = {'source_commit': self.SOURCE, 'failures': 0,
                        'variants': [{'lod': lod, 'faction': faction, 'reference': 'b' * 64}
                                     for lod, faction in sorted(audit.KEYS)],
                        'final': model, 'approved': model, 'bastion': model}
        image = Image.new('RGBA', (966, 720), (40, 80, 120, 255))
        for x in range(40):
            image.putpixel((x, 0), (x, 80, 120, 255))
        self.image = image

    def write(self, *, mode='RGBA', omit=None, duplicate=None):
        stream = io.BytesIO()
        self.image.convert(mode).save(stream, format='PNG')
        data = stream.getvalue()
        with zipfile.ZipFile(self.path, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            z.writestr('a08-production/receipt.json', json.dumps(self.receipt))
            for tag in ('final', 'approved', 'bastion'):
                for angle in audit.ANGLES:
                    name = f'a08-production/{tag}_{angle}.png'
                    if name != omit:
                        z.writestr(name, data)
                    if name == duplicate:
                        with warnings.catch_warnings():
                            warnings.simplefilter('ignore', UserWarning)
                            z.writestr(name, data)
        return hashlib.sha256(self.path.read_bytes()).hexdigest()

    def test_real_archive_path_and_per_frame_identity(self):
        sha = self.write()
        bundle = audit.archive(self.path, sha, self.SOURCE)
        result = audit.evidence_identity(sha, bundle)
        self.assertEqual(result['archive_sha256'], sha)
        self.assertEqual(result['source_commit'], self.SOURCE)
        self.assertEqual(set(result['rgba_sha256']), {'final', 'approved', 'bastion'})
        expected = hashlib.sha256(self.image.tobytes()).hexdigest()
        for frames in result['rgba_sha256'].values():
            self.assertEqual(set(frames), set(audit.ANGLES))
            self.assertEqual(set(frames.values()), {expected})

    def test_invalid_commit_and_hash(self):
        with self.assertRaisesRegex(ValueError, 'invalid expected archive'):
            audit.archive(self.path, 'short', self.SOURCE)
        with self.assertRaisesRegex(ValueError, 'invalid expected source'):
            audit.archive(self.path, 'a' * 64, 'short')

    def test_mismatched_hash(self):
        self.write()
        with self.assertRaisesRegex(ValueError, 'archive SHA256 mismatch'):
            audit.archive(self.path, '0' * 64, self.SOURCE)

    def test_wrong_receipt_source(self):
        sha = self.write()
        with self.assertRaisesRegex(ValueError, 'receipt source'):
            audit.archive(self.path, sha, 'c' * 40)

    def test_boolean_faction_not_integer(self):
        self.receipt['variants'][1]['faction'] = False
        with self.assertRaisesRegex(ValueError, 'invalid variant key'):
            audit.archive(self.path, self.write(), self.SOURCE)

    def test_invalid_geometry_digest(self):
        self.receipt['variants'][0]['reference'] = 'not-a-hash'
        with self.assertRaisesRegex(ValueError, 'geometry digest'):
            audit.archive(self.path, self.write(), self.SOURCE)

    def test_rgb_without_native_alpha_rejected(self):
        with self.assertRaisesRegex(ValueError, 'native PNG channel'):
            audit.archive(self.path, self.write(mode='RGB'), self.SOURCE)

    def test_missing_and_duplicate_png(self):
        name = 'a08-production/final_front.png'
        for kwargs in ({'omit': name}, {'duplicate': name}):
            with self.subTest(kwargs=kwargs), self.assertRaisesRegex(ValueError, 'missing or duplicate PNG'):
                audit.archive(self.path, self.write(**kwargs), self.SOURCE)


if __name__ == '__main__':
    unittest.main()
