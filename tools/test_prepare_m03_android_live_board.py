import unittest
from prepare_m03_android_live_board import authored_revision,substitute

class PrepareContract(unittest.TestCase):
    def test_exact_revision(self):
        self.assertEqual(authored_revision('root.set_meta("m03_art_revision","1.40")'),"1.40")
    def test_missing_revision(self):
        with self.assertRaises(ValueError):authored_revision("nothing")
    def test_duplicate_revision(self):
        with self.assertRaises(ValueError):authored_revision('root.set_meta("m03_art_revision","1.39")\nroot.set_meta("m03_art_revision","1.40")')
    def test_exact_staging_anchor(self):self.assertEqual(substitute("before TOKEN after","TOKEN","1.39"),"before 1.39 after")
    def test_duplicate_anchor(self):
        with self.assertRaises(ValueError):substitute("TOKEN TOKEN","TOKEN","1.39")
    def test_missing_anchor(self):
        with self.assertRaises(ValueError):substitute("nothing","TOKEN","1.39")
if __name__=="__main__":unittest.main()
