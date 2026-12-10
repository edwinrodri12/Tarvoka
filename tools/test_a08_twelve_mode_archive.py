"""Satin archive fixtures include exact one-channel locality and corrupt budgets."""
import unittest
from copy import deepcopy
from PIL import Image
from review_a08_twelve_mode_archive import PARTS,verify_satin,full_locality
class SatinTests(unittest.TestCase):
    def setUp(self):
        self.prior=dict(review='dorsal',focus='top',review_active=True,visible_meshes=128,triangles=5756,
                        ventral_stack=dict(requested=5,active=5,dorsal={'active':True},holder=[0,0,1,1]))
        self.rows=[dict(path=p,triangles=24,uv_count=72,visible=True,
                        screen_rect=[(10+i*50)/200,.25,(30+i*50)/200,.375]) for i,p in enumerate(sorted(PARTS))]
        self.info=deepcopy(self.prior)
        self.info['review']='satin'
        self.info['ventral_stack'].update(requested=6,active=6,satin=dict(active=True,mesh_delta=0,
            triangle_delta=0,materials=1,textures=2,size=[128,128],parts=self.rows))
        self.a=Image.new('RGB',(200,160));self.a.putdata([(x%251,(x*7)%251,(x*13)%251) for x in range(32000)])
        self.b=self.a.copy()
        parts=[]
        for i,p in enumerate(sorted(PARTS)):
            x=10+i*50;parts.append(dict(path=p,rect=[x-4,36,x+24,64],changed=100))
            for yy in range(42,52):
                for xx in range(x+2,x+12):
                    self.b.putpixel((xx,yy),tuple((c+128)%256 for c in self.a.getpixel((xx,yy))))
        region=[0,0,200,140]
        self.proof=dict(region=region,parts=parts,inside=200,outside=0,maxOutside=0,
            colorsBefore=len(set(self.a.crop(region).getdata())),colorsAfter=len(set(self.b.crop(region).getdata())))
    def raster(self):return full_locality(self.a,self.b,self.a,self.proof,self.rows,PARTS,True)
    def test_valid(self):
        self.assertEqual(verify_satin(self.info,self.prior),self.rows)
        self.assertEqual(self.raster()['inside'],200)
    def test_geometry(self):
        self.info['triangles']+=1
        with self.assertRaisesRegex(ValueError,'changed predecessor'):verify_satin(self.info,self.prior)
    def test_material_budget(self):
        self.info['ventral_stack']['satin']['textures']=3
        with self.assertRaisesRegex(ValueError,'resources'):verify_satin(self.info,self.prior)
    def test_duplicate_control(self):
        self.rows[1]['path']=self.rows[0]['path']
        with self.assertRaisesRegex(ValueError,'inventory'):verify_satin(self.info,self.prior)
    def test_hidden_control(self):
        self.rows[1]['visible']=False
        with self.assertRaisesRegex(ValueError,'inventory'):verify_satin(self.info,self.prior)
    def test_one_channel_outside(self):
        p=(0,159);r,g,b=self.a.getpixel(p);self.b.putpixel(p,((r+1)%256,g,b))
        with self.assertRaisesRegex(ValueError,'nonlocal full-frame'):self.raster()
    def test_projection(self):
        self.proof['parts'][0]['rect'][0]+=1
        with self.assertRaisesRegex(ValueError,'projection receipt'):self.raster()
if __name__=='__main__':unittest.main()
