"""Synthetic guard cases for natural Android draw/clock receipts."""
import copy
import unittest
from verify_m03_android_touch import validate_clock,CLOCK_NAMES,CLOCK_STEPS

class NaturalClockContract(unittest.TestCase):
    def setUp(self):
        self.rows=[]
        phases=(0.2,0.25,0.0,0.14,0.0,0.25,0.0,0.5,1.0)
        actions=("move","attack","idle","idle","idle","idle","idle","sink","sink")
        impacts=("","","","bullet","","explosive","","","")
        playing=(True,True,False,False,False,False,False,True,False)
        for i,(label,step,phase,action,impact,play) in enumerate(zip(CLOCK_NAMES,CLOCK_STEPS,phases,actions,impacts,playing)):
            self.rows.append(dict(label=label,step=step,frame=10+i*5,tick_ms=1000+i*100,
                                  phase=phase,action=action,impact=impact,playing=play))

    def test_valid_clock(self):
        result=validate_clock(self.rows)
        self.assertEqual(set(result),{"attack","bullet","explosive","sink"})
        self.assertTrue(all(x["frames"]==5 and x["elapsed_ms"]==100 for x in result.values()))

    def test_reject_missing_automatic_completion(self):
        del self.rows[2]
        with self.assertRaisesRegex(ValueError,"clock inventory"):validate_clock(self.rows)

    def test_reject_same_frame(self):
        self.rows[2]["frame"]=self.rows[1]["frame"]
        with self.assertRaisesRegex(ValueError,"frame order"):validate_clock(self.rows)

    def test_reject_backward_clock(self):
        self.rows[2]["tick_ms"]=self.rows[1]["tick_ms"]-1
        with self.assertRaisesRegex(ValueError,"frame order"):validate_clock(self.rows)

    def test_reject_invisible_flash_phase(self):
        self.rows[1]["phase"]=0.42
        with self.assertRaisesRegex(ValueError,"natural flash"):validate_clock(self.rows)

    def test_reject_invisible_impact_phase(self):
        self.rows[3]["phase"]=0.01
        with self.assertRaisesRegex(ValueError,"natural bullet"):validate_clock(self.rows)

    def test_reject_unfinished_impact(self):
        self.rows[4]["impact"]="bullet"
        with self.assertRaisesRegex(ValueError,"automatic completion"):validate_clock(self.rows)

    def test_reject_unfinished_sink(self):
        self.rows[-1]["phase"]=0.9
        with self.assertRaisesRegex(ValueError,"sinking completion"):validate_clock(self.rows)

    def test_reject_nonfinite_phase(self):
        self.rows[3]["phase"]=float("nan")
        with self.assertRaisesRegex(ValueError,"clock fields"):validate_clock(self.rows)

if __name__=="__main__":unittest.main()
