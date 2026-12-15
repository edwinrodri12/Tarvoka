import unittest
from audit_sfx_bank_boundaries import shot_boundary, round_div, audition, FADE, REPEATS, DIVISOR
from audit_sfx_loop_center import unpack_wav


class BoundariesTest(unittest.TestCase):
    def test_endpoints(self):
        x=[0]+[100]*200+[0]
        b=shot_boundary(x)
        self.assertEqual((b['first_s16'],b['last_s16']),(0,0))
        self.assertGreater(b['first64_rms_fs'],0)

    def test_nonzero_endpoints_exposed(self):
        b=shot_boundary([500]+[0]*128+[-700])
        self.assertEqual((b['first_s16'],b['last_s16']),(500,-700))

    def test_short_shot_rejected(self):
        with self.assertRaises(ValueError):shot_boundary([0,0])

    def test_rounding(self):
        self.assertEqual([round_div(x,4) for x in [-6,-2,-1,0,1,2,6]],[-2,-1,0,0,0,1,2])
        with self.assertRaises(ValueError):round_div(1,0)

    def test_audition_preserves_all_internal_joins(self):
        x=[12000]+[1000]*(2*FADE)+[-12000]
        _,s=unpack_wav(audition(x))
        self.assertEqual(len(s),len(x)*REPEATS)
        self.assertEqual((s[0],s[-1]),(0,0))
        self.assertEqual(s[FADE:-FADE],[round_div(v,DIVISOR) for v in (x*REPEATS)[FADE:-FADE]])
        self.assertEqual([s[k*len(x)]-s[k*len(x)-1] for k in range(1,REPEATS)],[6000]*(REPEATS-1))

    def test_no_loop_normalization(self):
        x=[4000]*(2*FADE+2)
        y=[8000]*len(x)
        _,a=unpack_wav(audition(x));_,b=unpack_wav(audition(y))
        self.assertEqual(max(b),2*max(a))

    def test_short_loop_rejected(self):
        with self.assertRaises(ValueError):audition([0]*(2*FADE))


if __name__=='__main__':unittest.main()
