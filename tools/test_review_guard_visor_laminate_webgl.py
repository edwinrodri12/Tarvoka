"""Synthetic negative controls; these do not claim to render Godot."""
import copy, hashlib, json, tempfile, unittest
from pathlib import Path
from PIL import Image, ImageDraw
from review_guard_visor_laminate_webgl import audit
from review_guard_mask_studio_modes import PACK_STEMS, BASES
from test_review_guard_mask_studio_modes import pack_fixture

COMMIT='a'*40
EXTRAS=('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview','InfantryGuardVisorLaminateReview')
KEYS=('guard_ear_panel_sha256','guard_helmet_panel_sha256','guard_visor_laminate_sha256')
def callback(serial,on):
    return dict(serial=serial,requested=on,active=on,accepted=True,same_actor=True,same_camera=True,same_viewport=True)
def scroll():
    return dict(key='visor_laminate',dir=1,before={'value':0},after={'value':5},buttonBefore=[.1,.8,.2,.9],buttonAfter=[.1,.4,.2,.5])

class OpticalAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
        self.bundle=self.root/'index.pck';self.bundle.write_bytes(pack_fixture((*PACK_STEMS,*EXTRAS)))
        self.manifest={'source_commit':COMMIT,'bundle_sha256':hashlib.sha256(self.bundle.read_bytes()).hexdigest(),**{k:str(i+1)*64 for i,k in enumerate(KEYS)}}
        self.report={**self.manifest,'studio_base':BASES[0],'rows':[]}
        for w,h,mobile in ((1280,720,False),(844,390,True)):
            camera=dict(actor='1',viewport='2',active=True,yaw=90,lod=8)
            helmet=dict(actor='1',mesh_id='31',material_id='32',active=True,normal_map=True,triangles=320)
            ears=dict(actor='1',active=True,parts=[dict(mesh_id=str(41+j),material_id=str(51+j),triangles=160,normal_map=True) for j in range(2)])
            other=[dict(mesh_id='61',material_id='62',triangles=112,visible=True,opaque=True),
                   *[dict(mesh_id=p['mesh_id'],material_id=p['material_id'],triangles=160,visible=True,opaque=True) for p in ears['parts']],
                   dict(mesh_id='63',material_id='64',triangles=12,visible=False,opaque=True)]
            states=[dict(actor='1',mesh_id=str(71+j),material_id=str(81+j),triangles=112,active=bool(j),albedo_map=bool(j),roughness_map=bool(j),reflection_hidden=True) for j in range(2)]
            row=dict(width=w,height=h,mobile=mobile,camera=camera,holder=[.1,.1,.9,.9],package=dict(url=BASES[0]+'index.pck',sha256=self.manifest['bundle_sha256'],bytes=self.bundle.stat().st_size),frames=[],panel_receipts=[],mode_receipts=[],input=[dict(trusted=True,target='CANVAS',kind='touchstart' if mobile else 'pointerdown') for _ in range(19)],scroll_setup=dict(initial={'visible':[.1,.2,.4,.3]},final={'visible':[]},moves=[scroll()]) if mobile else None)
            if mobile:row['input'].append(dict(trusted=True,target='CANVAS',kind='touchmove'))
            for i in range(5):
                on=i%2==1;name=f'{w}x{h}_{i}.png';p=self.root/name
                im=Image.new('RGBA',(w,h),(0,0,0,255))
                if on:ImageDraw.Draw(im).rectangle((200,200,209,209),fill=(50,100,200,255))
                im.save(p)
                row['frames'].append(copy.deepcopy(dict(file=name,sha256=hashlib.sha256(p.read_bytes()).hexdigest(),active=on,visor=states[int(on)],triangles=5496,receipt=callback(i,on) if i else None,scrolls=1 if mobile and i==1 else 0,changed=100 if on else 0,camera=camera,other_parts=other,helmet=helmet,ears=ears,mask={'mode':'original'})))
            for key in ('helmet_panel','ear_panel'):
                for i,on in enumerate((False,True),1):
                    x=dict(key=key,receipt=callback(i,on),visor=states[1],helmet=helmet,ears=ears)
                    selected='helmet' if key=='helmet_panel' else 'ears';x[selected]={**x[selected],'active':on}
                    row['panel_receipts'].append(copy.deepcopy(x))
            for j in range(1,5):
                q=dict(serial=j,previous=j-1,current=j%4,accepted=True,same_actor=True,same_camera=True,same_viewport=True)
                row['mode_receipts'].append(copy.deepcopy(dict(receipt=q,mode=('original','rounded','continuous','pbr')[j%4],visor=states[1],helmet=helmet,ears=ears,triangles=(5496,5656,5804,5804)[j%4])))
            self.report['rows'].append(row)
        (self.root/'mobile-scroll.jsonl').write_text(json.dumps(scroll())+'\n')
    def tearDown(self):self.tmp.cleanup()
    def verify(self,base=BASES[0]):
        (self.root/'report.json').write_text(json.dumps(self.report))
        (self.root/'studio-version.json').write_text(json.dumps(self.manifest))
        return audit(self.root,self.bundle,COMMIT,base)
    def set_bundle(self,data):
        self.bundle.write_bytes(data);h=hashlib.sha256(data).hexdigest()
        self.manifest['bundle_sha256']=self.report['bundle_sha256']=h
        for r in self.report['rows']:r['package'].update(sha256=h,bytes=len(data))
    def test_valid(self):
        result=self.verify()
        self.assertEqual(result['frames'],10);self.assertEqual(len(result['packed_scripts']['resources']),30)
    def test_public_origin(self):
        self.report['studio_base']=BASES[1]
        for row in self.report['rows']:row['package']['url']=BASES[1]+'index.pck'
        self.assertTrue(self.verify(BASES[1])['bundle_checked'])
        with self.assertRaisesRegex(ValueError,'origin'):self.verify()
    def test_corrupt_inner_pck(self):
        self.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS),bad='md5'))
        with self.assertRaisesRegex(ValueError,'MD5'):self.verify()
    def test_missing_optical_compiled(self):
        self.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS[:2])))
        with self.assertRaisesRegex(ValueError,'missing compiled'):self.verify()
    def test_forged_source_hash(self):
        self.report[KEYS[-1]]=self.manifest[KEYS[-1]]='not a hash'
        with self.assertRaisesRegex(ValueError,'source mismatch'):self.verify()
    def test_warm_resource(self):
        self.report['rows'][0]['frames'][3]['visor']['mesh_id']='900'
        with self.assertRaisesRegex(ValueError,'resource state'):self.verify()
    def test_raster_restoration(self):
        f=self.report['rows'][0]['frames'][2];p=self.root/f['file']
        with Image.open(p) as old:im=old.convert('RGBA')
        im.putpixel((200,200),(255,0,0,255));im.save(p)
        f['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError,'raster'):self.verify()
    def test_unrelated_head_resources(self):
        for f in self.report['rows'][0]['frames']:f['other_parts'][1]['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'identity mismatch'):self.verify()
    def test_duplicate_panel_callback(self):
        self.report['rows'][0]['panel_receipts'][1]['receipt']['serial']=1
        with self.assertRaisesRegex(ValueError,'panel serial'):self.verify()
    def test_duplicate_mask_callback(self):
        self.report['rows'][0]['mode_receipts'][1]['receipt']['serial']=1
        with self.assertRaisesRegex(ValueError,'mask callback'):self.verify()
    def test_wrong_mobile_initial(self):
        self.report['rows'][1]['scroll_setup']['final']['visible']=[.1,.2,.4,.3]
        with self.assertRaisesRegex(ValueError,'not concealed'):self.verify()
    def test_wrong_scroll_count(self):
        self.report['rows'][1]['frames'][1]['scrolls']=2
        with self.assertRaisesRegex(ValueError,'scroll count'):self.verify()
    def test_bad_scroll_direction(self):
        (self.root/'mobile-scroll.jsonl').write_text(json.dumps({**scroll(),'dir':0})+'\n')
        with self.assertRaisesRegex(ValueError,'scrollbar'):self.verify()
    def test_missing_trusted_touch(self):
        self.report['rows'][1]['input']=[e for e in self.report['rows'][1]['input'] if e['kind']!='touchmove']
        with self.assertRaisesRegex(ValueError,'mobile reveal'):self.verify()
    def test_camera_identity(self):
        self.report['rows'][0]['camera']['lod']=13
        with self.assertRaisesRegex(ValueError,'profile camera'):self.verify()
    def test_extra_png(self):
        (self.root/'extra.png').write_bytes(b'x')
        with self.assertRaisesRegex(ValueError,'unexpected PNG'):self.verify()

if __name__=='__main__':unittest.main()
