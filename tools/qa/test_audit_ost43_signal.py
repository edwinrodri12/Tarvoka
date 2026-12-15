import unittest
import numpy as np
from audit_ost43_signal import RATE, measure


class SignalTests(unittest.TestCase):
    def sine(self):
        t = np.arange(RATE * 2, dtype=np.float64) / RATE
        return np.repeat((0.2 * np.sin(2 * np.pi * 220 * t)).astype(np.float32)[:, None], 2, axis=1)

    def test_periodic(self):
        s = measure(self.sine(), -8.0, True)
        self.assertEqual(s['frames'], RATE * 2)
        self.assertEqual(s['listening_flags'], [])
        self.assertAlmostEqual(s['playback_peak_dbfs'], -21.979, places=2)

    def test_boundary_and_nonloop(self):
        x = self.sine()
        x[-1] = 0.4
        self.assertEqual(measure(x, -8.0, True)['listening_flags'], ['loop_boundary_listening'])
        self.assertEqual(measure(x, -8.0, False)['listening_flags'], [])

    def test_silence(self):
        x = self.sine()
        x[:RATE // 5] = 0
        x[-RATE // 5:] = 0
        s = measure(x, -8, False)
        self.assertEqual(s['leading_below_floor_seconds'], 0.2)
        self.assertEqual(s['trailing_below_floor_seconds'], 0.2)
        with self.assertRaisesRegex(ValueError, 'below inspection floor'):
            measure(np.zeros_like(x), -8, False)

    def test_corruption(self):
        x = self.sine()
        x[0] = np.nan
        with self.assertRaisesRegex(ValueError, 'Invalid decoded'):
            measure(x, -8, True)
        x[0] = 1.0
        with self.assertRaisesRegex(ValueError, 'full scale'):
            measure(x, -8, True)
        with self.assertRaisesRegex(ValueError, 'Invalid decoded'):
            measure(x[:, 0], -8, True)


if __name__ == '__main__':
    unittest.main()
