import unittest
import numpy as np
from prototype_power_return import RATE, FRAMES, SAVED, FADE, variants, longest_silence, wav

class ReturnTests(unittest.TestCase):
    def test_return_order_and_tail(self):
        p=np.full((7*RATE,2),.1,dtype=np.float32); p[-2*RATE:]=0
        b=np.full((SAVED+FRAMES,2),.2,dtype=np.float32)
        a,c,early=variants(p,b,2)
        self.assertEqual(early,4*RATE)
        np.testing.assert_array_equal(a[:early],c[:early])
        self.assertAlmostEqual(float(a[6*RATE,0]),.2)
        self.assertAlmostEqual(float(c[early+FADE,0]),.2)
        self.assertEqual(longest_silence(a),2.)
        self.assertLess(longest_silence(c),.06)
        self.assertEqual(len(wav(c)),44+4*FRAMES)
    def test_invalid(self):
        with self.assertRaises(ValueError):variants(np.zeros((1,2)),np.zeros((1,2)),2)
        with self.assertRaises(ValueError):wav(np.ones((1,2)))

if __name__=='__main__':unittest.main()
