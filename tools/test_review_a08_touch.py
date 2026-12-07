"""Synthetic fixtures only; not evidence of a real browser run."""
import io
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageDraw
from review_a08_touch import audit, digest, delta, thumb, BASE, ACTIONS, AREA, SIDEBAR

SOURCE, MODEL, BUNDLE, REV = 'a'*40, 'b'*64, 'c'*64, '1.10.2'


def fixture():
    base = Image.new('RGB',(844,390),(20,20,20))
    ImageDraw.Draw(base).rectangle((840,0,840,168),fill=(120,120,120))
    flight = base.copy()
    ImageDraw.Draw(flight).rectangle((100,100,140,140),fill=(200,200,200))
    scroll = base.copy()
    draw=ImageDraw.Draw(scroll)
    draw.rectangle((840,0,840,168),fill=(20,20,20))
    draw.rectangle((840,112,840,280),fill=(120,120,120))
    draw.rectangle((550,100,600,140),fill=(200,200,200))
    frames={n:base for n in BASE}
    frames.update({'flight-0':flight,'scrolled':scroll})
    files={}
    for n,im in frames.items():
        f=io.BytesIO(); im.save(f,format='PNG'); files[n+'.png']=f.getvalue()
    events=[dict(type=t,x=x,y=y,trusted=True,target='CANVAS') for t,x,y in [('touchstart',680,362),('touchend',680,362),('touchstart',840,84),('touchmove',840,140),('touchend',840,196)]]
    report=dict(source=SOURCE,model=MODEL,revision=REV,manifest=dict(source_commit=SOURCE,a08_source_sha256=MODEL,bundle_sha256=BUNDLE,a08='V'+REV+' EN REVISION'),errors=[],modelArea=dict(x=8,y=42,w=514,h=340),hashes={n:digest(files[n+'.png']) for n in BASE},receipt=dict(role='bomber',revision=REV,same_selector=True,lod=13,stage=0,transparent=0,factions=8,damage_states=5,triangles=3520,visible_meshes=75,actions=sorted(ACTIONS)),initialNoise=0,motion=[delta(base,flight),0,0],restoration=0,sidebarDelta=delta(base,scroll,SIDEBAR),first=thumb(base),moved=thumb(scroll),events=events)
    return files,report


def extended_fixture():
    files,r=fixture()
    base=Image.open(io.BytesIO(files['initial.png'])).convert('RGB')
    scroll=Image.open(io.BytesIO(files['scrolled.png'])).convert('RGB')
    low=scroll.copy(); ImageDraw.Draw(low).rectangle((80,100,120,140),fill=(120,120,120))
    medium=scroll.copy(); ImageDraw.Draw(medium).rectangle((130,100,180,140),fill=(180,180,180))
    deeper=scroll.copy(); draw=ImageDraw.Draw(deeper)
    draw.rectangle((840,112,840,280),fill=(20,20,20))
    draw.rectangle((840,196,840,364),fill=(120,120,120))
    broken=deeper.copy(); ImageDraw.Draw(broken).rectangle((230,100,290,150),fill=(220,90,30))
    broken8=broken.copy(); ImageDraw.Draw(broken8).rectangle((130,100,180,140),fill=(180,180,180))
    frames={'lod6':low,'lod8':medium,'lod13':scroll,'damage-menu':deeper,'damage4':broken,'damage4-lod8':broken8,'restored-lod8':medium,'restored-lod13':base}
    for n,im in frames.items():
        f=io.BytesIO(); im.save(f,format='PNG'); files[n+'.png']=f.getvalue(); r['hashes'][n]=digest(f.getvalue())
    r['lodReceipts']={name:dict(r['receipt'],lod=lod,stage=stage,triangles=tri,width_ratio=0.82,height_ratio=0.59) for name,lod,stage,tri in [('lod6',6,0,1412),('lod8',8,0,2016),('lod13',13,0,3520),('destroyed13',13,4,3000),('destroyed8',8,4,1800),('restored8',8,0,2016),('restored13',13,0,3520)]}
    r['lodDeltas']={a+' -> '+b:delta(frames.get(a,scroll),frames[b]) for a,b in [('scrolled','lod6'),('lod6','lod8'),('lod8','lod13')]}
    r['deeper']=thumb(deeper); r['shift']=203
    r['damageDelta']=delta(scroll,broken); r['damageRestore']=delta(scroll,base); r['damageRestore8']=delta(medium,medium)
    def tap(y): return [('touchstart',680,y),('touchend',680,y)]
    tail=tap(233)+tap(280)+tap(327)+[('touchstart',840,196),('touchmove',840,238),('touchend',840,280)]
    for y in (562-203,280-203,374-203,327-203): tail+=tap(y)
    r['events'] += [dict(type=t,x=x,y=y,trusted=True,target='CANVAS') for t,x,y in tail]
    return files,r


class TouchTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.path=Path(self.tmp.name)/'proof.zip'
    def tearDown(self):
        self.tmp.cleanup()
    def write(self,files,report,duplicate=False):
        with ZipFile(self.path,'w') as z:
            for k,v in files.items(): z.writestr(k,v)
            z.writestr('report.json',json.dumps(report)); z.writestr('touch.log','synthetic')
            if duplicate: z.writestr('initial.png',files['initial.png'])
    def run_audit(self,extended=False):
        return audit(self.path,SOURCE,MODEL,BUNDLE,REV,extended)
    def test_valid(self):
        self.write(*fixture()); self.assertEqual(self.run_audit()['frames'],7)
    def test_identity(self):
        files,r=fixture(); r['manifest']['bundle_sha256']='d'*64; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'package identity'): self.run_audit()
    def test_pixel_receipt(self):
        files,r=fixture(); r['motion'][0]+=1; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'receipt mismatch'): self.run_audit()
    def test_tampered_image(self):
        files,r=fixture(); files['flight-0.png']=files['initial.png']; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'hash mismatch'): self.run_audit()
    def test_untrusted_or_wrong_target(self):
        for field,value in [('trusted',False),('target','BODY')]:
            with self.subTest(field=field):
                files,r=fixture(); r['events'][0][field]=value; self.write(files,r)
                with self.assertRaisesRegex(ValueError,'Untrusted'): self.run_audit()
    def test_missing_touch_end(self):
        files,r=fixture(); r['events'].pop(); self.write(files,r)
        with self.assertRaisesRegex(ValueError,'sequence count'): self.run_audit()
    def test_wrong_native_stage(self):
        files,r=fixture(); r['receipt']['stage']=4; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'LOD/damage'): self.run_audit()
    def test_inventory(self):
        files,r=fixture(); del files['initial.png']; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit()
        self.write(*fixture())
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit(True)
    def test_extended_valid(self):
        self.write(*extended_fixture()); result=self.run_audit(True)
        self.assertEqual((result['frames'],result['touch_sequences'],result['damage_restore']),(15,10,0))
    def test_extended_wrong_damage_state(self):
        files,r=extended_fixture(); r['lodReceipts']['destroyed8']['stage']=0; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'LOD/damage'): self.run_audit(True)
    def test_extended_wrong_camera(self):
        files,r=extended_fixture(); r['lodReceipts']['restored8']['width_ratio']=1.15; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'camera mismatch'): self.run_audit(True)
    def test_extended_wrong_restored_geometry(self):
        files,r=extended_fixture(); r['lodReceipts']['restored8']['triangles']+=1; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'geometry mismatch'): self.run_audit(True)
    def test_extended_wrong_lod13_restore(self):
        for key,value in (('visible_meshes',76),('width_ratio',1.15),('height_ratio',0.25)):
            with self.subTest(key=key):
                files,r=extended_fixture(); r['lodReceipts']['restored13'][key]=value; self.write(files,r)
                with self.assertRaisesRegex(ValueError,'LOD13 .* mismatch'): self.run_audit(True)
    def test_extended_invalid_camera_pair(self):
        files,r=extended_fixture()
        for key in ('lod8','restored8'): r['lodReceipts'][key]['width_ratio']=0
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'camera mismatch'): self.run_audit(True)
    def test_extended_wrong_control(self):
        files,r=extended_fixture(); r['events'][-1]['y']+=1; r['events'][-2]['y']+=1; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'control positions'): self.run_audit(True)
    def test_extended_fake_pixel_receipt(self):
        files,r=extended_fixture(); r['damageDelta']+=1; self.write(files,r)
        with self.assertRaisesRegex(ValueError,'Extended pixel receipt'): self.run_audit(True)
    def test_modern_finish_identity(self):
        files,r=extended_fixture()
        modern='1.10.3'; finish='e'*64
        r['revision']=modern; r['receipt']['revision']=modern
        r['manifest']['a08']='V'+modern+' EN REVISION'
        for row in r['lodReceipts'].values(): row['revision']=modern
        r['manifest']['a08_finish_source_sha256']=finish; r['finish']=finish
        self.write(files,r)
        self.assertEqual(audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish)['finish'],finish)
        for expected in (None,'bad','f'*64):
            with self.subTest(expected=expected), self.assertRaisesRegex(ValueError,'finish identity'):
                audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,expected)
        for location,key in ((r,'finish'),(r['manifest'],'a08_finish_source_sha256')):
            original=location.pop(key)
            self.write(files,r)
            with self.assertRaisesRegex(ValueError,'finish identity'):
                audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish)
            location[key]=original
    def test_legacy_finish_not_invented(self):
        files,r=fixture(); r['manifest']['a08_finish_source_sha256']='e'*64
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'finish identity'): self.run_audit()
    def test_public_touch_proof_required_and_bound_to_exact_package(self):
        files,r=extended_fixture()
        base='https://edwinrodri12.github.io/Tarvoka/'
        proof=dict(page=base+'?unidad=bombardero&rev='+SOURCE,
                   pck_url=base+'index.pck?rev='+SOURCE,before=BUNDLE,after=BUNDLE)
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'public origin'):
            audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True)
        r['publicProof']=proof.copy(); self.write(files,r)
        self.assertEqual(audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True)['public'],proof)
        with self.assertRaisesRegex(ValueError,'explicit independent public'):
            self.run_audit(True)
        for key,bad in [('page','https://example.org/'),('pck_url',base+'index.pck'),
                        ('before','d'*64),('after','d'*64)]:
            with self.subTest(key=key):
                r['publicProof']=dict(proof,**{key:bad}); self.write(files,r)
                with self.assertRaisesRegex(ValueError,'public origin'):
                    audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True)

    def test_browser_loaded_package_receipt(self):
        files,r=extended_fixture()
        base='https://edwinrodri12.github.io/Tarvoka/'
        proof=dict(page=base+'?unidad=bombardero&rev='+SOURCE,
                   pck_url=base+'index.pck?rev='+SOURCE,before=BUNDLE,after=BUNDLE)
        r['publicProof']=proof
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'browser-loaded package proof'):
            audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True,require_loaded=True)
        # Preserve valid historical public proofs without inventing the loaded field.
        self.assertEqual(audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True)['public'],proof)
        loaded=dict(url=base+'index.pck',sha256=BUNDLE,bytes=35_490_304)
        proof['loaded']=loaded.copy()
        self.write(files,r)
        self.assertEqual(audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True,require_loaded=True)['public']['loaded'],loaded)
        for k,bad in [('url','https://example.org/index.pck'),('url',base+'index.pck?rev='+'d'*40),
                      ('sha256','d'*64),('bytes',0),('bytes',True),('bytes',129*1024*1024)]:
            with self.subTest(k=k,bad=bad):
                proof['loaded']=dict(loaded,**{k:bad}); self.write(files,r)
                with self.assertRaisesRegex(ValueError,'browser-loaded package identity'):
                    audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,public=True,require_loaded=True)
        with self.assertRaisesRegex(ValueError,'requires public mode'):
            audit(self.path,SOURCE,MODEL,BUNDLE,REV,True,require_loaded=True)

    def test_explicit_structural_review(self):
        files,r=extended_fixture()
        modern='1.10.3';finish='e'*64
        r['revision']=modern;r['finish']=finish;r['review']='structural'
        r['manifest'].update(a08='V'+modern+' EN REVISION',a08_finish_source_sha256=finish,a08_optional_review='structural-v1')
        for row in [r['receipt'],*r['lodReceipts'].values()]:
            lod=row['lod'];active=lod==13
            row.update(revision=modern,review='structural',review_active=active,review_extra_triangles=476 if active else 0)
            if row['stage']==0:
                row['visible_meshes'],row['triangles']={6:(37,1412),8:(46,2016),13:(100,4132)}[lod]
        base='https://edwinrodri12.github.io/Tarvoka/'
        r['publicProof']=dict(page=base+'?unidad=bombardero&rev='+SOURCE+'&arte=revision-estructural',
                              pck_url=base+'index.pck?rev='+SOURCE,before=BUNDLE,after=BUNDLE)
        def verify():
            return audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish,True,False,'structural')
        self.write(files,r)
        self.assertEqual(verify()['review'],'structural')
        with self.assertRaisesRegex(ValueError,'requested review'):
            audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish,True)
        for row,key,bad,reason in ((r['receipt'],'triangles',3656,'topology'),
              (r['lodReceipts']['lod8'],'review_active',True,'review state'),
              (r['lodReceipts']['restored13'],'review_extra_triangles',0,'review state'),
              (r['lodReceipts']['destroyed13'],'review','cockpit','review state')):
            saved=row[key];row[key]=bad;self.write(files,r)
            with self.subTest(key=key),self.assertRaisesRegex(ValueError,reason):verify()
            row[key]=saved
        r['publicProof']['page']=base+'?unidad=bombardero&rev='+SOURCE
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'public origin'):verify()

    def test_explicit_cockpit_review(self):
        files,r=extended_fixture()
        modern='1.10.3';finish='e'*64
        r.update(revision=modern,finish=finish,review='cockpit')
        r['manifest'].update(a08='V'+modern+' EN REVISION',a08_finish_source_sha256=finish,
                             a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1')
        for row in [r['receipt'],*r['lodReceipts'].values()]:
            lod=row['lod'];active=lod==13
            row.update(revision=modern,review='cockpit',review_active=active,review_extra_triangles=916 if active else 0)
            if row['stage']==0:
                row['visible_meshes'],row['triangles']={6:(37,1412),8:(46,2016),13:(106,4572)}[lod]
        base='https://edwinrodri12.github.io/Tarvoka/'
        r['publicProof']=dict(page=base+'?unidad=bombardero&rev='+SOURCE+'&arte=revision-cabina',
                              pck_url=base+'index.pck?rev='+SOURCE,before=BUNDLE,after=BUNDLE)
        def verify():
            return audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish,True,False,'cockpit')
        self.write(files,r)
        self.assertEqual(verify()['review'],'cockpit')
        for row,key,bad,reason in ((r['receipt'],'triangles',4132,'topology'),
              (r['receipt'],'review_extra_triangles',476,'review state'),
              (r['lodReceipts']['lod8'],'review_active',True,'review state'),
              (r['manifest'],'a08_cockpit_review','other','capability')):
            saved=row[key];row[key]=bad;self.write(files,r)
            with self.subTest(key=key),self.assertRaisesRegex(ValueError,reason):verify()
            row[key]=saved
        r['publicProof']['page']=r['publicProof']['page'].replace('revision-cabina','revision-estructural')
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'public origin'):verify()

    def test_explicit_exhaust_review(self):
        files,r=extended_fixture()
        modern='1.10.3';finish='e'*64
        r.update(revision=modern,finish=finish,review='exhaust')
        r['manifest'].update(a08='V'+modern+' EN REVISION',a08_finish_source_sha256=finish,
                             a08_optional_review='structural-v1',a08_cockpit_review='conformal-v1',a08_exhaust_review='conformal-v1',a08_exhaust_source_sha256='f'*64)
        for row in [r['receipt'],*r['lodReceipts'].values()]:
            lod=row['lod'];active=lod==13
            row.update(revision=modern,review='exhaust',review_active=active,review_extra_triangles=1164 if active else 0)
            if row['stage']==0:
                row['visible_meshes'],row['triangles']={6:(37,1412),8:(46,2016),13:(110,4820)}[lod]
        base='https://edwinrodri12.github.io/Tarvoka/'
        r['publicProof']=dict(page=base+'?unidad=bombardero&rev='+SOURCE+'&arte=revision-motores',
                              pck_url=base+'index.pck?rev='+SOURCE,before=BUNDLE,after=BUNDLE)
        def verify():
            return audit(self.path,SOURCE,MODEL,BUNDLE,modern,True,finish,True,False,'exhaust','f'*64)
        self.write(files,r)
        self.assertEqual(verify()['review'],'exhaust')
        for row,key,bad,reason in ((r['receipt'],'triangles',4132,'topology'),
              (r['receipt'],'review_extra_triangles',476,'review state'),
              (r['lodReceipts']['lod8'],'review_active',True,'review state'),
              (r['manifest'],'a08_exhaust_review','other','capability')):
            saved=row[key];row[key]=bad;self.write(files,r)
            with self.subTest(key=key),self.assertRaisesRegex(ValueError,reason):verify()
            row[key]=saved
        r['publicProof']['page']=r['publicProof']['page'].replace('revision-motores','revision-estructural')
        self.write(files,r)
        with self.assertRaisesRegex(ValueError,'public origin'):verify()

    def test_duplicate(self):
        with self.assertWarns(UserWarning): self.write(*fixture(),duplicate=True)
        with self.assertRaisesRegex(ValueError,'ZIP inventory'): self.run_audit()


if __name__=='__main__': unittest.main()
