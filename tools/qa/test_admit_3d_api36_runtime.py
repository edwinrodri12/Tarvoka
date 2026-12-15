"""Synthetic packages only; no valid Android executable or runtime evidence."""
import copy
import io
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile
import admit_3d_api36_runtime as v

H='a'*40


def enc(value):
    return (json.dumps(value,sort_keys=True)+'\n').encode()


def fake_apk(extra=None):
    stream=io.BytesIO()
    with zipfile.ZipFile(stream,'w') as z:
        files={'AndroidManifest.xml':b'fixture manifest','classes.dex':b'fixture dex','lib/x86_64/libgodot_android.so':b'fixture ELF'}
        files.update(extra or {})
        for name,data in files.items():
            z.writestr(name,data)
    return stream.getvalue()


def fixture():
    files={v.APK:fake_apk(),'reference-layout.json':enc(v.LAYOUT),'source_commit.txt':(v.SOURCE+'\n').encode(),
           'source_tree.txt':(v.TREE+'\n').encode(),'harness_workflow_commit.txt':(H+'\n').encode()}
    refs={}
    for kind,name,states in [('active','battle-reference.json',('initial','after_first','after_second','after_third')),('pending','pending-reference.json',('baseline','after_a','after_b'))]:
        files[name]=enc(dict(schema=1,battle_view='3d',canvas=[1520,720],physical=[2280,1080],points={p:[.4,.5] for p in v.CONTROLS[kind]},**{s:{'fixture':i} for i,s in enumerate(states)}))
        refs[kind]=v.sha(files[name])
    native=dict(status='PASS_3D_BACK_NATIVE_ARCHIVE_CONTENT_ONLY',source_commit=v.SOURCE,source_tree=v.TREE,harness_commit=v.NATIVE_HEAD,tree_blobs=2149,suites=24,a03_frames=28,native_back_receipt=True,physical_device_approved=False,artistic_approval=False,production_approved=False,android_physical_calibration_approved=False,desktop_calibration_sha256={tag:'c'*64 for tag in v.CAPTURES},safe_desktop_reference_sha256=refs)
    files['native-archive-content.json']=enc(native)
    files['atlas-archive-content.json']=enc(dict(status='PASS_ATLAS_ARCHIVE_CONTENT_ONLY',atlas_harness=v.ATLAS_HEAD,frames=128,production_approved=False,corrected_sha256='d'*64,stale_sha256='e'*64))
    for name,run,head,aid in [('native',v.NATIVE_RUN,v.NATIVE_HEAD,1),('atlas',v.ATLAS_RUN,v.ATLAS_HEAD,2)]:
        files[name+'-upstream-artifact.json']=enc(dict(run_id=run,head_sha=head,artifact_id=aid,digest='sha256:'+'f'*64,size=100))
    sources=['project.godot','scenes/Main.tscn','export_presets.cfg','scripts/ui/Main.gd','scripts/ui/Battle3DMapView.gd','scripts/ui/BattleTerrain3D.gd','scripts/ui/TouchBoard.gd','scripts/ui/SettingsHomeScreen.gd','scripts/ui/UnitSpriteAtlas.gd','tools/bake_sfx_bank.gd']
    files['source.sha256']=''.join('a'*64+'  '+p+'\n' for p in sources).encode()
    return files


class RuntimeAdmission(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/'fixture.zip'
        self.files=fixture()

    def check(self,files=None,*,duplicate=None,manifest=None,**overrides):
        rows=dict(self.files if files is None else files)
        rows['payload.sha256']=manifest if manifest is not None else ''.join(v.sha(raw)+'  '+name+'\n' for name,raw in sorted(rows.items())).encode()
        with zipfile.ZipFile(self.path,'w',zipfile.ZIP_DEFLATED) as z:
            for name,raw in rows.items():z.writestr(name,raw)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter('ignore',UserWarning);z.writestr(duplicate,rows[duplicate])
        args=dict(archive_sha256=v.file_sha(self.path),archive_size=self.path.stat().st_size,build_harness=H)
        args.update(overrides)
        return v.admit(self.path,**args)

    def test_admission_scope(self):
        result=self.check()
        self.assertEqual(result['status'],'ADMITTED_3D_API36_BUILD_ONLY')
        self.assertEqual(result['apk_sha256'],v.sha(self.files[v.APK]))
        self.assertEqual(set(result['payload_sha256']),v.PAYLOAD)
        for key in ('emulator_runtime_approved','physical_device_approved','production_approved'):
            self.assertIs(result[key],False)

    def test_identity_and_zip(self):
        cases=[dict(archive_sha256='0'*64),dict(archive_size=1),dict(build_harness='b'*40),dict(duplicate=v.APK),dict(manifest=b'bad'),dict(manifest=b'0'*64+b'  ../bad\n')]
        for kwargs in cases:
            with self.subTest(kwargs=kwargs),self.assertRaises(ValueError):self.check(**kwargs)
        for key in ('missing','extra','traversal','bad_arch','empty_dex','stale_hash','wrong_source','wrong_tree','missing_source_inventory'):
            files=dict(self.files);manifest=None
            if key=='missing':files.pop('pending-reference.json')
            if key=='extra':files['extra.txt']=b'x'
            if key=='traversal':files['../bad']=b'x'
            if key=='bad_arch':files[v.APK]=fake_apk({'lib/arm64-v8a/libother.so':b'x'})
            if key=='empty_dex':files[v.APK]=fake_apk({'classes.dex':b''})
            if key=='stale_hash':
                manifest=''.join(v.sha(raw)+'  '+name+'\n' for name,raw in files.items()).encode();files[v.APK]=fake_apk({'extra':b'x'})
            if key=='wrong_source':files['source_commit.txt']=b'0'*40+b'\n'
            if key=='wrong_tree':files['source_tree.txt']=b'0'*40+b'\n'
            if key=='missing_source_inventory':files['source.sha256']=b'a'*64+b'  project.godot\n'
            with self.subTest(key=key),self.assertRaises(ValueError):self.check(files,manifest=manifest)

    def test_proofs_and_references(self):
        for filename,key,value in [('native-archive-content.json','native_back_receipt',False),('native-archive-content.json','suites',23),('native-archive-content.json','production_approved',True),('native-archive-content.json','desktop_calibration_sha256',{}),('atlas-archive-content.json','frames',127),('atlas-upstream-artifact.json','run_id',v.NATIVE_RUN),('native-upstream-artifact.json','digest','sha256:bad'),('native-upstream-artifact.json','artifact_id',True),('reference-layout.json','desktop_only',False)]:
            files=dict(self.files);r=json.loads(files[filename]);r[key]=value;files[filename]=enc(r)
            with self.subTest(key=key),self.assertRaises(ValueError):self.check(files)
        for key,value in [('battle_view','2d'),('physical',[1920,1080]),('points',{}),('points',{p:[.5,1005.8/1080] for p in v.CONTROLS['active']}),('points',{p:[True,.5] for p in v.CONTROLS['active']})]:
            files=dict(self.files);r=json.loads(files['battle-reference.json']);r[key]=value;files['battle-reference.json']=enc(r)
            proof=json.loads(files['native-archive-content.json']);proof['safe_desktop_reference_sha256']['active']=v.sha(files['battle-reference.json']);files['native-archive-content.json']=enc(proof)
            with self.subTest(key=key,value=value),self.assertRaises(ValueError):self.check(files)
        files=dict(self.files);files['pending-reference.json']+=b' '
        with self.assertRaises(ValueError):self.check(files)
        files=dict(self.files);files['reference-layout.json']=files['reference-layout.json'].replace(b'"schema": 1',b'"schema": 1, "schema": 1')
        with self.assertRaises(ValueError):self.check(files)


if __name__=='__main__':unittest.main()
