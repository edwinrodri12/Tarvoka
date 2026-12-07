"""Synthetic pixel statistics tests; not a substitute for native images."""
import unittest
from review_m03_material_delta import pixel_stats,receipts
class MaterialRasterContract(unittest.TestCase):
    def test_exact_and_highlights(self):
        a=bytes([255,255,255,225,225,225,40,40,40,200,200,200])
        b=bytes([240,240,240,225,225,225,50,50,50,198,198,198])
        x=pixel_stats(a,b)
        self.assertEqual(x['changed_over_3'],2)
        self.assertEqual(x['darkened_over_3'],1)
        self.assertEqual(x['brightened_over_3'],1)
        self.assertEqual(x['bright_delta'],{'200':-1,'225':0,'245':-1})
        self.assertEqual(pixel_stats(a,a)['changed_over_3'],0)
    def test_invalid_buffer(self):
        with self.assertRaisesRegex(ValueError,'RGB buffer'):
            pixel_stats(b'123',b'12')
    def test_duplicate_receipt(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            receipts((('a'*64+'  file\n')*2).encode())
if __name__=='__main__':
    unittest.main()
