import unittest
from audit_api36_back_variants import bridge_count
class CallbackTests(unittest.TestCase):
    def test_exact(self):
        self.assertEqual(bridge_count("noise\nI/TARVOKA_BACK_BRIDGE( 3881): committed\n","3881",True),1)
        self.assertEqual(bridge_count("noise","3881",False),0)
    def test_reject_missing_duplicate_wrong_pid(self):
        row="I/TARVOKA_BACK_BRIDGE( 3881): committed"
        for log in ("",row+"\n"+row,row.replace("3881","3882"),row.replace("committed","cancelled")):
            with self.assertRaises(ValueError):bridge_count(log,"3881",True)
        with self.assertRaises(ValueError):bridge_count(row,"3881",False)
    def test_invalid_pid(self):
        with self.assertRaises(ValueError):bridge_count("",".*",False)
if __name__=="__main__":unittest.main(verbosity=2)
