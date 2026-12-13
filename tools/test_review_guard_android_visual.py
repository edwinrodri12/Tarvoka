"""Synthetic auditor controls only; never Android runtime evidence."""
import hashlib,json,shutil,tempfile,unittest
from pathlib import Path
from PIL import Image
from review_guard_android_visual import audit,STATES,file_sha256
from review_guard_android_tactical import STATES as MAP_STATES

class AndroidAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.p=Path(self.tmp.name);self.runtime=self.p/'runtime';self.runtime.mkdir()
        self.commit='a'*40;self.apk=self.p/'fixture.apk';self.apk.write_bytes(b'synthetic')
        (self.p/'apk.sha256').write_text(hashlib.sha256(self.apk.read_bytes()).hexdigest())
        (self.p/'badging.txt').write_text("package: name='com.edwinrodri12.tarvoka.guardvisualqa'")
        (self.p/'device_abis.txt').write_text('x86_64')
        (self.p/'device_sdk.txt').write_text('33')
        self.report={'source_commit':self.commit,'platform':'Android','architecture':'x86_64','failures':[], 'engine':{'major':4,'minor':3},'adapter':'fixture','viewport':[400,300],'scope':'synthetic','rows':[{'faction':i,'poses':36,'damage':5,'triangle_delta':212,'parts':29,'tracked':90,'textures':39,'texture_bytes':1987895,'exact_mixed':True,'retained':0,'exact_warm':True,'terminal':{'passed':True,'late_actions':33,'exact_raster':True,'casing_absent':True}} for i in range(8)],'group':{'actors':8,'tracked':720,'retained':0,'texture_bytes':15903160,'exact_return':True,'base_frame_ms':[10]*30,'candidate_frame_ms':[12]*30}}
        self.report['tactical']={k:True for k in ('state_unchanged','same_resources','banks_released','exact_restore','peer_exact','selected_exact')}
        self.report['tactical'].update(masks=[0,4095,0,4095,0,0,4095,0],textures=39,parts=29,texture_retirements=[39]*3,retained_textures=[0]*3,activation_inventory=[{'parts':29,'textures':39,'contacts':True} for _ in range(3)],actor_bbox=[80,80,160,160],depth_clip={'near':.05,'far':48,'default_far':4000})
        tactical=self.runtime/'tactical';tactical.mkdir()
        base=Image.new('RGBA',(400,300),(20,30,40,255))
        for i in range(64):base.putpixel((i,0),(i,0,0,255))
        active=base.copy();active.paste((255,0,0,255),(100,100,110,110))
        for name in MAP_STATES:(active if name in ('active','reactivated','selected') else base).save(tactical/f'map_{name}.png')
        self.write()
        for i in range(9):
            original=Image.new('RGBA',(400,300))
            for j in range(64):original.putpixel((j,0),(j,64,128,255))
            # Stable faction distinction shared by base/arm/full. The ninth
            # fixture represents the separately framed concurrent group.
            original.paste((i*20,100,200,255),(60,60,80,80))
            arm=original.copy();arm.paste((0,255,0,255),(10,20,20,30))
            full=arm.copy();full.paste((255,0,0,255),(30,40,40,50))
            attack=full.copy();attack.paste((220,180,10,255),(100,70,120,90))
            fallen=full.copy();fallen.paste((70,80,90,255),(130,130,170,160))
            mapping={'original':original,'candidate':full,'warm':full,'restored':original,'warm_again':full,'arm':arm,'mixed_full':full,'mixed_restored':arm,'final':original,'terminal_attack':attack,'terminal_fallen':fallen,'terminal_late':fallen,'terminal_recovered':attack}
            if i<8:
                for state in STATES:mapping[state].save(self.runtime/f'f{i}_{state}.png')
            else:
                for state in ('original','candidate','restored'):mapping[state].save(self.runtime/f'eight_{state}.png')
                original.save(self.p/'device-screen.png')
    def write(self):
        (self.runtime/'receipt.json').write_text(json.dumps(self.report))
    def run_audit(self):return audit(self.p,self.commit,self.apk)
    def test_valid(self):
        result=self.run_audit();self.assertEqual(result['frames'],115);self.assertEqual(result['tactical']['frames'],8);self.assertEqual(len(result['hashes']),107);self.assertEqual(result['terminal_late_actions'],264);self.assertEqual(result['terminal_exact_raster_pairs'],16)
    def test_terminal_missing(self):
        del self.report['rows'][0]['terminal'];self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_failed(self):
        self.report['rows'][3]['terminal']['passed']=False;self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_count(self):
        self.report['rows'][7]['terminal']['late_actions']=32;self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_bool_count(self):
        self.report['rows'][7]['terminal']['late_actions']=True;self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_hero_casing_not_allowed(self):
        self.report['rows'][0]['terminal']['casing_absent']=False;self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_missing_raster_receipt(self):
        del self.report['rows'][0]['terminal']['exact_raster'];self.write()
        with self.assertRaisesRegex(ValueError,'terminal D4 proof'):self.run_audit()
    def test_terminal_late_alpha_change(self):
        path=self.runtime/'f0_terminal_late.png'
        with Image.open(path) as im:frame=im.copy()
        frame.putpixel((0,1),(0,0,0,255));frame.save(path)
        with self.assertRaisesRegex(ValueError,'late attack changed'):self.run_audit()
    def test_terminal_recovery_wrong(self):
        shutil.copyfile(self.runtime/'f0_terminal_fallen.png',self.runtime/'f0_terminal_recovered.png')
        with self.assertRaisesRegex(ValueError,'explicit recovery'):self.run_audit()
    def test_terminal_no_visible_fall(self):
        for state in ('fallen','late'):shutil.copyfile(self.runtime/'f0_terminal_attack.png',self.runtime/f'f0_terminal_{state}.png')
        with self.assertRaisesRegex(ValueError,'visible fallen'):self.run_audit()
    def test_terminal_idle_substituted_for_attack(self):
        for state in ('attack','recovered'):shutil.copyfile(self.runtime/'f0_candidate.png',self.runtime/f'f0_terminal_{state}.png')
        with self.assertRaisesRegex(ValueError,'attack differs from idle'):self.run_audit()
    def test_terminal_duplicate_faction(self):
        for state in ('fallen','late'):shutil.copyfile(self.runtime/f'f0_terminal_{state}.png',self.runtime/f'f7_terminal_{state}.png')
        with self.assertRaisesRegex(ValueError,'duplicate faction raster terminal_fallen'):self.run_audit()
    def test_alias_full_to_arm(self):
        for state in ('candidate','warm','warm_again','mixed_full'):shutil.copyfile(self.runtime/'f3_arm.png',self.runtime/f'f3_{state}.png')
        with self.assertRaisesRegex(ValueError,'layer contribution'):self.run_audit()
    def test_alpha_only_restore_failure(self):
        path=self.runtime/'f0_restored.png'
        with Image.open(path) as im:frame=im.copy()
        frame.putpixel((0,1),(0,0,0,255));frame.save(path)
        with self.assertRaisesRegex(ValueError,'restoration restored'):self.run_audit()
    def test_wrong_partial_restore(self):
        shutil.copyfile(self.runtime/'f2_original.png',self.runtime/'f2_mixed_restored.png')
        with self.assertRaisesRegex(ValueError,'restoration mixed_restored'):self.run_audit()
    def test_duplicate_faction_raster(self):
        # Different encoded PNG hashes must not conceal duplicate pixels.
        for state in STATES:
            with Image.open(self.runtime/f'f0_{state}.png') as im:
                im.save(self.runtime/f'f7_{state}.png',compress_level=1)
        with self.assertRaisesRegex(ValueError,'duplicate faction raster'):self.run_audit()
    def test_single_actor_substituted_for_group(self):
        for state in ('original','candidate','restored'):
            shutil.copyfile(self.runtime/f'f0_{state}.png',self.runtime/f'eight_{state}.png')
        with self.assertRaisesRegex(ValueError,'group aliases single actor'):self.run_audit()
    def test_missing_png(self):
        (self.runtime/'f7_final.png').unlink()
        with self.assertRaisesRegex(ValueError,'image inventory'):self.run_audit()
    def test_old_texture_budget(self):
        self.report['rows'][0]['textures']=33;self.write()
        with self.assertRaisesRegex(ValueError,'native budget'):self.run_audit()
    def test_retained_group(self):
        self.report['group']['retained']=1;self.write()
        with self.assertRaisesRegex(ValueError,'concurrent lifecycle'):self.run_audit()
    def test_streamed_hash_matches_multiblock(self):
        path=self.p/'multi.bin'; data=b'guard'*(1024*1024)
        path.write_bytes(data)
        self.assertEqual(file_sha256(path),hashlib.sha256(data).hexdigest())
    def test_truncated_device_screenshot(self):
        path=self.p/'device-screen.png';path.write_bytes(path.read_bytes()[:-18])
        with self.assertRaises((OSError,SyntaxError,ValueError)):
            self.run_audit()
    def test_apk_tampering(self):
        self.apk.write_bytes(b'tampered')
        with self.assertRaisesRegex(ValueError,'APK identity'):self.run_audit()

    def test_exact_faction_ids(self):
        for i,value in ((0,False),(1,True),(2,2.0)):
            with self.subTest(i=i,value=value):
                self.report['rows'][i]['faction']=value;self.write()
                with self.assertRaisesRegex(ValueError,'eight faction receipts'):self.run_audit()
                self.report['rows'][i]['faction']=i
    def test_exact_row_counts(self):
        row=self.report['rows'][0]
        for key in ('poses','damage','triangle_delta','parts','textures','texture_bytes','retained','tracked'):
            with self.subTest(key=key):
                original=row[key];row[key]=False if key=='retained' else float(original);self.write()
                with self.assertRaisesRegex(ValueError,'native budget'):self.run_audit()
                row[key]=original
    def test_exact_group_counts(self):
        group=self.report['group']
        for key in ('actors','tracked','texture_bytes','retained'):
            with self.subTest(key=key):
                original=group[key];group[key]=False if key=='retained' else float(original);self.write()
                with self.assertRaisesRegex(ValueError,'concurrent lifecycle'):self.run_audit()
                group[key]=original
    def test_engine_count_and_adapter(self):
        self.report['engine']['major']=4.0;self.write()
        with self.assertRaisesRegex(ValueError,'native engine'):self.run_audit()
        self.report['engine']['major']=4;self.report['adapter']=' ';self.write()
        with self.assertRaisesRegex(ValueError,'native engine'):self.run_audit()
    def test_duplicate_json_key(self):
        p=self.runtime/'receipt.json';p.write_text(p.read_text().replace('"platform": "Android"','"platform": "iOS", "platform": "Android"'))
        with self.assertRaisesRegex(ValueError,'duplicate JSON receipt key'):self.run_audit()
    def test_empty_apk_digest(self):
        (self.p/'apk.sha256').write_text('')
        with self.assertRaisesRegex(ValueError,'APK identity'):self.run_audit()
    def test_blank_device_screenshot(self):
        Image.new('RGBA',(400,300)).save(self.p/'device-screen.png')
        with self.assertRaisesRegex(ValueError,'screenshot blank'):self.run_audit()
    def make_apng(self,path):
        with Image.open(path) as im:first=im.copy()
        second=first.copy();second.putpixel((5,5),(234,56,78,255))
        first.save(path,save_all=True,append_images=[second],duration=100,loop=0)
        with Image.open(path) as im:self.assertEqual(im.n_frames,2)
    def test_animated_art_evidence(self):
        self.make_apng(self.runtime/'f0_original.png')
        with self.assertRaisesRegex(ValueError,'actual viewport PNG'):self.run_audit()
    def test_animated_tactical_evidence(self):
        self.make_apng(self.runtime/'tactical/map_original.png')
        with self.assertRaisesRegex(ValueError,'tactical viewport'):self.run_audit()
    def test_animated_adb_evidence(self):
        self.make_apng(self.p/'device-screen.png')
        with self.assertRaisesRegex(ValueError,'ADB device screenshot'):self.run_audit()

if __name__=='__main__':unittest.main()
