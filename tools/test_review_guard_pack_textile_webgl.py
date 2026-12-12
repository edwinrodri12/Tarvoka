"""Synthetic contract fixtures; no claim of actual Godot rendering."""
import copy, hashlib, json, tempfile, unittest
from pathlib import Path
from PIL import Image, ImageDraw
from review_guard_pack_textile_webgl import audit, EXTRAS, KEYS, ATTACHMENTS
from review_guard_mask_studio_modes import PACK_STEMS, BASES
from test_review_guard_mask_studio_modes import pack_fixture
from test_review_guard_visor_laminate_webgl import callback

COMMIT='c'*40
def scroll():
    return dict(key='pack_textile',dir=1,before={'value':0},after={'value':5},buttonBefore=[.1,.8,.2,.9],buttonAfter=[.1,.4,.2,.5])
class PackAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name);self.bundle=self.root/'index.pck'
        self.bundle.write_bytes(pack_fixture((*PACK_STEMS,*EXTRAS)))
        self.manifest={'source_commit':COMMIT,'bundle_sha256':hashlib.sha256(self.bundle.read_bytes()).hexdigest(),**{k:str(i+1)*64 for i,k in enumerate(KEYS)}}
        self.report={**self.manifest,'studio_base':BASES[0],'rows':[]}
        for w,h,mobile in ((1280,720,False),(844,390,True)):
            camera=dict(actor='1',viewport='2',active=False,yaw=0,lod=8)
            def parts(counts,offset,hidden=-1):
                return [dict(name=f'part{offset+j}',mesh_id=str(offset+j),material_id=str(offset+j+100),triangles=n,visible=j!=hidden,opaque=True) for j,n in enumerate(counts)]
            head=parts([112,112,160,160,12],100,4);shell=parts([320,176,264],120)
            layers={
                'helmet_panel':dict(actor='1',active=True,mesh_id=shell[0]['mesh_id'],material_id=shell[0]['material_id'],triangles=320,normal_map=True),
                'ear_panel':dict(actor='1',active=True,parts=[dict(mesh_id=p['mesh_id'],material_id=p['material_id'],triangles=160,normal_map=True) for p in head[2:4]]),
                'visor_laminate':dict(actor='1',active=True,mesh_id=head[1]['mesh_id'],material_id=head[1]['material_id'],triangles=112,albedo_map=True,roughness_map=True,reflection_hidden=True)}
            other={**layers,'mask_studio_mode':{'mode':'original'},
                   'lower_body_review':dict(active=True,parts=parts([44]*5,140)),
                   'head_review':dict(active=True,parts=head),'shell_review':dict(active=True,parts=shell),
                   'mask_surface_review':dict(active=False,parts=parts([44,80,80],160)),
                   'armor_finish':{'parts':[dict(name=name,triangles=44,visible=True,opaque=True) for name in ('Hombrera_-1','V3_IdentidadRodillaMapa_-1','Hombrera_1','V3_IdentidadRodillaMapa_1')]},
                   'pack_finish':dict(panel_triangles=44,clasp_triangles=44,panel_visible=True,clasp_visible=True,legacy_hidden=True,same_material=True,opaque=True)}
            badges=[dict(name=name,mesh_id=str(50+j),material_id=str(60+j),visible=True) for j,name in enumerate(('V2_FaccionPechoArticulada','V3_IdentidadPechoMapa'))]
            chest=dict(actor='1',mesh_id='91',material_id='92',triangles=48,active=True,normal_map=True,albedo_map=True,roughness_map=True,badges=badges)
            layers['chest_panel']=chest
            other['chest_panel']=chest
            attachments=[dict(name=name,mesh_id=str(50+j),material_id=str(60+j),visible=j!=1) for j,name in enumerate(ATTACHMENTS)]
            states=[dict(actor='1',mesh_id=str(70+j),material_id=str(80+j),triangles=100,active=bool(j),normal_map=bool(j),albedo_map=bool(j),roughness_map=bool(j),attachments=attachments) for j in range(2)]
            row=dict(width=w,height=h,mobile=mobile,camera=camera,holder=[.1,.1,.9,.9],package=dict(url=BASES[0]+'index.pck',sha256=self.manifest['bundle_sha256'],bytes=self.bundle.stat().st_size),frames=[],panel_receipts=[],mode_receipts=[],input=[dict(trusted=True,target='CANVAS',kind='touchstart' if mobile else 'pointerdown') for _ in range(24)],scroll_setup=dict(initial={'visible':[.1,.2,.4,.3]},final={'visible':[]},moves=[scroll()]) if mobile else None)
            if mobile:row['input'].append(dict(trusted=True,target='CANVAS',kind='touchmove'))
            for i in range(5):
                on=i%2==1;name=f'{w}x{h}_{i}.png';p=self.root/name
                im=Image.new('RGBA',(w,h),(0,0,0,255))
                if on:ImageDraw.Draw(im).rectangle((200,200,209,209),fill=(50,100,200,255))
                im.save(p)
                row['frames'].append(copy.deepcopy(dict(file=name,sha256=hashlib.sha256(p.read_bytes()).hexdigest(),active=on,textile=states[int(on)],triangles=5496,meshes=67,transparent=0,receipt=callback(i,on) if i else None,scrolls=1 if mobile and i==1 else 0,changed=100 if on else 0,camera=camera,independent=other)))
            names={'helmet_panel':'helmet','ear_panel':'ears','visor_laminate':'visor','chest_panel':'chest'}
            for key in names:
                for i,on in enumerate((False,True),1):
                    x=dict(key=key,receipt=callback(i,on),textile=states[1],**{name:layers[k] for k,name in names.items()})
                    x[names[key]]={**x[names[key]],'active':on}
                    row['panel_receipts'].append(copy.deepcopy(x))
            for j in range(1,5):
                q=dict(serial=j,previous=j-1,current=j%4,accepted=True,same_actor=True,same_camera=True,same_viewport=True)
                row['mode_receipts'].append(copy.deepcopy(dict(receipt=q,mode=('original','rounded','continuous','pbr')[j%4],textile=states[1],triangles=(5496,5656,5804,5804)[j%4],**{name:layers[k] for k,name in names.items()})))
            self.report['rows'].append(row)
        (self.root/'mobile-scroll.jsonl').write_text(json.dumps(scroll())+'\n')
    def tearDown(self):self.tmp.cleanup()
    def verify(self,base=BASES[0],source_root=None):
        (self.root/'report.json').write_text(json.dumps(self.report))
        (self.root/'studio-version.json').write_text(json.dumps(self.manifest))
        return audit(self.root,self.bundle,COMMIT,base,source_root)
    def set_bundle(self,data):
        self.bundle.write_bytes(data);h=hashlib.sha256(data).hexdigest()
        self.manifest['bundle_sha256']=self.report['bundle_sha256']=h
        for row in self.report['rows']:row['package'].update(sha256=h,bytes=len(data))
    def test_valid(self):
        result=self.verify();self.assertEqual(result['frames'],10);self.assertEqual(len(result['packed_scripts']['resources']),34)
    def trusted_sources(self):
        root=self.root/'trusted'
        for key,stem in zip(KEYS,reversed(EXTRAS)):
            path=root/'scripts'/'ui'/(stem+'.gd')
            path.parent.mkdir(parents=True,exist_ok=True)
            path.write_bytes(stem.encode())
            self.manifest[key]=self.report[key]=hashlib.sha256(path.read_bytes()).hexdigest()
        return root
    def test_trusted_sources(self):
        root=self.trusted_sources()
        self.assertTrue(self.verify(source_root=root)['source_checked'])
        self.assertFalse(self.verify()['source_checked'])
    def test_consistent_but_forged_manifest_and_report(self):
        root=self.trusted_sources()
        for key in KEYS:
            original=self.manifest[key]
            with self.subTest(key=key):
                self.manifest[key]=self.report[key]='0'*64
                with self.assertRaisesRegex(ValueError,'trusted source digest mismatch'):
                    self.verify(source_root=root)
                self.manifest[key]=self.report[key]=original
    def test_missing_or_modified_trusted_helper(self):
        root=self.trusted_sources()
        for stem in EXTRAS:
            path=root/'scripts'/'ui'/(stem+'.gd')
            original=path.read_bytes()
            with self.subTest(stem=stem):
                path.write_bytes(original+b' stale')
                with self.assertRaisesRegex(ValueError,'trusted source digest mismatch'):
                    self.verify(source_root=root)
                path.unlink()
                with self.assertRaisesRegex(ValueError,'missing trusted source'):
                    self.verify(source_root=root)
                path.write_bytes(original)
    def test_public_origin(self):
        self.report['studio_base']=BASES[1]
        for row in self.report['rows']:row['package']['url']=BASES[1]+'index.pck'
        self.assertTrue(self.verify(BASES[1])['bundle_checked'])
        with self.assertRaisesRegex(ValueError,'origin'):self.verify()
    def test_missing_chest_compiled(self):
        self.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS[:-1])))
        with self.assertRaisesRegex(ValueError,'missing compiled'):self.verify()
    def test_corrupt_inner_pck(self):
        self.set_bundle(pack_fixture((*PACK_STEMS,*EXTRAS),bad='md5'))
        with self.assertRaisesRegex(ValueError,'MD5'):self.verify()
    def test_wrong_source(self):
        self.manifest[KEYS[0]]=self.report[KEYS[0]]='incorrect'
        with self.assertRaisesRegex(ValueError,'source digest'):self.verify()
    def test_badge_hidden(self):
        for f in self.report['rows'][0]['frames']:f['textile']['attachments'][0]['visible']=False
        with self.assertRaisesRegex(ValueError,'faction badges'):self.verify()
    def test_badge_resource(self):
        for i in (1,3):self.report['rows'][0]['frames'][i]['textile']['attachments'][1]['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'faction badges'):self.verify()
    def test_other_body_changed(self):
        self.report['rows'][0]['frames'][1]['independent']['armor_finish']['parts'][0]['visible']=False
        with self.assertRaisesRegex(ValueError,'unrelated'):self.verify()
    def test_missing_independent_layer(self):
        for f in self.report['rows'][0]['frames']:del f['independent']['lower_body_review']
        with self.assertRaisesRegex(ValueError,'missing independent'):self.verify()
    def test_forged_helmet_identity(self):
        for f in self.report['rows'][0]['frames']:f['independent']['helmet_panel']['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'helmet resource'):self.verify()
    def test_forged_ear_identity(self):
        for f in self.report['rows'][0]['frames']:f['independent']['ear_panel']['parts'][0]['material_id']='999'
        with self.assertRaisesRegex(ValueError,'ear resource'):self.verify()
    def test_forged_visor_identity(self):
        for f in self.report['rows'][0]['frames']:f['independent']['visor_laminate']['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'visor resource'):self.verify()
    def test_hidden_pack(self):
        for f in self.report['rows'][0]['frames']:f['independent']['pack_finish']['clasp_visible']=False
        with self.assertRaisesRegex(ValueError,'invalid pack'):self.verify()
    def test_legacy_badge_reappears(self):
        for f in self.report['rows'][0]['frames']:f['textile']['attachments'][1]['visible']=True
        with self.assertRaisesRegex(ValueError,'faction badges'):self.verify()
    def test_missing_strap(self):
        for f in self.report['rows'][0]['frames']:f['textile']['attachments'].pop()
        with self.assertRaisesRegex(ValueError,'faction badges'):self.verify()
    def test_inactive_chest(self):
        for f in self.report['rows'][0]['frames']:f['independent']['chest_panel']['active']=False
        with self.assertRaisesRegex(ValueError,'independent chest resources'):self.verify()
    def test_warm_chest_resource(self):
        self.report['rows'][0]['frames'][3]['textile']['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'pack resources'):self.verify()
    def test_wrong_camera(self):
        self.report['rows'][0]['camera']['active']=True
        with self.assertRaisesRegex(ValueError,'body camera'):self.verify()
    def test_forged_chest_click(self):
        self.report['rows'][0]['frames'][2]['receipt']['same_actor']=False
        with self.assertRaisesRegex(ValueError,'pack callback'):self.verify()
    def test_duplicate_panel_click(self):
        self.report['rows'][0]['panel_receipts'][1]['receipt']['serial']=1
        with self.assertRaisesRegex(ValueError,'panel callback'):self.verify()
    def test_changed_mask_chest(self):
        self.report['rows'][0]['mode_receipts'][0]['textile']['mesh_id']='999'
        with self.assertRaisesRegex(ValueError,'mask callback'):self.verify()
    def test_missing_touch(self):
        self.report['rows'][1]['input']=[e for e in self.report['rows'][1]['input'] if e['kind']!='touchmove']
        with self.assertRaisesRegex(ValueError,'mobile reveal'):self.verify()
    def test_scroll_count(self):
        self.report['rows'][1]['frames'][1]['scrolls']=2
        with self.assertRaisesRegex(ValueError,'scroll receipt'):self.verify()
    def test_raster_restore(self):
        f=self.report['rows'][0]['frames'][2];p=self.root/f['file']
        with Image.open(p) as im:out=im.convert('RGBA')
        out.putpixel((200,200),(255,0,0,255));out.save(p);f['sha256']=hashlib.sha256(p.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError,'actual raster'):self.verify()
    def test_extra_png(self):
        (self.root/'extra.png').write_bytes(b'x')
        with self.assertRaisesRegex(ValueError,'unexpected images'):self.verify()
if __name__=='__main__':unittest.main()
