"""Release-specific split tests; replay immutable debug archive separately."""
import json
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import audit_api36_trial_splits as a
from test_audit_api36_dex_delivery import BASE as RELEASE_BASE, dex
from test_audit_api36_trial_splits import BASE, PACK


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup)
        self.root=Path(temp.name);self.aab=self.root/'bundle.aab';self.apks=self.root/'bundle.apks'
        self.selected=self.root/'selected';self.manifests=self.root/'manifests';self.selected.mkdir();self.manifests.mkdir()
        self.assets={'assets/project.binary':b'project','assets/scenes/Main.tscn.remap':b'main'}
        self.libs={n:b'native:'+n.encode() for n in a.LIBS}
        self.base={'AndroidManifest.xml':b'binary','classes.dex':dex()}|self.libs
        self.pack={'AndroidManifest.xml':b'binary'}|self.assets
        self.write(self.aab,{'installTime/'+n:v for n,v in self.assets.items()}|{'base/'+n:v for n,v in self.libs.items()}|{'base/dex/classes.dex':dex()})
        (self.manifests/'base.apk.xml').write_bytes(RELEASE_BASE)
        (self.manifests/'pack.apk.xml').write_bytes(PACK.replace(b'bundleqa',b'releaseqa'))
        self.repack()

    def write(self,path,rows):
        with zipfile.ZipFile(path,'w') as z:
            for n,v in rows.items():z.writestr(n,v)

    def repack(self):
        self.write(self.selected/'base.apk',self.base);self.write(self.selected/'pack.apk',self.pack)
        self.write(self.apks,{'toc.pb':b'toc'}|{'splits/'+p.name:p.read_bytes() for p in self.selected.iterdir()})

    def collect(self):
        with patch.object(a,'elf_offsets',return_value={'zip_data_offset':16384,'load_segments':4}):
            return a.collect(self.aab,self.apks,self.selected,self.manifests,pin=a.digest(self.aab.read_bytes()),mode='release')

    def test_release_exact_payload(self):
        row=self.collect();self.assertEqual(row['dex_entries'],1);self.assertEqual(row['asset_entries'],2)
        self.assertIn('release split',row['scope'])

    def test_release_identity_separate_from_debug(self):
        for raw in (BASE,RELEASE_BASE.replace(b'<application ',b'<application android:debuggable="true" '),RELEASE_BASE.replace(b'allowBackup="false"',b'allowBackup="true"')):
            with self.subTest(raw=raw),self.assertRaises(ValueError):a.manifest_identity(raw,mode='release')
        with self.assertRaises(ValueError):a.manifest_identity(RELEASE_BASE)
        with self.assertRaises(ValueError):a.manifest_identity(RELEASE_BASE,mode='other')
        with patch.object(a,'PIN',a.digest(self.aab.read_bytes())):
            with self.assertRaisesRegex(ValueError,'Debug AAB pin'):self.collect()

    def test_rehashed_dex_mutation_refused(self):
        self.base['classes.dex']=dex(b'different valid DEX');self.repack()
        with self.assertRaisesRegex(ValueError,'DEX bytes differ'):self.collect()

    def test_signed_profiles_only_in_base_master(self):
        from audit_api36_profile_delivery import PREFIX,TARGET,MAGIC
        with zipfile.ZipFile(self.aab,'a') as z:
            for name,magic in MAGIC.items():
                raw=magic+b'profile fixture';z.writestr(PREFIX+name,raw);self.base[TARGET+name]=raw
        self.repack();row=self.collect();self.assertEqual(row['generated_profile_entries'],2)
        self.assertEqual(row['asset_entries'],2)
        for name in MAGIC:
            self.pack[TARGET+name]=self.base.pop(TARGET+name)
        self.repack()
        with self.assertRaisesRegex(ValueError,'outside base master'):self.collect()

    def test_nonbase_dex_refused(self):
        self.pack['classes.dex']=dex();self.repack()
        with self.assertRaisesRegex(ValueError,'Non-base split'):self.collect()


@unittest.skipUnless(os.environ.get('TARVOKA_DEBUG_SPLIT_EVIDENCE'),'Explicit real fixtures not provided')
class HistoricalReplay(unittest.TestCase):
    def test_actual_debug_receipt_unchanged(self):
        temp=tempfile.TemporaryDirectory();self.addCleanup(temp.cleanup);root=Path(temp.name)
        bundle=Path(os.environ['TARVOKA_DEBUG_BUNDLE_ARCHIVE']);splits=Path(os.environ['TARVOKA_DEBUG_SPLIT_ARCHIVE']);evidence=Path(os.environ['TARVOKA_DEBUG_SPLIT_EVIDENCE'])
        for p,pin in ((bundle,'d6c17f5a635af3192bb78e73af040d5c0a1007ca8254552a1e8bfd9f6822281a'),(splits,'a00436ad710030f0722fe0e4b3092406ace518123775fe610fb2f239ccc4a023'),(evidence,'1afacc27d88b37d606f909397c5547db7750eefa86b90fdcd61e5947ea7eefed')):
            self.assertEqual(a.digest(p.read_bytes()),pin)
        with zipfile.ZipFile(bundle) as z,zipfile.ZipFile(splits) as s,zipfile.ZipFile(evidence) as e:
            (root/'bundle.aab').write_bytes(z.read('TARVOKA-api36-debug-qa.aab'));(root/'trial.apks').write_bytes(s.read('trial.apks'))
            for prefix,archive in (('selected/',s),('manifests/',e)):
                (root/prefix).mkdir()
                for n in archive.namelist():
                    if n.startswith(prefix) and not n.endswith('/'):(root/prefix/Path(n).name).write_bytes(archive.read(n))
            expected=json.loads(e.read('split-payload.json'))
        self.assertEqual(a.collect(root/'bundle.aab',root/'trial.apks',root/'selected',root/'manifests'),expected)
        with self.assertRaisesRegex(ValueError,'Debug AAB pin'):a.collect(root/'bundle.aab',root/'trial.apks',root/'selected',root/'manifests',mode='release')


if __name__=='__main__':unittest.main()
