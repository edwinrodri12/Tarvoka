import struct
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch
import audit_android_a08_export as qa


class A08Tests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.file=self.root/'test.apk'
        self.pins={n:qa.git_blob(n.encode()) for n in ('A08ProductionArt','A08BomberV1')}
        p=patch.object(qa,'PINS',self.pins);p.start();self.addCleanup(p.stop)
        (self.root/'scripts/ui').mkdir(parents=True)
        for n in self.pins:(self.root/'scripts/ui'/f'{n}.gd').write_bytes(n.encode())
        self.preset('')
        self.rows={}
        for n in self.pins:
            base='scripts/ui/'+n
            self.rows['assets/'+base+'.gd.remap']=f'[remap]\n\npath="res://{base}.gdc"\n'.encode()
            self.rows['assets/'+base+'.gdc']=b'GDSC'+struct.pack('<II',100,0)+b'token fixture'

    def preset(self,exclusions):
        (self.root/'export_presets.cfg').write_text(f'[preset.0]\nexport_filter="all_resources"\nexclude_filter="{exclusions}"\n[preset.0.options]\n')

    def write(self,rows):
        with zipfile.ZipFile(self.file,'w') as z:
            for n,v in rows.items():z.writestr(n,v)

    def test_sources_and_compiled_closure(self):
        self.assertEqual(qa.source(self.root)['pinned_sources'],2)
        self.write(self.rows);self.assertEqual(qa.apk(self.file)['compiled_dependencies'],2)

    def test_source_drift_and_exclusion(self):
        self.preset('scripts/ui/A08*.gd')
        with self.assertRaisesRegex(ValueError,'excluded'):qa.source(self.root)
        self.preset('');(self.root/'scripts/ui/A08BomberV1.gd').write_text('changed')
        with self.assertRaisesRegex(ValueError,'source changed'):qa.source(self.root)

    def test_missing_resource_and_remap_alias(self):
        for n in list(self.rows):
            self.write({k:v for k,v in self.rows.items() if k!=n})
            with self.assertRaisesRegex(ValueError,'Missing compiled'):qa.apk(self.file)
        key='assets/scripts/ui/A08BomberV1.gd.remap'
        self.write(dict(self.rows,**{key:self.rows[key].replace(b'A08BomberV1',b'A08ProductionArt')}))
        with self.assertRaisesRegex(ValueError,'Unexpected A08 remap'):qa.apk(self.file)

    def test_wrong_token_version_and_truncated_payload(self):
        key='assets/scripts/ui/A08BomberV1.gdc'
        for raw in (b'GDSC',b'GDSC'+struct.pack('<II',101,0)+b'fixture',b'GDSC'+struct.pack('<II',100,qa.MAX_SCRIPT+1)+b'fixture'):
            self.write(dict(self.rows,**{key:raw}))
            with self.assertRaises(ValueError):qa.apk(self.file)

    def test_ambiguous_archive(self):
        self.write(dict(self.rows,**{'assets/../other':b'x'}))
        with self.assertRaisesRegex(ValueError,'Unsafe'):qa.apk(self.file)
        self.write(self.rows)
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.file,'a') as z:z.writestr(next(iter(self.rows)),b'other')
        with self.assertRaisesRegex(ValueError,'Invalid APK ZIP'):qa.apk(self.file)


if __name__=='__main__':unittest.main()
