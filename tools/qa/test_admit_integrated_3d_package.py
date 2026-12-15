"""Synthetic fixture tests, not a real APK or Android runtime proof."""
import json
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile
import admit_integrated_3d_package as gate

COMMIT='a'*40
TREE='b'*40
MASTERS=Path(__file__).resolve().parents[2]/'docs/OST43_MASTERS.sha256'

class Admission(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.receipts=self.root/'receipts'; self.receipts.mkdir()
        self.native=self.root/'native'; self.native.mkdir()
        self.apk=self.root/'test.apk'
        rows=gate.original_hashes(MASTERS)
        members={}
        def row(name):
            data=('fixture:'+name).encode(); members[name]=data
            return {'bytes':len(data),'sha256':gate.sha(data)}
        music={}
        for name in rows:
            member='assets/.godot/imported/'+name+'.ogg-'+'a'*32+'.oggvorbisstr'
            music[name]={'member':member,**row(member)}
        sfx={gate.PREFIX+f'fixture_{i}.res':row('assets/'+gate.PREFIX+f'fixture_{i}.res') for i in range(67)}
        a03={name:row('assets/'+name) for name in gate.A03}
        with ZipFile(self.apk,'w') as z:
            for name,data in members.items(): z.writestr(name,data)
        self.identity={'schema':2,'source_commit':COMMIT,'package':'com.edwinrodri12.tarvoka','abis':['arm64-v8a'],'launcher_verified_pngs':12,'physical_android_validation':False,'apk_bytes':self.apk.stat().st_size,'apk_sha256':gate.digest_file(self.apk)}
        self.put('source',{'source_commit':COMMIT,'source_tree':TREE})
        self.put('identity',self.identity)
        original={'count':43,'bytes':78513394,'tracks':[{'id':name,'sha256':digest} for name,digest in rows.items()]}
        self.put('ost43-source',original)
        self.put('ost43',{**original,'apk_resources':music})
        self.put('sfx',{'count':67,'loops':18,'pcm_bytes':3352912,'reference_comparison':True,'pcm_identity_sha256':gate.PCM,'resources':sfx})
        self.put('a03',{'status':'a03_package_pass','android_runtime_tested':False,'artistic_approval':False,'compiled_resources':a03})
        (self.native/'desktop-3d-calibration').mkdir()
        expected={'battle-reference.json','pending-reference.json','reference-layout.json'}|{'desktop-3d-calibration/'+name+'.png' for name in gate.CAPTURES}
        for name in expected: (self.native/name).write_bytes(('fixture:'+name).encode())
        self.cal={'schema':1,'source_commit':COMMIT,'source_tree':TREE,'desktop_only':True,'physical_device_approved':False,'production_approved':False,'sha256':{name:gate.digest_file(self.native/name) for name in expected}}
        self.put_cal()

    def put(self,name,obj):
        (self.receipts/('TARVOKA-debug.'+name+'.json')).write_text(json.dumps(obj))

    def put_cal(self):
        (self.native/'desktop-calibration-receipt.json').write_text(json.dumps(self.cal))

    def admit(self):
        return gate.admit(self.apk,self.receipts,self.native,MASTERS,COMMIT,TREE)

    def test_valid(self):
        r=self.admit()
        self.assertEqual(r['status'],'ADMITTED_COMBINED_PACKAGE_AND_DESKTOP_ONLY')
        self.assertFalse(r['android_runtime_approved'])

    def test_wrong_source(self):
        self.put('source',{'source_commit':COMMIT,'source_tree':'c'*40})
        with self.assertRaisesRegex(ValueError,'source/tree'): self.admit()

    def test_wrong_desktop(self):
        self.cal['source_commit']='c'*40; self.put_cal()
        with self.assertRaisesRegex(ValueError,'calibration identity'): self.admit()

    def test_wrong_apk(self):
        with self.apk.open('ab') as f: f.write(b'changed')
        with self.assertRaisesRegex(ValueError,'APK bytes'): self.admit()

    def test_changed_capture(self):
        (self.native/'desktop-3d-calibration/active_home.png').write_bytes(b'changed')
        with self.assertRaisesRegex(ValueError,'Calibration bytes'): self.admit()

    def test_forged_music_digest(self):
        p=self.receipts/'TARVOKA-debug.ost43.json'; r=json.loads(p.read_text()); next(iter(r['apk_resources'].values()))['sha256']='0'*64; self.put('ost43',r)
        with self.assertRaisesRegex(ValueError,'Packaged bytes'): self.admit()

    def test_wrong_sfx(self):
        p=self.receipts/'TARVOKA-debug.sfx.json'; r=json.loads(p.read_text()); r['pcm_identity_sha256']='0'*64; self.put('sfx',r)
        with self.assertRaisesRegex(ValueError,'PCM identity'): self.admit()

    def test_false_approval(self):
        self.cal['physical_device_approved']=True; self.put_cal()
        with self.assertRaisesRegex(ValueError,'calibration identity'): self.admit()

if __name__=='__main__': unittest.main(verbosity=2)
