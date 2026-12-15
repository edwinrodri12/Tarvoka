import unittest
from audit_sfx_loop_seam import WIDTH, flagged, seam_stats, taper


class SeamTest(unittest.TestCase):
    def test_positive_odd_jump(self):
        x=[9001]+[100]*(2*WIDTH)+[-9000]
        y=taper(x)
        self.assertEqual(sum(x),sum(y));self.assertEqual(len(x),len(y))
        self.assertEqual(abs(y[0]-y[-1]),1)
        self.assertEqual(y[WIDTH:-WIDTH],x[WIDTH:-WIDTH])

    def test_negative_even_jump(self):
        x=[-9000]+[0]*(2*WIDTH)+[9000]
        y=taper(x)
        self.assertEqual(sum(y),0);self.assertEqual(y[0],y[-1])

    def test_zero_jump(self):
        x=[5]+[2]*(2*WIDTH)+[5]
        self.assertEqual(taper(x),x)

    def test_short_rejected(self):
        with self.assertRaises(ValueError): taper([1,2])
        with self.assertRaises(ValueError): seam_stats([1,2])

    def test_overflow_rejected(self):
        x=[20000,-32768]+[0]*(2*WIDTH)+[-20000]
        with self.assertRaisesRegex(ValueError,'clip'): taper(x)

    def test_relative_threshold(self):
        self.assertTrue(flagged({'interior_rank':.999,'jump_fs':.3}))
        self.assertFalse(flagged({'interior_rank':.94,'jump_fs':.6}))
        self.assertFalse(flagged({'interior_rank':1.,'jump_fs':.1}))

    def test_rank_uses_interior(self):
        x=[10000]+[0]*(2*WIDTH)+[-10000]
        s=seam_stats(x)
        self.assertEqual(s['interior_rank'],1.0)
        self.assertEqual(s['jump_s16'],20000)
        self.assertEqual(s['interior_max_s16'],10000)


if __name__=='__main__':
    unittest.main()
