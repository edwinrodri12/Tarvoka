"""Independent gate tests; synthetic mutations do not represent V95 renders."""
import io
import unittest
from PIL import Image
import review_sniper_native_evidence as audit


class GateTests(unittest.TestCase):
    def setUp(self):
        self.old = dict.fromkeys(audit.KEYS, (1000, 40, 40, 20, 10, 1024))
        self.new = {k: tuple(a+b for a,b in zip(v,audit.DELTA)) if k.startswith('infantry_sniper:') and k.endswith(':13') else v for k,v in self.old.items()}

    def test_delta(self):
        self.assertEqual(audit.compare_resources(self.old,self.new)['unchanged_configurations'],152)

    def test_each_resource_mutation(self):
        for key in ('infantry_sniper:0:8','infantry_sniper:7:13','infantry_medic:0:13','line:0:13'):
            for index in range(6):
                with self.subTest(key=key,index=index):
                    wrong=dict(self.new)
                    values=list(wrong[key]); values[index]+=1; wrong[key]=tuple(values)
                    with self.assertRaisesRegex(ValueError,'wrong resource delta'):
                        audit.compare_resources(self.old,wrong)

    def test_missing_model(self):
        self.new.pop('infantry_sniper:7:13')
        with self.assertRaisesRegex(ValueError,'wrong model identities'):
            audit.compare_resources(self.old,self.new)

    def test_strict_json(self):
        for data in (b'{"a":1,"a":2}',b'{"a":NaN}',b'{"a":Infinity}'):
            with self.subTest(data=data), self.assertRaises(ValueError): audit.strict_json(data)

    def test_alpha_and_dimensions(self):
        def encoded(im):
            stream=io.BytesIO();im.save(stream,'PNG');return stream.getvalue()
        im=Image.new('RGBA',(10,10),(10,20,30,255))
        self.assertEqual(audit.png(encoded(im),(10,10)).mode,'RGB')
        im.putpixel((5,5),(10,20,30,254))
        with self.assertRaisesRegex(ValueError,'transparent'):audit.png(encoded(im),(10,10))
        with self.assertRaisesRegex(ValueError,'dimensions'):audit.png(encoded(im),(11,10))

    def test_macros_require_visible_distinction(self):
        names=sorted(audit.PHASES)
        macros={n:Image.new('RGB',(100,100),(i*30,40,50)) for i,n in enumerate(names)}
        audit.check_macros(macros)
        macros[names[1]]=macros[names[0]].copy()
        macros[names[1]].putpixel((1,1),(250,250,250))
        self.assertEqual(audit.pixel_changes(macros[names[0]],macros[names[1]]),1)
        with self.assertRaisesRegex(ValueError,'insufficient independent macro change'):
            audit.check_macros(macros)

    def test_head_region(self):
        base=Image.new('RGB',(840,700),(20,20,20));other=base.copy()
        self.assertFalse(audit.isolated(base,other,audit.LINEUP_ROI,'test'))
        for coord in [(325,250),(389,309)]:other.putpixel(coord,(21,20,20))
        self.assertTrue(audit.isolated(base,other,audit.LINEUP_ROI,'test'))
        for coord in [(324,250),(390,309),(325,249),(389,310),(606,280)]:
            wrong=other.copy();wrong.putpixel(coord,(21,20,20))
            with self.subTest(coord=coord),self.assertRaisesRegex(ValueError,'outside permitted'):
                audit.isolated(base,wrong,audit.LINEUP_ROI,'test')


if __name__=='__main__':
    unittest.main()
