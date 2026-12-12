"""Synthetic retention archive cases; no production or renderer pass implied."""
import hashlib
import io
import json
from pathlib import Path
import tarfile
import tempfile
import unittest
import warnings
from zipfile import ZipFile
from recover_m03_review_bundle import recover_review,file_sha,TAR_PATH

def sha(data):return hashlib.sha256(data).hexdigest()

class RetainedPackageContract(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root=Path(self.temp.name)
        self.archive=self.root/"review.zip"
        self.output=self.root/"bundle.zip"
        self.pck=b"actual test payload"
        self.manifest=dict(source_commit="a"*40,bundle_sha256=sha(self.pck),m03="V1.38")
        self.report=dict(source_commit=self.manifest["source_commit"],bundle_sha256=self.manifest["bundle_sha256"],revision="V1.38")
        self.tar=self.make_tar(self.pck,self.manifest)
        self.files={"artifact.tar":self.tar,"tar-sha256.txt":(sha(self.tar)+"  "+TAR_PATH+"\n").encode(),
                    "mobile-independent.json":json.dumps(self.report).encode(),
                    "studio-version.json":json.dumps(self.manifest).encode()}

    def make_tar(self,pck,manifest):
        stream=io.BytesIO()
        with tarfile.open(fileobj=stream,mode="w") as t:
            for name,data in (("index.pck",pck),("studio-version.json",json.dumps(manifest).encode()),
                              ("index.html",b'<a href="?unidad=m03">M03</a>')):
                entry=tarfile.TarInfo("./"+name)
                entry.size=len(data)
                t.addfile(entry,io.BytesIO(data))
        return stream.getvalue()

    def run_case(self,expected=None,duplicate=False):
        with ZipFile(self.archive,"w") as z:
            for n,data in self.files.items():z.writestr(n,data)
            if duplicate:
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    z.writestr("artifact.tar",self.tar)
        return recover_review(self.archive,expected or file_sha(self.archive),self.manifest,self.output)

    def reject(self,message,**kwargs):
        with self.assertRaisesRegex(ValueError,message):self.run_case(**kwargs)
        self.assertFalse(self.output.exists())
        self.assertFalse(list(self.root.glob("*.part")))

    def test_valid_retention_keeps_exact_tar(self):
        receipt=self.run_case()
        with ZipFile(self.output) as z:
            self.assertEqual(z.namelist(),["artifact.tar"])
            self.assertEqual(z.read("artifact.tar"),self.tar)
        self.assertEqual(receipt["tar_sha256"],sha(self.tar))
        self.assertEqual(receipt["bundle_sha256"],sha(self.pck))

    def test_wrong_archive_sha(self):self.reject("archive SHA256",expected="f"*64)
    def test_missing_receipt(self):
        del self.files["mobile-independent.json"]
        self.reject("inventory")
    def test_duplicate_tar(self):self.reject("inventory",duplicate=True)
    def test_extra_path(self):
        self.files["../extra"]=b"x"
        self.reject("inventory")
    def test_forged_manifest(self):
        self.files["studio-version.json"]=json.dumps({**self.manifest,"source_commit":"b"*40}).encode()
        self.reject("manifest mismatch")
    def test_forged_mobile_identity(self):
        self.files["mobile-independent.json"]=json.dumps({**self.report,"revision":"V1.39"}).encode()
        self.reject("mobile identity")
    def test_changed_tar(self):
        self.files["artifact.tar"]=self.tar+b"x"
        self.reject("tar SHA256")
    def test_changed_pck_even_with_recomputed_tar_receipt(self):
        bad=self.make_tar(b"changed payload",self.manifest)
        self.files["artifact.tar"]=bad
        self.files["tar-sha256.txt"]=(sha(bad)+"  "+TAR_PATH+"\n").encode()
        self.reject("actual Pages PCK hash mismatch")
    def test_reject_overwriting_existing_proof(self):
        self.output.write_bytes(b"keep")
        with self.assertRaisesRegex(ValueError,"overwrite"):self.run_case()
        self.assertEqual(self.output.read_bytes(),b"keep")
    def test_bad_receipt_path(self):
        self.files["tar-sha256.txt"]=(sha(self.tar)+"  arbitrary.tar\n").encode()
        self.reject("tar receipt")

if __name__=="__main__":unittest.main()
