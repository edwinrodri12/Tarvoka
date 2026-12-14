"""Synthetic negative controls; actual raster proof remains a separate Godot export."""
import copy,hashlib,json,unittest
from PIL import Image,ImageDraw
import test_review_guard_shoulder_panel_webgl as shoulders
import test_review_guard_pack_textile_webgl as pack
from test_review_guard_mask_studio_modes import pack_fixture
from test_review_guard_visor_laminate_webgl import callback
from review_guard_mask_studio_modes import PACK_STEMS,BASES
from review_guard_combined_body_finishes_webgl import audit,HELPERS,EXTRAS,EXTRA,STATES,TOGGLES,NAMES
class CombinedBodyEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.fixture=shoulders.ShoulderEvidenceTests()
        self.fixture.setUp()
        self.addCleanup(self.fixture.doCleanups)
        self.f=self.fixture.f
        self.root=self.f.root;self.bundle=self.f.bundle;self.source=self.fixture.source
        for stem,key in (*HELPERS[:2],HELPERS[-1]):
            p=self.source/'scripts'/'ui'/(stem+'.gd');p.write_bytes(stem.encode())
            self.f.manifest[key]=self.f.report[key]=hashlib.sha256(p.read_bytes()).hexdigest()
        self.f.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS,EXTRA,*[s for s,_ in HELPERS[:2]])))
        for row in self.f.report['rows']:
            w,h=row['width'],row['height'];first=row['frames'][0]
            other=copy.deepcopy(first['independent'])
            other['shoulder_panel']=copy.deepcopy(row['frames'][1]['shoulders'])
            details={}
            for key in NAMES:
                sole=key=='sole_surface'
                names=['V2_Suela_-1','V2_Suela_1'] if sole else ['ReceptorFusil','CulataFusil','OpticaFusil','V2_GuardamanosFusil']
                hardware=[dict(id=str(4000+i),mesh_id=str(4100+i),material_id=str(4200+i),visible=i not in (2,6)) for i in range(8)] if sole else [dict(id=str(5000+i),mesh_id=str(5100+i),material_id=str(5200+i),name='fixed'+str(i)) for i in range(7)]
                for on in (False,True):
                    parts=[]
                    for i,name in enumerate(names):
                        contact=not sole and i==3
                        p=dict(name=name,mesh_id=str(6000+i+100*int(on and not contact)),material_id=str(7000+i+100*int(on)),triangles=64 if sole else 44 if on and not contact else 12,normal_map=on,albedo_map=on,roughness_map=on)
                        if not sole:p['contact']=contact
                        parts.append(p)
                    details[key,on]=dict(active=on,actor='1',parts=parts,hardware=hardware)
                    if not sole:details[key,on]['triangle_delta']=96 if on else 0
            row['frames']=[];serials={}
            for i,state in enumerate(STATES):
                name=f'{w}x{h}_{i}.png';p=self.root/name
                im=Image.new('RGBA',(w,h),(0,0,0,255));d=ImageDraw.Draw(im)
                if state[0]:d.rectangle((200,200,209,209),fill=(50,100,200,255))
                if state[1]:d.rectangle((240,200,249,209),fill=(200,50,100,255))
                im.save(p)
                key=TOGGLES[i-1] if i else None
                q=None
                if key:
                    serials[key]=serials.get(key,0)+1;q=callback(serials[key],state[NAMES.index(key)])
                frame=dict(file=name,sha256=hashlib.sha256(p.read_bytes()).hexdigest(),state=list(state),key=key,receipt=q,scrolls=1 if row['mobile'] and i==1 else 0,changed=100 if i else 0,camera=row['camera'],details={k:details[k,on] for k,on in zip(NAMES,state)},independent=other,triangles=5496+(96 if state[1] else 0),meshes=67,transparent=0)
                row['frames'].append(copy.deepcopy(frame))
            if row['mobile']:
                for move in row['scroll_setup']['moves']:move['key']='sole_surface'
        scroll=pack.scroll();scroll['key']='sole_surface'
        (self.root/'mobile-scroll.jsonl').write_text(json.dumps(scroll)+'\n')
    def verify(self,base=BASES[0]):
        (self.root/'report.json').write_text(json.dumps(self.f.report))
        (self.root/'studio-version.json').write_text(json.dumps(self.f.manifest))
        return audit(self.root,self.bundle,pack.COMMIT,self.source,base)
    def test_valid(self):
        r=self.verify()
        self.assertTrue(r['source_checked']);self.assertEqual(r['frames'],18)
        self.assertEqual(len(r['packed_scripts']['resources']),40)
    def test_public_origin(self):
        self.f.report['studio_base']=BASES[1]
        for r in self.f.report['rows']:r['package']['url']=BASES[1]+'index.pck'
        self.assertTrue(self.verify(BASES[1])['bundle_checked'])
        with self.assertRaises(ValueError):self.verify()
    def test_forged_source(self):
        key=HELPERS[0][1];self.f.manifest[key]=self.f.report[key]='0'*64
        with self.assertRaisesRegex(ValueError,'trusted detail source'):self.verify()
    def test_changed_adapter(self):
        (self.source/'scripts/ui/BastionStudioAdapter.gd').write_bytes(b'stale')
        with self.assertRaisesRegex(ValueError,'trusted detail source'):self.verify()
    def test_missing_compiled(self):
        self.f.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS,EXTRA,HELPERS[0][0])))
        with self.assertRaisesRegex(ValueError,'missing compiled'):self.verify()
    def test_contact_mesh_changed(self):
        self.f.report['rows'][0]['frames'][2]['details']['equipment_shell']['parts'][3]['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'contact geometry'):self.verify()
    def test_bad_triangle_count(self):
        self.f.report['rows'][0]['frames'][2]['triangles']=5496
        with self.assertRaisesRegex(ValueError,'frame identity'):self.verify()
    def test_sole_visibility(self):
        self.f.report['rows'][0]['frames'][1]['details']['sole_surface']['hardware'][2]['visible']=True
        with self.assertRaisesRegex(ValueError,'sole visibility'):self.verify()
    def test_independent_shoulder_changed(self):
        self.f.report['rows'][0]['frames'][1]['independent']['shoulder_panel']['active']=False
        with self.assertRaisesRegex(ValueError,'frame identity'):self.verify()
    def test_repeated_callback(self):
        self.f.report['rows'][0]['frames'][3]['receipt']['serial']=1
        with self.assertRaisesRegex(ValueError,'native callback'):self.verify()
    def test_resource_replaced(self):
        self.f.report['rows'][0]['frames'][7]['details']['sole_surface']['parts'][0]['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'resource drift'):self.verify()
    def test_missing_touch(self):
        row=self.f.report['rows'][1];row['input']=[x for x in row['input'] if x['kind']!='touchmove']
        with self.assertRaisesRegex(ValueError,'mobile reveal'):self.verify()
    def test_bad_restored_pixels(self):
        frame=self.f.report['rows'][0]['frames'][4];p=self.root/frame['file']
        im=Image.new('RGBA',(1280,720),(0,0,0,255));ImageDraw.Draw(im).rectangle((240,200,249,209),fill=(255,0,0,255));im.save(p)
        frame['sha256']=hashlib.sha256(p.read_bytes()).hexdigest();frame['changed']=100
        with self.assertRaisesRegex(ValueError,'exact state restore'):self.verify()
if __name__=='__main__':unittest.main()
