"""Reject modified, duplicate or omitted signed replay entries."""
import unittest
from review_a08_composed_replay import SIGNED,verify_signature,sha,ExactRoot
from io import BytesIO
from zipfile import ZipFile
class Memory:
    def __init__(self,files):self.files=files
    def get(self,name,limit):return self.files[name]
class Contract(unittest.TestCase):
    def setUp(self):
        self.files={x:x.encode() for x in SIGNED};self.sign()
    def sign(self,names=None):
        names=sorted(SIGNED) if names is None else names
        self.files['SHA256SUMS']=''.join(sha(self.files[n])+'  '+n+'\n' for n in names).encode()
        self.digest=sha(self.files['SHA256SUMS'])
    def verify(self):return verify_signature(Memory(self.files),self.digest)
    def test_valid(self):self.assertEqual(set(self.verify()),SIGNED)
    def test_each_mutation(self):
        for n in SIGNED:
            with self.subTest(n=n):
                old=self.files[n];self.files[n]=old+b'x'
                with self.assertRaisesRegex(ValueError,'signed member differs'):self.verify()
                self.files[n]=old
    def test_each_omission(self):
        for n in SIGNED:
            self.sign(sorted(SIGNED-{n}))
            with self.assertRaisesRegex(ValueError,'incomplete'):self.verify()
    def test_duplicate(self):
        self.sign(sorted(SIGNED)+[sorted(SIGNED)[0]])
        with self.assertRaisesRegex(ValueError,'duplicate'):self.verify()
    def test_exact_root_beats_nested_pack(self):
        with ZipFile(BytesIO(),'w') as z:
            z.writestr('index.pck',b'root')
            z.writestr('embedded/other/index.pck',b'other')
            a=ExactRoot(z)
            self.assertEqual(a.get('index.pck',100),b'root')
            with self.assertRaisesRegex(ValueError,'missing exact'):a.get('other/index.pck',100)
    def test_digest(self):
        self.digest='0'*64
        with self.assertRaisesRegex(ValueError,'digest differs'):self.verify()
if __name__=='__main__':unittest.main()
