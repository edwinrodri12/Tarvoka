"""Synthetic ZIP and orchestration fixtures; real SDK/Play execution is separate."""
import json
import sys
import tempfile
import types
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch

import audit_android_generated_universal as qa

NAMES = ('lib/arm64-v8a/libgodot_android.so','lib/arm64-v8a/libc++_shared.so')
PIN = 'a'*64
SIGN = ('Verified using v2 scheme (APK Signature Scheme v2): true\n'
        'Number of signers: 1\nSigner #1 certificate SHA-256 digest: '+PIN+'\n')


class UniversalTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.aab=self.root/'game.aab'; self.apk=self.root/'game.apk'; self.apks=self.root/'game.apks'
        self.native={n:n.encode() for n in NAMES}
        self.aab_rows={'base/'+n:v for n,v in self.native.items()}
        self.apk_rows=dict(self.native, **{'AndroidManifest.xml':b'manifest fixture'})
        self.main_target='assets/.godot/exported/123/export-'+'a'*32+'-Main.scn'
        self.assets={'assets/project.binary':b'project', 'assets/scenes/Main.tscn.remap':('[remap]\n\npath="res://'+self.main_target[7:]+'"\n').encode(), self.main_target:b'scene', 'assets/game.dat':b'game', 'assets/sdk.txt':b'sdk'}
        self.aab_rows.update({('base/' if n.endswith('sdk.txt') else 'installTime/')+n:v for n,v in self.assets.items()})
        self.aab_rows['installTime/manifest/AndroidManifest.xml']=b'asset pack manifest fixture'
        self.apk_rows.update(self.assets)
        self.write(self.aab,self.aab_rows); self.write(self.apk,self.apk_rows)
        self.make_set()

    def write(self,path,rows,compression=zipfile.ZIP_STORED):
        with zipfile.ZipFile(path,'w',compression=compression) as z:
            for n,v in rows.items(): z.writestr(n,v)

    def make_set(self, **extra):
        self.write(self.apks,{'toc.pb':b'toc fixture','universal.apk':self.apk.read_bytes(),**extra})

    def test_exact_payload_and_single_universal(self):
        self.assertEqual(set(qa.compare_payload(self.aab,self.apk)),set(NAMES))
        out=self.root/'out.apk'; qa.extract_universal(self.apks,out)
        self.assertEqual(out.read_bytes(),self.apk.read_bytes())
        with self.assertRaises(FileExistsError):qa.extract_universal(self.apks,out)

    def test_changed_missing_and_extra_libraries(self):
        for rows in (dict(self.apk_rows,**{NAMES[0]:b'changed'}),
                     {n:v for n,v in self.apk_rows.items() if n!=NAMES[1]},
                     dict(self.apk_rows,**{'lib/x86_64/libextra.so':b'extra'})):
            self.write(self.apk,rows)
            with self.assertRaises(ValueError):qa.compare_payload(self.aab,self.apk)

    def test_compression_feature_module_and_unsupported_abi(self):
        self.write(self.apk,self.apk_rows,zipfile.ZIP_DEFLATED)
        with self.assertRaisesRegex(ValueError,'must be stored'):qa.compare_payload(self.aab,self.apk)
        self.write(self.apk,self.apk_rows)
        for extra in ('feature/lib/arm64-v8a/extra.so','base/lib/armeabi-v7a/extra.so'):
            self.write(self.aab,dict(self.aab_rows,**{extra:b'x'}))
            with self.assertRaises(ValueError):qa.compare_payload(self.aab,self.apk)

    def test_duplicate_traversal_and_split_archive_rejected(self):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.apk,'a') as z:z.writestr(NAMES[0],b'other')
        with self.assertRaisesRegex(ValueError,'Duplicate'):qa.compare_payload(self.aab,self.apk)
        self.write(self.apk,dict(self.apk_rows,**{'assets/../escape':b'x'}))
        with self.assertRaisesRegex(ValueError,'Unsafe'):qa.compare_payload(self.aab,self.apk)
        self.make_set(**{'splits/base.apk':b'split'})
        with self.assertRaisesRegex(ValueError,'single universal'):qa.extract_universal(self.apks,self.root/'out.apk')

    def test_all_assets_survive_flattening(self):
        row=qa.compare_game_assets(self.aab,self.apk)
        self.assertEqual(row['entries'],len(self.assets))
        self.assertEqual(row['module_counts'],{'base':1,'installTime':4})
        for key in ('assets/game.dat','assets/sdk.txt'):
            self.write(self.apk,{n:v for n,v in self.apk_rows.items() if n!=key})
            with self.assertRaisesRegex(ValueError,'asset inventory'):qa.compare_game_assets(self.aab,self.apk)
            self.write(self.apk,dict(self.apk_rows,**{key:b'changed'}))
            with self.assertRaisesRegex(ValueError,'asset inventory'):qa.compare_game_assets(self.aab,self.apk)
        self.write(self.apk,dict(self.apk_rows,**{'assets/extra':b'x'}))
        with self.assertRaisesRegex(ValueError,'asset inventory'):qa.compare_game_assets(self.aab,self.apk)

    def test_install_time_pack_and_ambiguous_assets(self):
        for extra in ('base/assets/game.dat','other/assets/game.dat'):
            self.write(self.aab,dict(self.aab_rows,**{extra:b'game'}))
            with self.assertRaises(ValueError):qa.compare_game_assets(self.aab,self.apk)
        for key in ('installTime/manifest/AndroidManifest.xml','installTime/assets/project.binary'):
            self.write(self.aab,{n:v for n,v in self.aab_rows.items() if n!=key})
            with self.assertRaises(ValueError):qa.compare_game_assets(self.aab,self.apk)
        rows=dict(self.aab_rows);rows['base/assets/project.binary']=rows.pop('installTime/assets/project.binary')
        self.write(self.aab,rows)
        with self.assertRaisesRegex(ValueError,'outside install-time'):qa.compare_game_assets(self.aab,self.apk)

    def test_main_target_must_exist_and_be_nonempty(self):
        for key,value in (('assets/project.binary',b''),(self.main_target,b''),('assets/scenes/Main.tscn.remap',b'wrong')):
            self.write(self.apk,dict(self.apk_rows,**{key:value}))
            with self.assertRaises(ValueError):qa.compare_game_assets(self.aab,self.apk)
        self.write(self.apk,{n:v for n,v in self.apk_rows.items() if n!=self.main_target})
        with self.assertRaisesRegex(ValueError,'compiled Main'):qa.compare_game_assets(self.aab,self.apk)

    def test_signature_policy(self):
        self.assertEqual(qa.signing_report(SIGN,PIN),PIN)
        for text in (SIGN.replace('true','false'),SIGN.replace('signers: 1','signers: 2'),SIGN.replace(PIN,'b'*64),SIGN+SIGN,''):
            with self.assertRaises(ValueError):qa.signing_report(text,PIN)
        with self.assertRaises(ValueError):qa.signing_report(SIGN,'invalid')

    def execute_fixture(self, fail=None):
        # External SDK/engine/parser and trusted preflight gates are mocked.
        jar=self.root/'bundletool.jar';jar.write_bytes(b'jar');jar_pin=qa.sha256(jar)
        tools=self.root/'tools';tools.mkdir(exist_ok=True)
        for name in ('apksigner','zipalign'):(tools/name).write_bytes(b'fixture tool')
        pre=self.root/'pre';pre.mkdir(exist_ok=True)
        manifest={'package':'com.edwinrodri12.tarvoka','version_code':2,'min_sdk':24,'target_sdk':36,'debuggable':False,'test_only':False,'issues':[]}
        assets=qa.compare_game_assets(self.aab,self.apk)
        delivery=dict(asset_entries=assets['entries'],asset_bytes=assets['bytes'],module_counts=assets['module_counts'],asset_inventory_sha256=assets['inventory_sha256'])
        if fail=='delivery':delivery['asset_inventory_sha256']='0'*64
        static=dict(schema=1,status='PASS',manifest=manifest,game_delivery=delivery,native_libraries={'base/'+n:{} for n in NAMES})
        (pre/'release-preflight.json').write_text(json.dumps(static));(pre/'execution.json').write_bytes(b'fixture marker')
        bound=dict(aab_sha256=qa.sha256(self.aab),game_asset_inventory_sha256=assets['inventory_sha256'],execution_sha256=qa.sha256(pre/'execution.json'),receipts={'release-preflight.json':qa.sha256(pre/'release-preflight.json')})
        report=dict(status='PASS',apk_sha256=qa.sha256(self.apk),libraries={n:{'zip_storage':'stored','zip_aligned':True} for n in NAMES})
        if fail=='alignment':report['status']='FAIL'
        mods={'verify_android_release_execution':types.SimpleNamespace(verify=lambda *a:bound),
              'audit_android_release_candidate':types.SimpleNamespace(binary_manifest=lambda raw:raw,manifest_policy=lambda *a:dict(manifest,version_code=3) if fail=='manifest' else manifest,MAX_MANIFEST=1024),
              'audit_android_16k_pages':types.SimpleNamespace(audit=lambda raw:report)}
        def tool(path,*args):
            if fail=='tool':raise qa.subprocess.CalledProcessError(1,str(path))
            if fail=='mutation' and path.name=='zipalign':self.apks.write_bytes(b'changed')
            return SIGN if path.name=='apksigner' else ''
        with patch.dict(sys.modules,mods), patch.object(qa,'run_tool',side_effect=tool) as calls:
            row=qa.audit(self.aab,self.apks,jar,jar_pin,'b'*64,PIN if fail!='same_cert' else 'b'*64,1,pre,tools)
            self.assertEqual(calls.call_count,2)
            return row

    def test_orchestration_success_and_failures(self):
        row=self.execute_fixture();self.assertEqual(row['status'],'PASS');self.assertEqual(row['game_assets']['entries'],len(self.assets))
        for failure in ('alignment','manifest','same_cert','mutation','tool','delivery'):
            self.make_set()
            with self.subTest(failure=failure),self.assertRaises((ValueError,qa.subprocess.CalledProcessError)):
                self.execute_fixture(failure)


if __name__=='__main__':unittest.main()
