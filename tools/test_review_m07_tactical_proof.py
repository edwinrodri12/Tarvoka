import json
import struct
import tempfile
import unittest
import warnings
import zlib
from pathlib import Path
from zipfile import ZipFile
from review_m07_tactical_proof import audit, sha, BASE_SOURCES, AI_SOURCES, CORE_SOURCES, STAGES, BASE_FRAMES

HEAD = 'a' * 40
CHECKOUT = 'b' * 40
PASS = 'PASS M07 V1.5: 27 variants, 135 budget states and sixteen rendered views'


def png(width=900, height=650, alpha=255, uniform=False, variant=0, compression=-1):
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)
    pixel = bytes((15, 45, 67, alpha))
    second = pixel if uniform else bytes((100 + variant, 120, 140, alpha))
    row = b'\0' + (pixel + second) * (width // 2) + pixel * (width % 2)
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(row * height, compression)) + chunk(b'IEND', b'')


class TacticalProofTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.images = {name: png(variant=i) for i, name in enumerate(
            BASE_FRAMES + tuple(name for _, frames in STAGES.values() for name in frames))}

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.native = Path(self.tmp.name) / 'native.zip'
        self.diag = Path(self.tmp.name) / 'diag.zip'
        self.n = {'M07LandingShipV1.gd': b'art', 'M07StudioControlsV1.gd': b'controls', 'workload.json': b'{}'}
        self.proof = {'schema': 1, 'revision': '1.5', 'states': 135, 'candidate_head': HEAD,
                      'source_commit': CHECKOUT, 'art_sha256': sha(b'art'), 'controls_sha256': sha(b'controls'),
                      'workload_sha256': sha(b'{}')}
        self.hashes = {path: 'f' * 64 for path in BASE_SOURCES | AI_SOURCES}
        self.hashes['scripts/ui/M07LandingShipV1.gd'] = sha(b'art')
        self.hashes['scripts/ui/M07StudioControlsV1.gd'] = sha(b'controls')
        self.d = {'godot-version.txt': b'4.3.stable.official.77dcf97d8\n',
                  'm07.log': ('\n'.join(marker + ' fixture' for marker, _ in STAGES.values()) + '\n' + PASS + '\n').encode(),
                  'auditor-tests.log': b'Ran 72 tests in 1.0s\n\nOK\n'}
        self.d.update(self.images)
        self.identity_extra = ''

    def run_audit(self, stage='ai_navigation', head=HEAD, expected_hashes=None, require_core_sources=False):
        self.n['native-proof.json'] = json.dumps(self.proof).encode()
        self.d['source-identity.txt'] = (f'candidate_head={HEAD}\ncheckout={CHECKOUT}\n' +
            ''.join(f'{h}  {p}\n' for p, h in sorted(self.hashes.items())) + self.identity_extra).encode()
        for path, entries in ((self.native, self.n), (self.diag, self.d)):
            with ZipFile(path, 'w') as archive:
                for name, data in entries.items():
                    archive.writestr(name, data)
        return audit(self.native, self.diag, head, stage, expected_hashes, require_core_sources)

    def rejects(self, message, **kwargs):
        with self.assertRaisesRegex(ValueError, message):
            self.run_audit(**kwargs)

    def test_complete(self):
        r = self.run_audit(expected_hashes=self.hashes)
        self.assertEqual(len(r['frames']), 8)
        self.assertEqual(r['source_receipt_paths'], 17)
        self.assertEqual(len({f['sampled_rgb_sha256'] for f in r['frames'].values()}), 8)

    def test_player_historical_coverage(self):
        self.hashes = {p: h for p, h in self.hashes.items() if p not in AI_SOURCES}
        self.d['m07.log'] = ('M07 LIVE ORDERS: fixture\n' + PASS + '\n').encode()
        self.assertEqual(len(self.run_audit(stage='player')['frames']), 4)

    def test_wrong_candidate(self):
        self.rejects('mismatched candidate', head='c' * 40)

    def test_wrong_checkout(self):
        self.proof['source_commit'] = 'c' * 40
        self.rejects('mismatched candidate')

    def test_wrong_art(self):
        self.n['M07LandingShipV1.gd'] = b'changed'
        self.rejects('mismatched art')

    def test_wrong_workload(self):
        self.n['workload.json'] = b'changed'
        self.rejects('mismatched workload')

    def test_boolean_schema(self):
        self.proof['schema'] = True
        self.rejects('invalid native proof identity')

    def test_incomplete_source_receipt(self):
        del self.hashes['scripts/core/BasicAI.gd']
        self.rejects('incomplete source receipt')

    def test_historical_core_source_receipts_optional(self):
        self.assertFalse(self.run_audit()['core_source_receipts'])

    def test_required_core_source_receipts(self):
        self.rejects('incomplete strict core source receipt', require_core_sources=True)
        self.hashes.update({path: 'e' * 64 for path in CORE_SOURCES})
        self.assertTrue(self.run_audit(require_core_sources=True)['core_source_receipts'])

    def test_every_core_source_required(self):
        self.hashes.update({path: 'e' * 64 for path in CORE_SOURCES})
        for path in sorted(CORE_SOURCES):
            with self.subTest(path=path):
                del self.hashes[path]
                self.rejects('incomplete strict core source receipt', require_core_sources=True)
                self.hashes[path] = 'e' * 64

    def test_duplicate_source_identity(self):
        self.identity_extra = f'candidate_head={HEAD}\n'
        self.rejects('duplicate source identity')

    def test_expected_hashes(self):
        self.rejects('source receipt differs', expected_hashes={})

    def test_failed_log(self):
        self.d['m07.log'] += b'FAIL: assertion\n'
        self.rejects('failed or errored native log')

    def test_no_success(self):
        self.d['m07.log'] = self.d['m07.log'].replace(PASS.encode(), b'')
        self.rejects('missing unique native success')

    def test_failed_auditor(self):
        self.d['auditor-tests.log'] = b'Ran 72 tests in 1.0s\n\nFAILED (failures=1)\n'
        self.rejects('failed or incomplete auditor')

    def test_missing_marker(self):
        self.d['m07.log'] = self.d['m07.log'].replace(b'M07 AI NAVIGATION:', b'MISSING:')
        self.rejects('missing unique tactical marker')

    def test_missing_frame(self):
        del self.d['m07-ai-navigation.png']
        self.rejects('missing tactical framebuffer')

    def test_uniform_frame(self):
        self.d['m07-battle-fleet.png'] = png(uniform=True)
        self.rejects('uniform tactical framebuffer')

    def test_transparent_frame(self):
        self.d['m07-battle-fleet.png'] = png(alpha=0)
        self.rejects('not opaque')

    def test_wrong_dimensions(self):
        self.d['m07-battle-fleet.png'] = png(width=899)
        self.rejects('dimensions changed')

    def test_corrupt_frame(self):
        self.d['m07-battle-fleet.png'] = b'not a png'
        self.rejects('invalid PNG header')

    def test_reused_player_frame(self):
        self.d['m07-live-impact.png'] = self.d['m07-live-move.png']
        self.rejects('reused tactical framebuffer', stage='player')

    def test_reused_enemy_sink_frame(self):
        self.d['m07-ai-sinking.png'] = self.d['m07-ai-impact.png']
        self.rejects('reused tactical framebuffer', stage='ai_attack')

    def test_reused_navigation_frame(self):
        self.d['m07-ai-navigation.png'] = self.d['m07-ai-sinking.png']
        self.rejects('reused tactical framebuffer')

    def test_reencoded_player_frame_rejected(self):
        original = self.d['m07-live-move.png']
        reencoded = png(variant=1, compression=0)
        self.assertNotEqual(sha(original), sha(reencoded))
        self.d['m07-live-impact.png'] = reencoded
        self.rejects('reused tactical framebuffer', stage='player')

    def test_repeated_impact_context_allowed(self):
        self.d['m07-ai-first-impact.png'] = self.d['m07-ai-impact.png']
        self.assertEqual(len(self.run_audit()['frames']), 8)

    def test_wrong_godot_version(self):
        self.d['godot-version.txt'] = b'4.4.stable.official\n'
        self.rejects('wrong Godot version')

    def test_duplicate_zip_entry(self):
        self.run_audit()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with ZipFile(self.diag, 'a') as archive:
                archive.writestr('m07.log', self.d['m07.log'])
        with self.assertRaisesRegex(ValueError, 'duplicate archive member'):
            audit(self.native, self.diag, HEAD)


if __name__ == '__main__':
    unittest.main()
