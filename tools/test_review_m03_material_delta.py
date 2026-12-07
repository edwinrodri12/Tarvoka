"""Synthetic pixel statistics tests; not a substitute for native images."""
import unittest
from review_m03_material_delta import pixel_stats,receipts,faction_region_stats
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
class FactionRegionContract(unittest.TestCase):
    def test_material_change_outside_identity(self):
        old=bytes([80,80,80,100,100,100,60,60,60])
        new=bytes([80,80,80,100,100,100,40,40,40])
        ov=bytes([120,80,80,100,100,100,60,60,60])
        nv=bytes([120,80,80,100,100,100,40,40,40])
        x=faction_region_stats(old,new,ov,nv)
        self.assertEqual(x['before_contrast'],1)
        self.assertEqual(x['after_contrast'],1)
        self.assertEqual(x['contrast_mask_xor'],0)
        self.assertEqual(x['material_overlap'],0)
        self.assertEqual(x['contrast_delta_over_3'],0)
    def test_reject_faction_mask_shift(self):
        base=bytes([80,80,80,100,100,100])
        with self.assertRaisesRegex(ValueError,'region changed'):
            faction_region_stats(base,base,bytes([120,80,80,100,100,100]),bytes([80,80,80,140,100,100]))
    def test_reject_overlapping_cosmetic_change(self):
        old=bytes([80,80,80,100,100,100])
        new=bytes([60,80,80,100,100,100])
        with self.assertRaisesRegex(ValueError,'overlaps faction contrast'):
            faction_region_stats(old,new,bytes([120,80,80,100,100,100]),bytes([100,80,80,100,100,100]))
    def test_reject_large_signed_contrast_change(self):
        base=bytes([80,80,80,80,80,80])
        with self.assertRaisesRegex(ValueError,'signed contrast changed'):
            faction_region_stats(base,base,bytes([120,80,80,120,80,80]),bytes([80,120,80,80,120,80]))
    def test_reject_absent_faction_identity(self):
        base=bytes([80,80,80])
        with self.assertRaisesRegex(ValueError,'missing faction contrast'):
            faction_region_stats(base,base,base,base)

if __name__=='__main__':
    unittest.main()
