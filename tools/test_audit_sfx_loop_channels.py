"""Synthetic channel/input fixtures; not evidence from an audio engine."""
from array import array
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
import audit_sfx_loop_channels as a


class ChannelProof(unittest.TestCase):
    def test_separate_channels(self):
        data = array('f', [.12, -.08, .08, -.12, .12, -.08, .08, -.12])
        stats = a.channel_stats(data, 0, 4)
        self.assertAlmostEqual(stats['left']['mean'], .1)
        self.assertAlmostEqual(stats['right']['mean'], -.1)
        self.assertAlmostEqual(stats['left']['ac_rms'], .02)
        self.assertAlmostEqual(sum(v['mean'] for v in stats.values()), 0.)
        with self.assertRaises(ValueError):
            a.compare_channels(stats, stats)
        centered = a.channel_stats(array('f', [.02,.02,-.02,-.02,.02,.02,-.02,-.02]), 0, 4)
        a.compare_channels(stats, centered)
        with self.assertRaises(ValueError):
            a.compare_channels(stats, dict(centered, right=stats['right']))

    def test_invalid_intervals(self):
        data = array('f', [0., 0., float('nan'), 0.])
        for start, count in [(-1,1),(0,0),(0,3),(True,1),(1,1)]:
            with self.subTest(start=start, count=count), self.assertRaises(ValueError):
                a.channel_stats(data, start, count)

    def reference(self):
        return {cue: {'frames': 10, 'before_pcm_sha256': 'a'*64, 'candidate_pcm_sha256': 'b'*64} for cue in a.CUES}

    def inputs(self, mode, name):
        names = a.CUES + a.EXTRA if name == 'mixed' else (name,)
        return {cue: {'bytes': 20, 'pcm_sha256': ('a' if mode == 'v32' else 'b')*64 if cue in a.CUES else 'c'*64} for cue in names}

    def test_input_corruption(self):
        row = {'mode':'v33','name':'boat_light','inputs':self.inputs('v33','boat_light')}
        a.check_inputs(row, self.reference())
        for wrong in [{}, {'boat_light':{'bytes':18,'pcm_sha256':'b'*64}}, {'boat_light':{'bytes':20,'pcm_sha256':'a'*64}}, {'boat_light':{'bytes':True,'pcm_sha256':'b'*64}}, {'boat_light':{'bytes':20,'pcm_sha256':'x'*64}}]:
            with self.subTest(wrong=wrong), self.assertRaises(ValueError):
                a.check_inputs(dict(row, inputs=wrong), self.reference())
        with self.assertRaises(ValueError):
            a.reference_rows(b'{}')

    def test_complete_proof_and_mutants(self):
        with TemporaryDirectory() as tmp:
            root = Path(tmp)
            rows = []
            for name in (*a.CUES, 'mixed'):
                for mode in ('v32','v33'):
                    bias = .02 if mode == 'v32' else 0.
                    data = array('f', [v for i in range(8) for v in ((.05 if i%2==0 else -.05)+bias, (.05 if i%2==0 else -.05)+bias)] + [0.]*4)
                    raw = data.tobytes()
                    filename = f'{mode}_{name}.f32le'
                    (root/filename).write_bytes(raw)
                    rows.append({'mode':mode,'name':name,'file':filename,'frames':10,'steady_start':0,'steady_count':8,'tail_count':2,'sha256':hashlib.sha256(raw).hexdigest(),'inputs':self.inputs(mode,name)})
            proof = a.verify(root, rows, self.reference())
            self.assertEqual(proof['single_pairs'],10)
            self.assertEqual(len(proof['windows']),22)
            self.assertFalse(proof['release_approved'])
            self.assertFalse(proof['native_origin_independently_verified'])
            rows[-1]['inputs']['rain']['pcm_sha256'] = 'd'*64
            with self.assertRaisesRegex(ValueError,'unchanged mixed'):
                a.verify(root, rows, self.reference())
            rows[-1]['inputs']['rain']['pcm_sha256'] = 'c'*64
            first = root/rows[0]['file']
            first.write_bytes(b'\0'*80)
            with self.assertRaisesRegex(ValueError,'capture changed'):
                a.verify(root, rows, self.reference())
            with self.assertRaisesRegex(ValueError,'inventory'):
                a.verify(root, rows[:-1], self.reference())


if __name__ == '__main__':
    unittest.main()
