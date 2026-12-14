"""Synthetic negative controls for shoulder browser evidence, not rendering proof."""
import copy,hashlib,json,unittest
from PIL import Image,ImageDraw
import test_review_guard_pack_textile_webgl as pack_tests
from test_review_guard_mask_studio_modes import pack_fixture
from test_review_guard_visor_laminate_webgl import callback
from review_guard_mask_studio_modes import PACK_STEMS,BASES
from review_guard_shoulder_panel_webgl import audit,EXTRAS,KEY,EXTRA,LAYERS

class ShoulderEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.f=pack_tests.PackAuditTests()
        self.f.setUp()
        self.addCleanup(self.f.tearDown)
        self.root=self.f.root
        self.bundle=self.f.bundle
        self.source=self.f.trusted_sources()
        p=self.source/'scripts'/'ui'/(EXTRA+'.gd')
        p.write_bytes(b'fictional shoulder source')
        self.f.manifest[KEY]=self.f.report[KEY]=hashlib.sha256(p.read_bytes()).hexdigest()
        self.f.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS,EXTRA)))
        for row in self.f.report['rows']:
            row['camera']['yaw']=180
            w,h=row['width'],row['height']
            baseline=row['frames'][0]['textile']
            pack=copy.deepcopy(row['frames'][1]['textile'])
            hardware=[dict(id=str(300+j),mesh_id=str(400+j),material_id=str(500+j),visible=j not in (1,4)) for j in range(6)]
            states=[]
            for on in (False,True):
                states.append(dict(actor='1',active=on,hardware=hardware,parts=[dict(name=name,mesh_id=str(600+j+10*int(on)),material_id=str(700+j+10*int(on)),triangles=44,normal_map=on,albedo_map=on,roughness_map=on) for j,name in enumerate(('Hombrera_-1','Hombrera_1'))]))
            for i,frame in enumerate(row['frames']):
                frame.pop('textile')
                frame['shoulders']=copy.deepcopy(states[i%2])
                frame['camera']['yaw']=180
                frame['independent']['pack_textile']=copy.deepcopy(pack)
            other=row['frames'][0]['independent']
            layers={key:other[key] for key in LAYERS}
            row['panel_receipts']=[]
            for key in LAYERS:
                for i,on in enumerate((False,True),1):
                    current=copy.deepcopy(layers)
                    current[key]['active']=on
                    row['panel_receipts'].append(dict(key=key,receipt=callback(i,on),shoulders=copy.deepcopy(states[1]),layers=current))
            for mode in row['mode_receipts']:
                for k in ('textile','helmet','ears','visor','chest'):mode.pop(k)
                mode['shoulders']=copy.deepcopy(states[1])
                mode['layers']=copy.deepcopy(layers)
            kind='touchstart' if row['mobile'] else 'pointerdown'
            row['input'] += [dict(trusted=True,target='CANVAS',kind=kind) for _ in range(2)]
            if row['mobile']:
                for move in row['scroll_setup']['moves']:move['key']='shoulder_panel'
        scroll=pack_tests.scroll();scroll['key']='shoulder_panel'
        (self.root/'mobile-scroll.jsonl').write_text(json.dumps(scroll)+'\n')
    def verify(self,base=BASES[0]):
        (self.root/'report.json').write_text(json.dumps(self.f.report))
        (self.root/'studio-version.json').write_text(json.dumps(self.f.manifest))
        return audit(self.root,self.bundle,pack_tests.COMMIT,self.source,base)
    def test_valid(self):
        r=self.verify()
        self.assertTrue(r['source_checked'])
        self.assertEqual(r['frames'],10)
        self.assertEqual(len(r['packed_scripts']['resources']),36)
    def test_public_origin(self):
        self.f.report['studio_base']=BASES[1]
        for r in self.f.report['rows']:r['package']['url']=BASES[1]+'index.pck'
        self.assertTrue(self.verify(BASES[1])['bundle_checked'])
        with self.assertRaises(ValueError):self.verify()
    def test_forged_source(self):
        self.f.manifest[KEY]=self.f.report[KEY]='0'*64
        with self.assertRaisesRegex(ValueError,'trusted shoulder source'):self.verify()
    def test_changed_source(self):
        (self.source/'scripts'/'ui'/(EXTRA+'.gd')).write_bytes(b'stale')
        with self.assertRaisesRegex(ValueError,'trusted shoulder source'):self.verify()
    def test_missing_compiled(self):
        self.f.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS)))
        with self.assertRaisesRegex(ValueError,'missing compiled'):self.verify()
    def test_bad_md5(self):
        self.f.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS,EXTRA),bad='md5'))
        with self.assertRaisesRegex(ValueError,'MD5'):self.verify()
    def test_wrong_camera(self):
        self.f.report['rows'][0]['camera']['yaw']=0
        with self.assertRaisesRegex(ValueError,'front camera'):self.verify()
    def test_missing_pad(self):
        self.f.report['rows'][0]['frames'][1]['shoulders']['parts'].pop()
        with self.assertRaisesRegex(ValueError,'paired resources'):self.verify()
    def test_hidden_hardware(self):
        self.f.report['rows'][0]['frames'][1]['shoulders']['hardware'][0]['visible']=False
        with self.assertRaisesRegex(ValueError,'shoulder hardware'):self.verify()
    def test_resource_replacement(self):
        self.f.report['rows'][0]['frames'][3]['shoulders']['parts'][1]['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'resource drift'):self.verify()
    def test_repeated_callback(self):
        self.f.report['rows'][0]['frames'][2]['receipt']['serial']=1
        with self.assertRaisesRegex(ValueError,'shoulder callback'):self.verify()
    def test_missing_pack(self):
        for frame in self.f.report['rows'][0]['frames']:frame['independent']['pack_textile']['active']=False
        with self.assertRaisesRegex(ValueError,'independent pack'):self.verify()
    def test_mask_mutation(self):
        self.f.report['rows'][0]['mode_receipts'][0]['shoulders']['parts'][0]['material_id']='999'
        with self.assertRaisesRegex(ValueError,'mask callback'):self.verify()
    def test_cross_panel_mutation(self):
        self.f.report['rows'][0]['panel_receipts'][0]['layers']['pack_textile']['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'panel resource drift'):self.verify()
    def test_touch_missing(self):
        row=self.f.report['rows'][1];row['input']=[x for x in row['input'] if x['kind']!='touchmove']
        with self.assertRaisesRegex(ValueError,'real mobile reveal'):self.verify()
    def test_wrong_scroll_key(self):
        p=self.root/'mobile-scroll.jsonl';s=json.loads(p.read_text());s['key']='pack_textile';p.write_text(json.dumps(s)+'\n')
        with self.assertRaisesRegex(ValueError,'scroll evidence'):self.verify()
    def test_forged_restored_png(self):
        frame=self.f.report['rows'][0]['frames'][2]
        p=self.root/frame['file']
        im=Image.new('RGBA',(1280,720),(0,0,0,255));ImageDraw.Draw(im).rectangle((200,200,209,209),fill=(255,0,0,255));im.save(p)
        frame['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError,'raster'):self.verify()

if __name__=='__main__':unittest.main()
