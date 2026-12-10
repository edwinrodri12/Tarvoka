"""Synthetic pixel statistics tests; not a substitute for native images."""
import unittest
import struct
import zlib
from review_m03_material_delta import pixel_stats,receipts,faction_region_stats,effect_region_stats,native_frame_rgb,verify_native_inventory
from review_m03_evidence import frame_inventory
from review_m03_material_delta import radar_inventory_delta,verify_material_inventory,verify_native_radar_budget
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

class EffectRegionContract(unittest.TestCase):
    def test_own_revision_baseline(self):
        a=bytes([80,80,80,100,100,100])
        b=bytes([60,60,60,120,120,120])
        x=effect_region_stats(a,b,bytes([100,80,80,100,100,100]),bytes([80,60,60,120,120,120]))
        self.assertEqual((x['intersection'],x['union'],x['xor'],x['iou']),(1,1,0,1.0))
    def test_threshold_boundary(self):
        base=bytes([80,80,80])*100
        effect=bytes([100,80,80])*100
        one_missing=bytes([100,80,80])*99+bytes([80,80,80])
        two_missing=bytes([100,80,80])*98+bytes([80,80,80])*2
        self.assertEqual(effect_region_stats(base,base,effect,one_missing)['iou'],0.99)
        with self.assertRaisesRegex(ValueError,'footprint changed'):
            effect_region_stats(base,base,effect,two_missing)
    def test_reject_shift(self):
        base=bytes([80,80,80])*2
        with self.assertRaisesRegex(ValueError,'footprint changed'):
            effect_region_stats(base,base,bytes([100,80,80,80,80,80]),bytes([80,80,80,100,80,80]))
    def test_reject_absent_effect(self):
        base=bytes([80,80,80])
        with self.assertRaisesRegex(ValueError,'missing visible effect'):
            effect_region_stats(base,base,base,bytes([100,80,80]))
    def test_reject_invalid_buffer(self):
        with self.assertRaisesRegex(ValueError,'effect RGB buffer'):
            effect_region_stats(b'123',b'12',b'123',b'123')
    def test_delta_threshold_is_strict(self):
        base=bytes([80,80,80])*2
        effect=bytes([83,80,80,84,80,80])
        x=effect_region_stats(base,base,effect,effect)
        self.assertEqual(x['before_pixels'],1)

class NativeSunkContract(unittest.TestCase):
    @staticmethod
    def png(*, geometry=False, transparent=False, width=900, height=650):
        row=bytes([25,35,45,255])*width
        first=bytearray(row)
        if geometry:
            first[0]=100
        if transparent:
            first[3]=0
        raw=b'\x00'+bytes(first)+(b'\x00'+row)*(height-1)
        def chunk(kind,data):
            return struct.pack('>I',len(data))+kind+data+struct.pack('>I',zlib.crc32(kind+data)&0xffffffff)
        return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
    def test_uniform_sunk_only(self):
        data=self.png()
        self.assertEqual(native_frame_rgb('sunk.png',data),bytes([25,35,45])*(900*650))
        with self.assertRaisesRegex(ValueError,'uniform action framebuffer'):
            native_frame_rgb('move.png',data)
    def test_reject_single_visible_pixel_after_sinking(self):
        with self.assertRaisesRegex(ValueError,'visible geometry'):
            native_frame_rgb('sunk.png',self.png(geometry=True))
    def test_reject_transparent_background(self):
        with self.assertRaisesRegex(ValueError,'not opaque'):
            native_frame_rgb('sunk.png',self.png(transparent=True))

    def test_reject_equal_area_transposed_frame(self):
        for name in ('sunk.png','move.png'):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError,'native PNG dimensions'):
                native_frame_rgb(name,self.png(width=650,height=900))
    def test_reject_invalid_header(self):
        with self.assertRaisesRegex(ValueError,'native PNG header'):
            native_frame_rgb('sunk.png',b'not a png')

class NativeInventoryContract(unittest.TestCase):
    def test_exact_revision_inventory(self):
        names=frame_inventory('1.32')
        hashes={name:'a'*64 for name in names}
        archive={name:b'data' for name in names}
        archive['native-proof.json']=b'{}'
        verify_native_inventory(archive,hashes,'1.32')
        # Recomputed receipts cannot silently replace an unused frame.
        hashes['fake.png']=hashes.pop('view_0.png')
        archive['fake.png']=archive.pop('view_0.png')
        with self.assertRaisesRegex(ValueError,'native PNG inventory'):
            verify_native_inventory(archive,hashes,'1.32')
    def test_unreceipted_frame_rejected(self):
        names=frame_inventory('1.32')
        hashes={name:'a'*64 for name in names}
        archive={name:b'data' for name in names}
        archive['extra.png']=b'new'
        with self.assertRaisesRegex(ValueError,'native PNG inventory'):
            verify_native_inventory(archive,hashes,'1.32')

class RadarInventoryContract(unittest.TestCase):
    def test_only_exact_revision_pair(self):
        self.assertEqual(radar_inventory_delta('1.37','1.38'),1)
        for x,y,same in [('1.36','1.37',False),('1.38','1.37',False),('1.38','1.39',False),('1.37','1.38',True)]:
            self.assertEqual(radar_inventory_delta(x,y,same),0)
    def test_exact_one_material_and_no_other_changes(self):
        before={'distinct_materials':30,'draw_calls':235,'triangles':5900,'detail_frame':[1,2,3]}
        after=dict(before,distinct_materials=31)
        verify_material_inventory(before,after,1,'budget')
        for bad in (before,dict(after,distinct_materials=32),dict(after,draw_calls=236),dict(after,triangles=5901),dict(after,detail_frame=[1,2,4]),dict(after,extra=0)):
            with self.subTest(bad=bad),self.assertRaisesRegex(ValueError,'budget'):
                verify_material_inventory(before,bad,1,'budget')
        with self.assertRaisesRegex(ValueError,'budget'):
            verify_material_inventory(before,after,0,'budget')
    def test_exact_one_cached_mesh_and_unchanged_native_budget(self):
        before={'revision':'1.37','budgets':{'13':6496},'silhouettes':{'clean':[1,2]},'unique_resources':165,'instances':3960}
        after=dict(before,revision='1.38',unique_resources=166)
        verify_native_radar_budget(before,after)
        for bad in (dict(after,revision='1.39'),dict(after,unique_resources=165),dict(after,unique_resources=167),dict(after,instances=3961),dict(after,budgets={'13':6497}),dict(after,silhouettes={'clean':[1,3]})):
            with self.subTest(bad=bad),self.assertRaises(ValueError):
                verify_native_radar_budget(before,bad)

if __name__=='__main__':
    unittest.main()
