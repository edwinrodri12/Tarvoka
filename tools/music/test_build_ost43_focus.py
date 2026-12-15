import io
import unittest
import wave
import numpy as np

from build_ost43_focus import RATE, excerpts, wav_bytes, focus


class FocusTests(unittest.TestCase):
    def test_exact_loop_order_and_gain(self):
        signal = np.zeros((RATE*8,2),dtype=np.float32)
        signal[:RATE*3] = [-.3,.2]
        signal[-RATE*3:] = [.4,-.5]
        result=excerpts(signal,True,-6.0)
        samples,join=result['seam']
        self.assertEqual(join,RATE*3)
        self.assertEqual(len(samples),RATE*6)
        np.testing.assert_array_equal(samples[:join],signal[-join:]*10**(-6/20))
        np.testing.assert_array_equal(samples[join:],signal[:join]*10**(-6/20))

    def test_separate_one_shot_edges(self):
        signal=np.zeros((RATE*14,2),dtype=np.float32)
        signal[:RATE*6]=.2
        signal[-RATE*6:]=-.3
        result=excerpts(signal,False,0.0)
        self.assertEqual(set(result),{'entry','tail'})
        np.testing.assert_array_equal(result['entry'][0],signal[:RATE*6])
        np.testing.assert_array_equal(result['tail'][0],signal[-RATE*6:])
        self.assertIsNone(result['entry'][1])
        self.assertIsNone(result['tail'][1])

    def test_wav_pcm_stereo(self):
        samples=np.array([[.25,-.5],[0,.75]],dtype=np.float32)
        with wave.open(io.BytesIO(wav_bytes(samples)),'rb') as w:
            self.assertEqual((w.getnchannels(),w.getsampwidth(),w.getframerate(),w.getnframes()),(2,2,RATE,2))
            self.assertEqual(np.frombuffer(w.readframes(2),dtype='<i2').tolist(),[8192,-16384,0,24575])

    def test_reject_invalid(self):
        for samples,loop,gain in [(np.zeros((1,1)),True,0),(np.zeros((1,2)),True,0),(np.full((10,2),float('nan')),False,0),(np.zeros((10,2)),False,1)]:
            with self.assertRaises(ValueError):
                excerpts(samples,loop,gain)
        with self.assertRaises(ValueError):
            wav_bytes(np.ones((3,2)))

    def test_approval_not_changed_by_review_flag(self):
        track=dict(id='estandarte_de_acero_v3',category='principal',loop=True)
        stats=dict(listening_flags=[],trailing_below_floor_seconds=2.38,leading_below_floor_seconds=0)
        row=focus(track,stats)
        self.assertEqual(row['artistic_status'],'documented_approval')
        self.assertIn('listen_to_low_level_loop_tail',row['technical_review_flags'])
        self.assertIsNone(row['review_verdict'])
        self.assertFalse(row['release_approved'])
        track=dict(id='poder_alianza_norte',category='poder',loop=False)
        row=focus(track,stats)
        self.assertEqual(row['artistic_status'],'pending_documented_approval')
        self.assertIn('check_intentional_ending_and_return_timing',row['technical_review_flags'])


if __name__=='__main__':
    unittest.main()
