"""Synthetic fixtures only: verify fail-closed audit behavior, not native rendering."""
import copy, hashlib, json, struct, tempfile, unittest
from pathlib import Path
from PIL import Image, ImageDraw
from review_guard_mask_studio_modes import audit, inspect_guard_pack, PREFIX, PACK_STEMS, MODES, NAMES, BUDGETS, LAYOUTS, BASES

COMMIT='a'*40
def pack_fixture(stems=PACK_STEMS, bad=None):
    records=[]
    for stem in stems:
        compiled=PREFIX+stem+'.gdc'
        records.extend(((PREFIX+stem+'.gd.remap',('[remap]\n\npath="'+compiled+'"\n').encode()),(compiled,b'GDSC'+stem.encode()+bytes(16))))
    if bad=='duplicate':records.append(records[0])
    index=bytearray();data=bytearray()
    for name,payload in records:
        if bad=='remap' and name.endswith('.remap'):payload=b'incorrect remap'
        if bad=='header' and name.endswith('.gdc'):payload=b'bad compiled script'
        raw=name.encode();raw+=bytes(-len(raw)%4)
        index+=struct.pack('<I',len(raw))+raw
        index+=struct.pack('<QQ16sI',len(data),len(payload),hashlib.md5(payload).digest(),int(bad=='encrypted'))
        data+=payload
    base=100+len(index)
    pack=bytearray(struct.pack('<4sIIIIIQ',b'GDPC',2,4,3,0,0,base)+bytes(64)+struct.pack('<I',len(records))+index+data)
    if bad=='md5':pack[-1]^=1
    if bad=='bounds':pack=pack[:-1]
    return bytes(pack)


BUNDLE=pack_fixture()
H=hashlib.sha256(BUNDLE).hexdigest()
K='b'*64

class AuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.p=Path(self.tmp.name)
        self.bundle=self.p/'index.pck';self.bundle.write_bytes(BUNDLE)
        (self.p/'studio-version.json').write_text(json.dumps({'source_commit':COMMIT,'bundle_sha256':H,'guard_mask_studio_modes_sha256':K}))
        self.r={'source_commit':COMMIT,'bundle_sha256':H,'guard_mask_studio_modes_sha256':K,'studio_base':BASES[0],'rows':[]}
        for w,h,mobile in LAYOUTS:
            camera={'actor':'1','viewport':'2','lod':8,'active':True,'size':1.0}
            row={'width':w,'height':h,'mobile':mobile,'camera':camera,'holder':[.1,.1,.9,.9],'package':{'url':'http://127.0.0.1:8139/index.pck','sha256':H,'bytes':len(BUNDLE)},'frames':[],'input':[{'trusted':True,'target':'CANVAS','kind':'touchstart' if mobile else 'pointerdown'} for _ in range(13)]}
            row['scroll_setup']={'initial':{'visible':[.1,.2,.4,.3]},'final':{'visible':[]},'moves':[]} if mobile else None
            if mobile:row['input'].append({'trusted':True,'target':'CANVAS','kind':'touchmove'})
            for i in range(9):
                j=i%4;name=f'{w}x{h}_{i}_{MODES[j]}.png';p=self.p/name
                im=Image.new('RGBA',(w,h),(0,0,0,255));draw=ImageDraw.Draw(im)
                if j:draw.rectangle((200,200,200+9*j,209),fill=(255,50*j,0,255))
                im.save(p)
                ids=('11','12','13') if j==0 else ('21','22','13') if j==1 else ('21','22','23') if j==2 else ('21','22','24')
                counts=(80,80,44) if j==0 else (160,160,44) if j==1 else (160,160,192)
                parts=[{'name':n,'mesh_id':ids[k],'material_id':'9' if j==3 and k==2 else '8','triangles':counts[k],'normal_map':j==3 and k==2} for k,n in enumerate(NAMES)]
                receipt=None if i==0 else {'serial':i,'previous':(i-1)%4,'current':j,'accepted':True,'same_actor':True,'same_camera':True,'same_viewport':True}
                row['frames'].append({'file':name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'mode':MODES[j],'triangles':BUDGETS[j],'camera':copy.deepcopy(camera),'parts':parts,'receipt':receipt,'scrolls':1 if mobile and i==1 else 0,'changed':0 if j==0 else (9*j+1)*10})
            self.r['rows'].append(row)
        (self.p/'mobile-scroll.jsonl').write_text(json.dumps({'key':'mask_studio_mode','dir':1,'before':{'value':0},'after':{'value':5},'buttonBefore':[.1,.8,.2,.9],'buttonAfter':[.1,.4,.2,.5]})+'\n')
    def tearDown(self):self.tmp.cleanup()
    def run_audit(self,bundle=True,base=BASES[0]):
        (self.p/'report.json').write_text(json.dumps(self.r))
        return audit(self.p,COMMIT,self.bundle if bundle else None,base)
    def test_good(self):
        a=self.run_audit();self.assertTrue(a['bundle_checked']);self.assertEqual(a['frames'],18)
        self.assertEqual(len(a['packed_scripts']['resources']),2*len(PACK_STEMS))
        archived=self.run_audit(False)
        self.assertFalse(archived['bundle_checked']);self.assertIsNone(archived['packed_scripts'])
    def test_each_compiled_dependency_is_mandatory(self):
        for missing in PACK_STEMS:
            with self.subTest(missing=missing),self.assertRaisesRegex(ValueError,'missing compiled Guard resource'):
                inspect_guard_pack(pack_fixture(tuple(x for x in PACK_STEMS if x!=missing)))
    def test_optional_panel_inventory(self):
        extras=('InfantryGuardHelmetPanelReview','InfantryGuardEarPanelReview')
        payload=pack_fixture((*PACK_STEMS,*extras))
        self.assertEqual(len(inspect_guard_pack(payload)['resources']),24)
        self.assertEqual(len(inspect_guard_pack(payload,extras)['resources']),28)
        for missing in extras:
            with self.subTest(missing=missing),self.assertRaisesRegex(ValueError,'missing compiled Guard resource'):
                inspect_guard_pack(pack_fixture(tuple(s for s in (*PACK_STEMS,*extras) if s!=missing)),extras)
        for invalid in (('A08BomberV1',),(PACK_STEMS[0],),(extras[0],extras[0]),('../invalid',)):
            with self.subTest(invalid=invalid),self.assertRaisesRegex(ValueError,'invalid optional'):
                inspect_guard_pack(payload,invalid)
    def test_compiled_resource_corruption(self):
        for mode in ('duplicate','remap','header','encrypted','md5','bounds'):
            with self.subTest(mode=mode),self.assertRaises(ValueError):
                inspect_guard_pack(pack_fixture(bad=mode))
    def test_recomputed_outer_hash_cannot_hide_corrupted_inner_package(self):
        payload=pack_fixture(bad='md5');h=hashlib.sha256(payload).hexdigest()
        self.bundle.write_bytes(payload)
        m=json.loads((self.p/'studio-version.json').read_text());m['bundle_sha256']=h
        (self.p/'studio-version.json').write_text(json.dumps(m));self.r['bundle_sha256']=h
        for row in self.r['rows']:row['package'].update(sha256=h,bytes=len(payload))
        with self.assertRaisesRegex(ValueError,'internal MD5 mismatch'):self.run_audit()
    def test_public_exact_origin(self):
        self.r['studio_base']=BASES[1]
        for row in self.r['rows']:row['package']['url']=BASES[1]+'index.pck'
        self.assertTrue(self.run_audit(base=BASES[1])['bundle_checked'])
        with self.assertRaisesRegex(ValueError,'wrong browser studio origin'):self.run_audit()
    def test_public_rejects_local_receipt(self):
        self.r['studio_base']=BASES[1]
        with self.assertRaisesRegex(ValueError,'invalid browser package receipt'):self.run_audit(base=BASES[1])
    def test_reject_unsupported_origin(self):
        with self.assertRaisesRegex(ValueError,'unsupported Guard mode origin'):self.run_audit(base='https://example.invalid/')
    def test_public_reject_query_or_redirect_receipt(self):
        self.r['studio_base']=BASES[1]
        for row in self.r['rows']:row['package']['url']=BASES[1]+'index.pck?different=1'
        with self.assertRaisesRegex(ValueError,'invalid browser package receipt'):self.run_audit(base=BASES[1])
    def test_bad_package(self):
        self.bundle.write_bytes(b'wrong')
        with self.assertRaisesRegex(ValueError,'package mismatch'):self.run_audit()
    def test_bad_warm_id(self):
        self.r['rows'][0]['frames'][5]['parts'][0]['mesh_id']='44'
        with self.assertRaisesRegex(ValueError,'warm resource'):self.run_audit()
    def test_forged_raster(self):
        f=self.r['rows'][0]['frames'][2];f['changed']+=1
        with self.assertRaisesRegex(ValueError,'pixel receipt'):self.run_audit()
    def test_changed_restore(self):
        f=self.r['rows'][0]['frames'][4];p=self.p/f['file']
        im=Image.open(p).convert('RGBA');im.putpixel((300,300),(255,0,0,255));im.save(p);f['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError,'pixel receipt'):self.run_audit()
    def test_bad_serial(self):
        self.r['rows'][0]['frames'][3]['receipt']['serial']=99
        with self.assertRaisesRegex(ValueError,'serial'):self.run_audit()
    def test_missing_touch(self):
        self.r['rows'][1]['input']=[e for e in self.r['rows'][1]['input'] if e['kind']!='touchmove']
        with self.assertRaisesRegex(ValueError,'touch drag'):self.run_audit()
    def test_visible_at_start(self):
        self.r['rows'][1]['scroll_setup']['final']['visible']=[.1,.2,.4,.3]
        with self.assertRaisesRegex(ValueError,'not concealed'):self.run_audit()
    def test_missing_selector_reveal(self):
        self.r['rows'][1]['frames'][1]['scrolls']=0
        with self.assertRaisesRegex(ValueError,'first actual selector reveal'):self.run_audit()
    def test_mismatched_selector_scroll_count(self):
        self.r['rows'][1]['frames'][1]['scrolls']=2
        with self.assertRaisesRegex(ValueError,'inconsistent actual'):self.run_audit()
    def test_bad_scroll(self):
        (self.p/'mobile-scroll.jsonl').write_text(json.dumps({'key':'mask_studio_mode','dir':1,'before':{'value':5},'after':{'value':0},'buttonBefore':[0,.8,1,.9],'buttonAfter':[0,.4,1,.5]})+'\n')
        with self.assertRaisesRegex(ValueError,'scroll movement'):self.run_audit()

if __name__=='__main__':unittest.main()
