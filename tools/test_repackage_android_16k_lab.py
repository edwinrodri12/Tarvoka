"""Synthetic payload checks; actual pinned APK replay is separate."""
import tempfile
import unittest
from pathlib import Path
import zipfile
import repackage_android_16k_lab as lab


class LabTests(unittest.TestCase):
    def setUp(self):
        self.before = {name:('a'*64,8) for name in lab.LIBRARIES}
        self.before.update({'AndroidManifest.xml':('b'*64,0),'classes.dex':('c'*64,8),'assets/project.binary':('d'*64,8)})
        self.after = dict(self.before, **{name:(digest,8) for name,digest in lab.LIBRARIES.items()})

    def test_exact_native_change(self):
        result=lab.compare(self.before,self.after)
        self.assertEqual(result['unchanged_payload_members'],3)
        self.assertEqual(set(result['changed_native_members']),set(lab.LIBRARIES))

    def test_unexpected_assets_or_inventory(self):
        for changed in [dict(self.after, **{'classes.dex':('e'*64,8)}),dict(self.after,extra=('f'*64,8)),{k:v for k,v in self.after.items() if k!='assets/project.binary'}]:
            with self.assertRaises(ValueError): lab.compare(self.before,changed)

    def test_wrong_library_or_compression(self):
        name=next(iter(lab.LIBRARIES))
        for pair in [('e'*64,8),(lab.LIBRARIES[name],0),self.before[name]]:
            with self.assertRaises(ValueError): lab.compare(self.before,dict(self.after,**{name:pair}))

    def test_only_signing_metadata_ignored(self):
        for name in ['META-INF/MANIFEST.MF','META-INF/ANDROIDD.SF','META-INF/ANDROIDD.RSA']:
            self.assertIsNotNone(lab.SIGNATURE.fullmatch(name))
        for name in ['META-INF/LICENSE','META-INF/NOTICE','META-INF/services/example.SF','assets/ANDROIDD.RSA']:
            self.assertIsNone(lab.SIGNATURE.fullmatch(name))

    def test_archive_boundary(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'fixture.apk'
            for extra in ['../escape','lib/x86_64/extra.so']:
                with zipfile.ZipFile(p,'w') as z:
                    for name in list(self.before)+[extra]: z.writestr(name,b'x')
                with self.assertRaises(ValueError): lab.payload(p)

    def test_streamed_digest_on_older_python(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'payload';data=b'a'*(lab.MIB+9);p.write_bytes(data)
            self.assertEqual(lab.file_sha(p),lab.sha(data))

    def test_existing_destination_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/'fixture.apk';p.write_bytes(b'original')
            with self.assertRaisesRegex(ValueError,'new path'): lab.repack(p,Path(tmp),p)
            self.assertEqual(p.read_bytes(),b'original')


if __name__ == '__main__':
    unittest.main(verbosity=2)
