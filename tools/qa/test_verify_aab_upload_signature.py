"""JDK integration fixtures using a disposable local key; never release credentials."""
import hashlib
import json
import shutil
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path


class AabSignatureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.temp.cleanup)
        cls.root = Path(cls.temp.name)
        cls.key = cls.root/'test.p12'
        cls.source = Path(__file__).with_name('VerifyAabUploadSignature.java')
        for exe in ('javac','java','keytool','jarsigner'):
            if not shutil.which(exe): raise RuntimeError('JDK 17 tool required: '+exe)
        cls.run_tool('javac','-d',str(cls.root),str(cls.source))
        cls.run_tool('keytool','-genkeypair','-alias','fixture','-keyalg','RSA','-keysize','2048',
                     '-validity','5','-dname','CN=Temporary QA Fixture','-keystore',str(cls.key),
                     '-storetype','PKCS12','-storepass','fixturepass','-keypass','fixturepass')
        cert=cls.root/'fixture.der'
        cls.run_tool('keytool','-exportcert','-alias','fixture','-keystore',str(cls.key),
                     '-storepass','fixturepass','-file',str(cert))
        cls.fingerprint=hashlib.sha256(cert.read_bytes()).hexdigest()
        cls.unsigned=cls.root/'unsigned.aab'
        with zipfile.ZipFile(cls.unsigned,'w') as z:
            z.writestr('BundleConfig.pb',b'config fixture')
            z.writestr('base/manifest/AndroidManifest.xml',b'manifest fixture')
            z.writestr('base/assets/game',b'game fixture')
        cls.signed=cls.root/'signed.aab'
        cls.run_tool('jarsigner','-keystore',str(cls.key),'-storepass','fixturepass','-keypass','fixturepass',
                     '-signedjar',str(cls.signed),str(cls.unsigned),'fixture')

    @staticmethod
    def run_tool(*args):
        return subprocess.run(args,check=True,capture_output=True,text=True,timeout=30)

    def verify(self,path,expected=None):
        return subprocess.run(['java','-cp',str(self.root),'VerifyAabUploadSignature',str(path),expected or self.fingerprint],
                              capture_output=True,text=True,timeout=20)

    def test_real_signed_fixture(self):
        r=self.verify(self.signed)
        self.assertEqual(r.returncode,0,r.stderr)
        row=json.loads(r.stdout)
        self.assertEqual(row['signed_entries'],3)
        self.assertEqual(row['aab_sha256'],hashlib.sha256(self.signed.read_bytes()).hexdigest())
        self.assertEqual(row['upload_certificate_sha256'],self.fingerprint)

    def test_unsigned_rejected(self):
        self.assertNotEqual(self.verify(self.unsigned).returncode,0)

    def test_wrong_certificate_rejected(self):
        r=self.verify(self.signed,'0'*64)
        self.assertNotEqual(r.returncode,0)
        self.assertIn('Unexpected upload certificate',r.stderr)

    def test_unsigned_added_payload_rejected(self):
        path=self.root/'extra.aab';shutil.copyfile(self.signed,path)
        with zipfile.ZipFile(path,'a') as z:z.writestr('base/assets/extra',b'unsigned')
        r=self.verify(path)
        self.assertNotEqual(r.returncode,0)
        self.assertIn('Unsigned',r.stderr)

    def test_modified_payload_rejected(self):
        path=self.root/'modified.aab'
        with zipfile.ZipFile(self.signed) as old,zipfile.ZipFile(path,'w') as new:
            for n in old.namelist():new.writestr(n,b'modified' if n=='base/assets/game' else old.read(n))
        r=self.verify(path)
        self.assertNotEqual(r.returncode,0)
        self.assertNotIn('"status":"PASS"',r.stdout)

    def test_duplicate_payload_rejected(self):
        import warnings
        path=self.root/'duplicate.aab';shutil.copyfile(self.signed,path)
        with warnings.catch_warnings(),zipfile.ZipFile(path,'a') as z:
            warnings.simplefilter('ignore',UserWarning);z.writestr('base/assets/game',b'game fixture')
        self.assertNotEqual(self.verify(path).returncode,0)


if __name__=='__main__':unittest.main()
