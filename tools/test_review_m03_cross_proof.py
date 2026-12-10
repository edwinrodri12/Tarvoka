import copy
import io
import json
import tarfile
import tempfile
import unittest
import struct
import zlib
from pathlib import Path
from zipfile import ZipFile
from review_m03_cross_proof import verify_native,receipt,sha,ART,CONTROLS,FRAME,framing,verify_bundle,inspection_identity,COMPACT,browser_sources,IDENTITIES,verify_actions,ACTION_FILES,ACTION_SEQUENCE,action_rgb
from review_m03_evidence import budget,frame_inventory

def fixture(revision='1.4'):
    frames={name:name.encode() for name in frame_inventory(revision)}
    rows=[dict(faction=f,lod=l,damage=d,allocated_meshes=40+l,allocated_triangles=1000+l*50,visible_meshes=0 if d==4 else 25+d,visible_triangles=0 if d==4 else 500+l*30+d*30) for f in range(-1,8) for l in (6,8,13) for d in range(5)]
    if revision in COMPACT:
        allocated,states=COMPACT[revision]
        for row in rows:
            if row['lod'] in (6,8):
                row['allocated_triangles']={6:1332,8:1532}[row['lod']]
            else:
                d=row['damage']
                row['allocated_meshes']=330
                row['allocated_triangles']=allocated
                ordinary,_,triangles=states[0 if d<3 else 3]
                row['visible_meshes']=0 if d==4 else ordinary
                row['visible_triangles']=0 if d==4 else triangles+50*d if d<3 else triangles
    workload=dict(revision=revision,states=rows,unique_resources=50,instances=sum(row['allocated_meshes'] for row in rows if row['damage']==0))
    raw=json.dumps(workload).encode()
    sources={ART:sha(b'art'),'tests/test_m03_corvette_v1.gd':sha(b'test')}
    def txt(d):
        return ''.join(f'{v}  {k}\n' for k,v in d.items()).encode()
    proof={'schema':1,'revision':revision,'checkout':'a'*40,'states':135,'frames':24,'source_sha256':sources,'workload_sha256':sha(raw),'png_sha256':{k:sha(v) for k,v in frames.items()},'budgets':budget(workload,revision),'unique_resources':workload['unique_resources'],'instances':workload['instances']}
    frames.update({'native-proof.json':json.dumps(proof).encode(),'checkout.txt':b'a'*40,'source-sha256.txt':txt(sources),'workload.json':raw,'native.log':f'Godot Engine v4.3\nPASS M03 V{revision}: 27 variants, 135 states, 24 actual native renders'.encode(),'controls.log':b'Godot Engine v4.3\nPASS M03 native controls: actual buttons, selectors, rebuild, delayed effects, sinking and detach','frame.log':b'Godot Engine v4.3\nPASS M03 shared-camera helper: three viewport shapes, two aspect modes, four angles, stable D4 and zoom','controls-audit-sha256.txt':txt({CONTROLS:sha(b'controls')}),'frame-sha256.txt':txt({FRAME:sha(b'frame')})})
    if revision in COMPACT:
        frames['native.log']+=(''.join(f'\nM03 COMPACT INVENTORY faction={f} replaced=76 created=12 net=64' for f in range(-1,8))).encode()
        frames['frame.log']+=b'\nPASS M03 precise frame: actual physical vertices, conservative FX envelope, 28 intermediate action rasters'
    if revision in ('1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39'):
        frames['frame.log']+=b'\nPASS M03 visible-side impact: both flanks, two viewport sizes, eight real effect rasters and exact restoration'
    return frames

class CrossTests(unittest.TestCase):
    def test_strict(self):
        self.assertEqual(len(verify_native(fixture())[1]),3)
    def test_duplicate_receipt(self):
        with self.assertRaisesRegex(ValueError,'duplicate'):
            receipt(('a'*64+'  a\n') .encode()*2)
    def test_missing_frame(self):
        f=fixture(); del f['frame-sha256.txt']
        with self.assertRaisesRegex(ValueError,'camera receipt absent'):
            verify_native(f)
    def test_historical_not_v14(self):
        with self.assertRaisesRegex(ValueError,'only V1.3'):
            verify_native(fixture(),True)
    def test_tampered_frame(self):
        f=fixture(); f['clean.png']=b'altered'
        with self.assertRaisesRegex(ValueError,'PNG hash'):
            verify_native(f)
    def test_tampered_workload(self):
        f=fixture(); f['workload.json']=b'altered'
        with self.assertRaisesRegex(ValueError,'workload hash'):
            verify_native(f)
    def test_wrong_checkout(self):
        f=fixture(); f['checkout.txt']=b'b'*40
        with self.assertRaisesRegex(ValueError,'native checkout'):
            verify_native(f)
    def test_extra_frame(self):
        f=fixture(); f['extra.png']=b'new'
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_native(f)

    def test_forged_budget(self):
        f=fixture(); p=json.loads(f['native-proof.json']); p['budgets']['13']['visible_triangles_D0_D4'][0]+=1; f['native-proof.json']=json.dumps(p).encode()
        with self.assertRaisesRegex(ValueError,'recomputed budget'):
            verify_native(f)
    def test_native_failed_log(self):
        f=fixture(); f['frame.log']+=b'\nERROR: actual failure'
        with self.assertRaisesRegex(ValueError,'native log failed'):
            verify_native(f)
    def test_forged_frame_inventory(self):
        f=fixture(); p=json.loads(f['native-proof.json']); p['png_sha256']['fake.png']=p['png_sha256'].pop('clean.png'); f['fake.png']=f.pop('clean.png'); f['native-proof.json']=json.dumps(p).encode()
        with self.assertRaisesRegex(ValueError,'inventory'):
            verify_native(f)
    def test_frame_guards(self):
        i=dict(width_ratio=.6,height_ratio=.5,center_x=.5,center_y=.5,viewport_width=600,viewport_height=390,frame_points=100,compact_panel=dict(state_row=True,quick_actions=2,min_touch_height=44,min_visible_ratio=1))
        framing(i,844,390)
        for key,value in [('center_x',.95),('width_ratio',float('nan')),('frame_points',True),('viewport_width',845)]:
            invalid=copy.deepcopy(i); invalid[key]=value
            with self.assertRaises(ValueError):
                framing(invalid,844,390)
        i['compact_panel']['min_visible_ratio']=1.2
        with self.assertRaisesRegex(ValueError,'controls clipped'):
            framing(i,844,390)
    def test_modern_native_exact_inventory(self):
        for revision in COMPACT:
            f=fixture(revision)
            self.assertEqual(verify_native(f)[0]['revision'],revision)
            bad=copy.deepcopy(f)
            bad['native.log']=bad['native.log'].replace(b'faction=7 replaced=76',b'faction=7 replaced=75')
            with self.assertRaisesRegex(ValueError,'success marker'):
                verify_native(bad)
            bad=copy.deepcopy(f)
            bad['frame.log']=bad['frame.log'].replace(b'28 intermediate',b'27 intermediate')
            with self.assertRaisesRegex(ValueError,'success marker'):
                verify_native(bad)
            # Recompute every receipt after tampering: the independent,
            # revision-specific inventory must still detect the mismatch.
            bad=copy.deepcopy(f)
            workload=json.loads(bad['workload.json'])
            for row in workload['states']:
                if row['lod']==13 and row['damage']==0:
                    row['visible_meshes']-=1
            bad['workload.json']=json.dumps(workload).encode()
            proof=json.loads(bad['native-proof.json'])
            proof['workload_sha256']=sha(bad['workload.json'])
            proof['budgets']=budget(workload,revision)
            bad['native-proof.json']=json.dumps(proof).encode()
            with self.assertRaisesRegex(ValueError,'exact inspection inventory'):
                verify_native(bad)
    def test_modern_browser_contract(self):
        for revision,(_,states) in COMPACT.items():
            for stage,(_,meshes,triangles) in states.items():
                info=dict(expected_fx_alpha=18,visible_fx_alpha=11 if stage==3 else 0,hull_surfaces=3,hull_normal_maps=3,
                    static_batch_replaced=76,static_batch_created=12,visible_meshes=meshes,triangles=triangles,
                    compact_panel=dict(min_touch_height=44,min_visible_ratio=.98),projection_method='physical_vertices_fx_envelope',
                    projected_vertices=triangles*3,behind_camera=0,envelope_min_x=.05,envelope_min_y=.08,envelope_max_x=.95,envelope_max_y=.92)
                inspection_identity(info,stage,revision)
                for key,value in [('visible_meshes',meshes+1),('triangles',float(triangles)),('static_batch_created',13),
                    ('expected_fx_alpha',17),('hull_normal_maps',2),('envelope_max_x',1.01),('envelope_min_y',float('nan')),
                    ('behind_camera',False),('projected_vertices',triangles*3-1),('projection_method','legacy_aabb')]:
                    invalid=copy.deepcopy(info); invalid[key]=value
                    with self.assertRaises(ValueError):
                        inspection_identity(invalid,stage,revision)
                invalid=copy.deepcopy(info); invalid['compact_panel']['min_touch_height']=43
                with self.assertRaisesRegex(ValueError,'controls clipped'):
                    inspection_identity(invalid,stage,revision)
    def test_v114_material_inventory(self):
        for stage in (0,3):
            info=dict(expected_fx_alpha=11,visible_fx_alpha=11 if stage==3 else 0,hull_surfaces=2,hull_normal_maps=2)
            inspection_identity(info,stage,'1.14')
            info['hull_surfaces']=3
            with self.assertRaisesRegex(ValueError,'exact inspection inventory'):
                inspection_identity(info,stage,'1.14')
    def test_actual_public_receipt_only_layout(self):
        sources={Path(path).name:path.encode() for path in IDENTITIES}
        manifest={key:sha(sources[Path(path).name]) for path,key in IDENTITIES.items()}
        identities={path:manifest[key] for path,key in IDENTITIES.items()}
        complete={**sources,'studio-version.json':json.dumps(manifest).encode()}
        self.assertEqual(browser_sources(complete,identities),manifest)
        public={'report.json':b'[]'}
        self.assertEqual(browser_sources(public,identities,True,manifest),manifest)
        with self.assertRaisesRegex(ValueError,'verified predeploy'):
            browser_sources(public,identities,True)
        with self.assertRaisesRegex(ValueError,'missing predeploy'):
            browser_sources(public,identities)
        partial={**public,'studio-version.json':complete['studio-version.json']}
        with self.assertRaisesRegex(ValueError,'partial public'):
            browser_sources(partial,identities,True,manifest)
        changed=copy.deepcopy(complete)
        changed[Path(ART).name]=b'changed'
        with self.assertRaisesRegex(ValueError,'browser source hash'):
            browser_sources(changed,identities,True,manifest)
        wrong=copy.deepcopy(identities); wrong[ART]='0'*64
        with self.assertRaisesRegex(ValueError,'native/browser source differs'):
            browser_sources(public,wrong,True,manifest)
    def test_actual_action_pixels_and_tampering(self):
        width,height=500,672
        # Actual opaque PNG with filter zero; mutate controlled pixel counts.
        base=bytearray(bytes([32,64,96])*width*height)
        base[-3]=48
        def encode(rgb):
            def chunk(tag,data):
                return struct.pack('>I',len(data))+tag+data+struct.pack('>I',zlib.crc32(tag+data)&0xffffffff)
            raw=b''.join(b'\0'+rgb[y*width*3:(y+1)*width*3] for y in range(height))
            return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',width,height,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
        counts={'navigate':200,'attack':60,'bullet':50,'explosive':100,'sinking':1000,'sunk':12000}
        events=[{'button':label,'serial':i+1} for i,label in enumerate(ACTION_SEQUENCE)]
        for i,k in [(0,'wake'),(2,'flash'),(4,'bullet'),(6,'wave'),(8,'sinking')]:
            events[i]['seen']=k
        frames={};web={}
        for name in ACTION_FILES:
            pixels=bytearray(base); n=counts.get(name,0)
            for i in range(n):
                pixels[3*i]=44
            data=encode(pixels)
            file='actions/'+name+'.png'
            web[file]=data
            frames[name]={'file':file,'png_sha256':sha(data),'rgb_sha256':sha(pixels),'changed_pixels':n}
        row={'manual_selection':{'returned_model':'m','viewport_id':'v'},'info':{'viewport_width':width,'viewport_height':720},'action_replay':{'schema':1,'method':'actual Godot canvas clicks and compositor PNGs','model_id':'m','viewport_id':'v','rect':{'x':0,'y':48,'width':width,'height':672},'events':events,'frames':frames}}
        self.assertEqual(action_rgb(web['actions/healthy.png']),base)
        verify_actions(web,row)
        bad=copy.deepcopy(row);bad['action_replay']['events'][3]['serial']=99
        with self.assertRaisesRegex(ValueError,'receipt sequence'):
            verify_actions(web,bad)
        bad=copy.deepcopy(row);bad['action_replay']['frames']['bullet']['changed_pixels']=51
        with self.assertRaisesRegex(ValueError,'recomputed pixel count'):
            verify_actions(web,bad)
        bad=copy.deepcopy(row);bad['action_replay']['frames']['bullet']={**frames['healthy'],'file':'actions/bullet.png'}
        altered={**web,'actions/bullet.png':web['actions/healthy.png']}
        with self.assertRaisesRegex(ValueError,'missing action pixel witness'):
            verify_actions(altered,bad)
        bad=copy.deepcopy(row);bad['action_replay']['frames']['repaired']={**frames['bullet'],'file':'actions/repaired.png'}
        altered={**web,'actions/repaired.png':web['actions/bullet.png']}
        with self.assertRaisesRegex(ValueError,'restore exact pixels'):
            verify_actions(altered,bad)
    def test_actual_bundle_and_mutations(self):
        manifest={'bundle_sha256':sha(b'PCK')}
        def write(path, pck=b'PCK', duplicate=False, navigation=True):
            buf=io.BytesIO()
            with tarfile.open(fileobj=buf,mode='w') as tar:
                members=[('./index.pck',pck),('./studio-version.json',json.dumps(manifest).encode()),('./index.html',b'?unidad=m03' if navigation else b'other')]
                if duplicate: members.append(('index.pck',pck))
                for name,data in members:
                    item=tarfile.TarInfo(name); item.size=len(data); tar.addfile(item,io.BytesIO(data))
            with ZipFile(path,'w') as z: z.writestr('artifact.tar',buf.getvalue())
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'bundle.zip'
            write(path); self.assertEqual(verify_bundle(path,manifest),manifest['bundle_sha256'])
            write(path,pck=b'fake')
            with self.assertRaisesRegex(ValueError,'PCK hash'):
                verify_bundle(path,manifest)
            write(path,duplicate=True)
            with self.assertRaisesRegex(ValueError,'duplicate'):
                verify_bundle(path,manifest)
            write(path,navigation=False)
            with self.assertRaisesRegex(ValueError,'public navigation'):
                verify_bundle(path,manifest)

if __name__=='__main__':
    unittest.main()
