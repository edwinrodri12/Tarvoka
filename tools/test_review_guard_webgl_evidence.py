"""Synthetic negative controls for the independent Guard raster audit."""
import copy
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image, ImageDraw
import review_guard_webgl_evidence as audit

COMMIT='a'*40

class EvidenceTest(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)/'evidence'; self.root.mkdir()
        self.bundle=Path(self.tmp.name)/'index.pck'; self.bundle.write_bytes(b'fixture bundle')
        self.manifest={'source_commit':COMMIT,'bundle_sha256':audit.digest(self.bundle.read_bytes())}
        self.report={'source_commit':COMMIT,'rows':[]}
        for i,(a,b) in enumerate({**audit.FIELDS,'navigation_sha256':'guard_navigation_sha256'}.items()):
            self.manifest[b]=self.report[a]=str(i+1)*64
        for name,(query,w,h,physical,finish) in audit.CASES.items():
            im=Image.new('RGB',(w,h),(16,32,48)); draw=ImageDraw.Draw(im)
            for i in range(40): draw.rectangle((int(w*.25)+i*5,int(h*.25),int(w*.25)+i*5+4,int(h*.65)), fill=((i%8)*32,(i//8)*40,80))
            if physical: draw.rectangle((int(w*.32),int(h*.40),int(w*.34),int(h*.44)),fill=(244,144,24) if finish else (100,200,250))
            im.save(self.root/(name+'.png'))
            count=len({(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (im.getpixel((x,y)) for y in range(0,h,5) for x in range(0,w,5))})
            info={'role':'line','physical':physical,'curved_shoulders':finish,'seated_damage':physical,'lod':8 if physical else 13,'damage_stage':0,'transparent_surfaces':0,'visible_meshes':70 if finish else (72 if physical else 108),'visible_triangles':5228 if finish else (5180 if physical else 6608),'contacts':[]}
            if physical:
                info['contacts']=[{'side':side,'inside_grip':True,'visible':True,'palm_error':0,'wrist_error':0,'elbow_error':0} for side in [-1,1]]
                info['framing']={'inspection':True,'zoom':1,'width_ratio':.4,'height_ratio':.6,'center_x_ratio':0,'center_y_ratio':0,'camera_size':4,'viewport_width':w*.7,'viewport_height':h,'holder_normalized':[0,0,.7,1]}
            self.report['rows'].append({'name':name,'query':query,'info':info,'errors':[],'nav':{'closed':True,'old_visible':0,'links':['batalla/','batalla-g09/','apc/'],'summary':{'x':12,'y':12,'width':132,'height':44}},'canvas':{'width':w,'height':h,'colors':count}})
        self.save()
    def save(self):
        for name,data in [('report.json',self.report),('studio-version.json',self.manifest)]: (self.root/name).write_text(json.dumps(data))
    def run_audit(self): return audit.audit(self.root,COMMIT,self.bundle)
    def row(self,name): return next(r for r in self.report['rows'] if r['name']==name)
    def test_valid(self):
        result=self.run_audit(); self.assertTrue(result['strict_frame_gate']); self.assertEqual(len(result['views']),6)
        self.assertTrue(all(n>0 for n in result['changed_pixels'].values()))
    def test_reject_missing_mobile_finish(self):
        (self.root/'mobile-finish.png').unlink(); self.assertRaises(ValueError,self.run_audit)
    def test_detail_routes_required(self):
        self.manifest['guard_boot_sha256']=self.report['boot_sha256']='b'*64
        self.save()
        self.assertRaisesRegex(ValueError,'missing or unexpected',self.run_audit)
        for name,(query,w,h,physical,finish) in audit.DETAIL_CASES.items():
            source='mobile-finish' if name.startswith('mobile') else 'finish'
            row=copy.deepcopy(self.row(source))
            row.update(name=name,query=query)
            row['info']['visible_triangles']=5332
            row['info']['boot_finish']={'helmet_roughness':.7,'helmet_metallic':.06,'helmet_specular':.3,'soles':[{'side':s,'visible':True,'triangles':64,'bottom':-.0375} for s in [-1,1]]}
            with Image.open(self.root/(source+'.png')) as raw: im=raw.convert('RGB')
            ImageDraw.Draw(im).rectangle((int(w*.32),int(h*.40),int(w*.34),int(h*.44)),fill=(150,210,120))
            im.save(self.root/(name+'.png'))
            row['canvas']['colors']=len({(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (im.getpixel((x,y)) for y in range(0,h,5) for x in range(0,w,5))})
            self.report['rows'].append(row)
        self.save()
        self.assertEqual(len(self.run_audit()['views']),8)
        self.row('detail')['info']['boot_finish']['soles'][0]['triangles']=12
        self.save()
        self.assertRaisesRegex(ValueError,'sole geometry',self.run_audit)
    def test_trim_routes_require_boot_provenance(self):
        self.manifest['guard_trim_sha256']=self.report['trim_sha256']='c'*64
        self.save()
        self.assertRaisesRegex(ValueError,'trim requires boot provenance',self.run_audit)
        self.manifest['guard_boot_sha256']=self.report['boot_sha256']='b'*64
        self.save()
        self.assertRaisesRegex(ValueError,'missing or unexpected',self.run_audit)
        for name,(query,w,h,physical,finish) in {**audit.DETAIL_CASES,**audit.TRIM_CASES}.items():
            trim=name in audit.TRIM_CASES
            source='mobile-finish' if name.startswith('mobile') else 'finish'
            row=copy.deepcopy(self.row(source))
            row.update(name=name,query=query)
            row['info']['visible_triangles']=5448 if trim else 5332
            row['info']['visible_meshes']=69 if trim else 70
            row['info']['boot_finish']={'helmet_roughness':.7,'helmet_metallic':.06,'helmet_specular':.3,'soles':[{'side':s,'visible':True,'triangles':64,'bottom':-.0375} for s in [-1,1]]}
            if trim: row['info']['helmet_trim']={'triangles':176,'visible':True,'legacy_hidden':True,'same_material':True,'opaque':True}
            with Image.open(self.root/(source+'.png')) as raw: im=raw.convert('RGB')
            ImageDraw.Draw(im).rectangle((int(w*.32),int(h*.40),int(w*.34),int(h*.44)),fill=(80,130,210) if trim else (150,210,120))
            im.save(self.root/(name+'.png'))
            row['canvas']['colors']=len({(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (im.getpixel((x,y)) for y in range(0,h,5) for x in range(0,w,5))})
            self.report['rows'].append(row)
        self.save()
        self.assertEqual(len(self.run_audit()['views']),10)
        self.row('trim')['info']['helmet_trim']['same_material']=False
        self.save()
        self.assertRaisesRegex(ValueError,'wrong actual helmet trim',self.run_audit)
        self.row('trim')['info']['helmet_trim']['same_material']=True
        self.manifest['guard_armor_sha256']=self.report['armor_sha256']='d'*64
        self.save()
        self.assertRaisesRegex(ValueError,'missing or unexpected',self.run_audit)
        for name,(query,w,h,physical,finish) in audit.ARMOR_CASES.items():
            source='mobile-trim' if name.startswith('mobile') else 'trim'
            row=copy.deepcopy(self.row(source))
            row.update(name=name,query=query)
            row['info']['visible_triangles']=5576
            row['info']['armor_finish']={'parts':[{'name':f'{key}_{side}','triangles':44,'visible':True,'opaque':True} for key in ('Hombrera','V3_IdentidadRodillaMapa') for side in (-1,1)]}
            with Image.open(self.root/(source+'.png')) as raw: im=raw.convert('RGB')
            ImageDraw.Draw(im).rectangle((int(w*.32),int(h*.40),int(w*.34),int(h*.44)),fill=(210,110,70))
            im.save(self.root/(name+'.png'))
            row['canvas']['colors']=len({(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (im.getpixel((x,y)) for y in range(0,h,5) for x in range(0,w,5))})
            self.report['rows'].append(row)
        self.save()
        self.assertEqual(len(self.run_audit()['views']),12)
        self.row('armor')['info']['armor_finish']['parts'][0]['triangles']=12
        self.save()
        self.assertRaisesRegex(ValueError,'wrong actual molded armor',self.run_audit)
        self.row('armor')['info']['armor_finish']['parts'][0]['triangles']=44
        self.manifest['guard_pack_sha256']=self.report['pack_sha256']='e'*64
        for name in audit.ARMOR_CASES:
            row=self.row(name)
            row['info']['visible_meshes']=68
            row['info']['visible_triangles']=5700
            row['info']['pack_finish']={'panel_triangles':176,'clasp_triangles':56,'panel_visible':True,'clasp_visible':True,'legacy_hidden':True,'same_material':True,'opaque':True}
        self.save()
        self.assertEqual(len(self.run_audit()['views']),12)
        self.row('mobile-armor')['info']['pack_finish']['clasp_triangles']=12
        self.save()
        self.assertRaisesRegex(ValueError,'wrong actual pack finish',self.run_audit)
        self.row('mobile-armor')['info']['pack_finish']['clasp_triangles']=56
        self.manifest['guard_face_sha256']=self.report['face_sha256']='f'*64
        self.save()
        self.assertRaisesRegex(ValueError,'missing or unexpected',self.run_audit)
        for name,(query,w,h,physical,finish) in audit.FACE_CASES.items():
            source='mobile-armor' if name.startswith('mobile') else 'armor'
            row=copy.deepcopy(self.row(source))
            row.update(name=name,query=query)
            row['info']['visible_triangles']=5508
            row['info']['face_finish']={'parts':[{'name':key,'triangles':triangles,'visible':True,'opaque':True} for key,triangles in {'V2_BordeFrontalCasco':44,'V2_VisorOpacoPBR':44,'V2_OrejeraMoldeada_-1':160,'V2_OrejeraMoldeada_1':160}.items()]}
            with Image.open(self.root/(source+'.png')) as raw: im=raw.convert('RGB')
            ImageDraw.Draw(im).rectangle((int(w*.32),int(h*.40),int(w*.34),int(h*.44)),fill=(90,215,210))
            im.save(self.root/(name+'.png'))
            row['canvas']['colors']=len({(r>>3)*1024+(g>>3)*32+(b>>3) for r,g,b in (im.getpixel((x,y)) for y in range(0,h,5) for x in range(0,w,5))})
            self.report['rows'].append(row)
        self.save()
        self.assertEqual(len(self.run_audit()['views']),14)
        self.row('mobile-face')['info']['face_finish']['parts'][2]['triangles']=12
        self.save()
        self.assertRaisesRegex(ValueError,'wrong actual facial protection',self.run_audit)
        self.row('mobile-face')['info']['face_finish']['parts'][2]['triangles']=160
        self.report['face_sha256']='0'*64
        self.save()
        self.assertRaisesRegex(ValueError,'source proof mismatch: face',self.run_audit)
    def test_face_requires_pack_provenance(self):
        self.manifest['guard_face_sha256']=self.report['face_sha256']='f'*64
        self.save()
        self.assertRaisesRegex(ValueError,'face requires pack provenance',self.run_audit)
    def test_wrong_bundle(self):
        self.bundle.write_bytes(b'wrong'); self.assertRaisesRegex(ValueError,'bundle mismatch',self.run_audit)
    def test_wrong_hash(self):
        self.report['shoulder_sha256']='0'*64; self.save(); self.assertRaisesRegex(ValueError,'source proof mismatch',self.run_audit)
    def test_extended_badge(self):
        self.manifest['guard_navigation_version']=2
        for row in self.report['rows']:
            row['nav']['links'].extend(['?unidad=a02','studio-version.json'])
            row['nav']['badge']={'hidden':True,'compact_hidden':True,'links':['?unidad=a02','studio-version.json'],'label':'Estudio '+COMMIT[:12]}
        self.save(); self.assertTrue(self.run_audit()['strict_frame_gate'])
        self.row('mobile')['nav']['badge']['hidden']=False; self.save()
        self.assertRaisesRegex(ValueError,'overlay Guard',self.run_audit)
    def test_scope_requires_no_duplicate_specialist_links(self):
        self.manifest['guard_navigation_version']=3
        self.report['scope_matrix']=[{'alias':alias,'width':w,'height':h,'destinations':17,'roundtrips':2,'sniper_links':1} for alias in ('francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia') for w,h in ((1280,720),(844,390))]
        for row in self.report['rows']:
            row['nav']['links'] = sorted(audit.SCOPED_REQUIRED_LINKS | (set(audit.SCOPED_OPTIONAL_LINKS.values()) - {'?unidad=logistico&arte=v95'}))
            row['nav']['badge']={'hidden':True,'compact_hidden':True,'links':['?unidad=francotirador','studio-version.json'],'label':'Estudio '+COMMIT[:12]}
            if row['info']['physical']:
                row['nav']['scope']={'cleared':True,'sniper_links':1,'restored':True}
        self.save(); self.assertTrue(self.run_audit()['strict_frame_gate'])
        self.row('mobile')['nav']['scope']['sniper_links']=2
        self.save()
        self.assertRaisesRegex(ValueError,'specialist navigation scope regression',self.run_audit)
        self.row('mobile')['nav']['scope']['sniper_links']=1
        self.report['scope_matrix'].pop()
        self.save()
        self.assertRaisesRegex(ValueError,'incomplete navigation scope matrix',self.run_audit)
    def scope_fixture(self):
        manifest = {key: 'review' for key in audit.SCOPED_OPTIONAL_LINKS
                    if key != 'logistic_v95_revision'}
        links = sorted(audit.SCOPED_REQUIRED_LINKS |
                       {audit.SCOPED_OPTIONAL_LINKS[key] for key in manifest})
        rows = [{'nav': {'links': links.copy()}} for _ in range(12)]
        matrix = [{'destinations': len(links)} for _ in range(18)]
        return manifest, matrix, rows
    def test_scope_cross_checks_valid_17(self):
        manifest, matrix, rows = self.scope_fixture()
        self.assertEqual(len(rows[0]['nav']['links']), 17)
        audit.audit_scope_destinations(manifest, matrix, rows)
    def test_scope_cross_checks_all_optional(self):
        manifest, matrix, rows = self.scope_fixture()
        manifest['logistic_v95_revision'] = 'V95'
        for row in rows:
            row['nav']['links'].append(audit.SCOPED_OPTIONAL_LINKS['logistic_v95_revision'])
        for item in matrix:
            item['destinations'] = 18
        audit.audit_scope_destinations(manifest, matrix, rows)
    def test_naval_scope_matrix_exact_capability(self):
        base=('francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia')
        def matrix(aliases):
            return [{'alias':alias,'width':w,'height':h,'destinations':19,'roundtrips':2,'sniper_links':1}
                    for alias in aliases for w,h in ((1280,720),(844,390))]
        for manifest, aliases in (({},base),({'m08_revision':'V1.5'},base+('m08','usv')),
                                   ({'m08_revision':'V1.5','m04_revision':'V1.3'},base+('m08','usv','m04','frigate','fragata'))):
            proof=matrix(aliases)
            audit.audit_scope_matrix(manifest,proof)
            self.assertRaisesRegex(ValueError,'incomplete navigation scope matrix',audit.audit_scope_matrix,manifest,proof[:-1])
            forged=proof[:-1]+[proof[0]]
            self.assertRaisesRegex(ValueError,'invalid navigation scope matrix',audit.audit_scope_matrix,manifest,forged)
        self.assertRaisesRegex(ValueError,'incomplete navigation scope matrix',audit.audit_scope_matrix,{},matrix(base+('m08','usv')))
        self.assertRaisesRegex(ValueError,'invalid naval scope capability',audit.audit_scope_matrix,{'m08_revision':''},matrix(base))
    def test_naval_advertised_links_are_required(self):
        manifest,matrix,rows=self.scope_fixture()
        for key,revision,href in (('m08_revision','V1.5','?unidad=m08'),('m04_revision','V1.3','?unidad=m04'),('m02_revision','V1','?unidad=m02'),('m06_revision','1.5.8','?unidad=m06')):
            manifest[key]=revision
            self.assertRaisesRegex(ValueError,'missing required',audit.audit_scope_destinations,manifest,matrix,rows)
            for row in rows:
                row['nav']['links'].append(href)
            for item in matrix:
                item['destinations']=len(rows[0]['nav']['links'])
            audit.audit_scope_destinations(manifest,matrix,rows)
    def test_a06_scope_combines_with_naval_capabilities(self):
        base=('francotirador','sniper','a08','medico','logistico','g05','m07','g01','guardia')
        air=('a06','transport_heli','helicoptero_transporte')
        naval=('m08','usv','m04','frigate','fragata')
        def matrix(aliases):
            return [{'alias':alias,'width':w,'height':h,'destinations':20,'roundtrips':2,'sniper_links':1}
                    for alias in aliases for w,h in ((1280,720),(844,390))]
        for manifest, aliases in (({'a06':'V1.2 EN REVISION'},base+air),
                                  ({'a06':'V1.2 EN REVISION','m08_revision':'V1.7','m04_revision':'V1.3'},base+naval+air)):
            proof=matrix(aliases)
            audit.audit_scope_matrix(manifest,proof)
            self.assertRaisesRegex(ValueError,'incomplete navigation scope matrix',audit.audit_scope_matrix,manifest,proof[:-1])
            self.assertRaisesRegex(ValueError,'invalid navigation scope matrix',audit.audit_scope_matrix,manifest,proof[:-1]+[proof[0]])
        self.assertRaisesRegex(ValueError,'incomplete navigation scope matrix',audit.audit_scope_matrix,{},matrix(base+air))
        for invalid in ('', ' ', None, True):
            self.assertRaisesRegex(ValueError,'invalid A06 scope capability',audit.audit_scope_matrix,{'a06':invalid},matrix(base))
    def test_a06_advertised_link_is_required(self):
        manifest,matrix,rows=self.scope_fixture()
        manifest['a06']='V1.2 EN REVISION'
        self.assertRaisesRegex(ValueError,'missing required',audit.audit_scope_destinations,manifest,matrix,rows)
        for row in rows:
            row['nav']['links'].append('?unidad=a06')
        for item in matrix:
            item['destinations']=len(rows[0]['nav']['links'])
        audit.audit_scope_destinations(manifest,matrix,rows)
    def test_scope_cross_checks_truncated_count(self):
        manifest, matrix, rows = self.scope_fixture()
        matrix[0]['destinations'] = 3
        self.assertRaisesRegex(ValueError, 'scope counts', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_count_type(self):
        manifest, matrix, rows = self.scope_fixture()
        matrix[0]['destinations'] = 17.0
        self.assertRaisesRegex(ValueError, 'scope counts', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_different_views(self):
        manifest, matrix, rows = self.scope_fixture()
        for row in rows:
            row['nav']['links'].append('?unidad=extra')
        rows[1]['nav']['links'][-1] = '?unidad=another'
        for item in matrix:
            item['destinations'] = 18
        self.assertRaisesRegex(ValueError, 'differ across', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_missing_optional(self):
        manifest, matrix, rows = self.scope_fixture()
        for row in rows:
            row['nav']['links'].remove('?unidad=m07')
        for item in matrix:
            item['destinations'] = 16
        self.assertRaisesRegex(ValueError, 'missing required', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_missing_permanent(self):
        manifest, matrix, rows = self.scope_fixture()
        for row in rows:
            row['nav']['links'].remove('?unidad=a01')
        for item in matrix:
            item['destinations'] = 16
        self.assertRaisesRegex(ValueError, 'missing required', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_blank_link(self):
        manifest, matrix, rows = self.scope_fixture()
        rows[0]['nav']['links'].append(' ')
        self.assertRaisesRegex(ValueError, 'malformed', audit.audit_scope_destinations,
                               manifest, matrix, rows)
    def test_scope_cross_checks_future_link(self):
        manifest, matrix, rows = self.scope_fixture()
        for row in rows:
            row['nav']['links'].append('?unidad=future')
        for item in matrix:
            item['destinations'] = 18
        audit.audit_scope_destinations(manifest, matrix, rows)
    def test_tiny_model(self):
        self.row('mobile')['info']['framing']['height_ratio']=.20; self.save(); self.assertRaisesRegex(ValueError,'unreadable',self.run_audit)
    def test_clipping(self):
        self.row('finish')['info']['framing']['center_y_ratio']=.3; self.save(); self.assertRaisesRegex(ValueError,'clipped',self.run_audit)
    def test_navigation_cover(self):
        self.row('mobile')['nav']['summary'].update(x=200,y=140); self.save(); self.assertRaisesRegex(ValueError,'overlaps',self.run_audit)
    def test_bad_contact(self):
        self.row('desktop')['info']['contacts'][0]['wrist_error']=.01; self.save(); self.assertRaisesRegex(ValueError,'physical contact',self.run_audit)
    def test_forged_color_count(self):
        self.row('desktop')['canvas']['colors']+=1; self.save(); self.assertRaisesRegex(ValueError,'decoded canvas',self.run_audit)
    def test_fake_finish(self):
        (self.root/'finish.png').write_bytes((self.root/'desktop.png').read_bytes()); self.row('finish')['canvas']=copy.copy(self.row('desktop')['canvas']); self.save(); self.assertRaisesRegex(ValueError,'no decoded model raster change',self.run_audit)
    def test_invalid_route_mutation(self):
        (self.root/'invalid.png').write_bytes((self.root/'desktop.png').read_bytes()); self.row('invalid')['canvas']=copy.copy(self.row('desktop')['canvas']); self.save(); self.assertRaisesRegex(ValueError,'invalid route',self.run_audit)

if __name__=='__main__': unittest.main()
