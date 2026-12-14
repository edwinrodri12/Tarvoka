import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import audit_api36_trial_splits as a

BASE = f'<manifest xmlns:android="{a.NS[1:-1]}" package="{a.PKG}" android:versionCode="1"><uses-sdk android:minSdkVersion="23" android:targetSdkVersion="36"/><application android:debuggable="true" android:extractNativeLibs="false"/></manifest>'.encode()
PACK = f'<manifest xmlns:android="{a.NS[1:-1]}" package="{a.PKG}" android:versionCode="1" split="installTime"/>'.encode()

class SplitTests(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name); self.aab=self.root/'trial.aab';self.apks=self.root/'trial.apks';self.selected=self.root/'selected';self.manifests=self.root/'manifests'
        self.selected.mkdir();self.manifests.mkdir()
        self.assets={'assets/project.binary':b'project','assets/scenes/Main.tscn.remap':b'main'}
        self.libs={n:b'native:'+n.encode() for n in a.LIBS}
        self.write(self.aab,{'installTime/'+n:v for n,v in self.assets.items()}|{'base/'+n:v for n,v in self.libs.items()})
        self.base={'AndroidManifest.xml':b'binary'}|self.libs;self.pack={'AndroidManifest.xml':b'binary'}|self.assets
        (self.manifests/'base.apk.xml').write_bytes(BASE);(self.manifests/'installTime.apk.xml').write_bytes(PACK)
        self.repack()
    def write(self,path,rows):
        with zipfile.ZipFile(path,'w') as z:
            for n,v in rows.items():z.writestr(n,v)
    def repack(self):
        self.write(self.selected/'base.apk',self.base);self.write(self.selected/'installTime.apk',self.pack)
        self.write(self.apks,{'toc.pb':b'toc'}|{'splits/'+p.name:p.read_bytes() for p in self.selected.iterdir()})
    def run_collect(self):
        # Synthetic payload tests deliberately mock ELF; real ELF tested separately.
        with patch.object(a,'elf_offsets',return_value={'zip_data_offset':16384,'load_segments':4}):
            return a.collect(self.aab,self.apks,self.selected,self.manifests,pin=a.digest(self.aab.read_bytes()))
    def test_valid(self):self.assertEqual(self.run_collect()['asset_entries'],2)
    def test_missing_asset(self):
        self.pack.pop('assets/project.binary');self.repack()
        with self.assertRaisesRegex(ValueError,'asset bytes'):self.run_collect()
    def test_moved_asset(self):
        self.base['assets/project.binary']=self.pack.pop('assets/project.binary');self.repack()
        with self.assertRaisesRegex(ValueError,'ownership'):self.run_collect()
    def test_native_mutation(self):
        self.base[next(iter(self.libs))]=b'changed';self.repack()
        with self.assertRaisesRegex(ValueError,'native payload'):self.run_collect()
    def test_changed_apk(self):
        self.write(self.selected/'base.apk',{'AndroidManifest.xml':b'changed'})
        with self.assertRaisesRegex(ValueError,'exact set member'):self.run_collect()
    def test_bad_manifest(self):
        for raw in (BASE.replace(b'bundleqa',b'tarvoka'),BASE.replace(b'"36"',b'"34"'),BASE.replace(b'debuggable="true"',b'debuggable="false"'),PACK.replace(b'installTime',b'unknown')):
            with self.assertRaises(ValueError):a.manifest_identity(raw)
    def test_misaligned_real_check(self):
        p=self.selected/'base.apk'
        with zipfile.ZipFile(p) as z:
            n=next(iter(self.libs))
            with self.assertRaisesRegex(ValueError,'not aligned'):a.elf_offsets(p.read_bytes(),z.getinfo(n),z.read(n))

if __name__=='__main__':unittest.main()
