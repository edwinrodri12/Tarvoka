import copy
import unittest
from audit_android_back_dex_metadata import compare, parse, KEYS, CALLBACK, EXPECTED
def fixture():
    a={k:{b"existing":("old",)} for k in KEYS}
    b=copy.deepcopy(a);b["class_annotations"][CALLBACK]=EXPECTED
    return a,b
class MetadataTests(unittest.TestCase):
    def test_exact(self):
        a,b=fixture();r=compare(a,b)
        self.assertEqual(r["class_annotations"]["added"],1)
        self.assertEqual(r["static_values"]["changed"],0)
    def test_changed_existing(self):
        for k in KEYS:
            a,b=fixture();b[k][b"existing"]=("new",)
            with self.subTest(k=k),self.assertRaises(ValueError):compare(a,b)
    def test_added_or_removed(self):
        for k in KEYS:
            a,b=fixture();b[k][b"unrelated"]=()
            with self.assertRaises(ValueError):compare(a,b)
            a,b=fixture();del b[k][b"existing"]
            with self.assertRaises(ValueError):compare(a,b)
    def test_callback_annotation_mutation(self):
        a,b=fixture();b["class_annotations"][CALLBACK]=EXPECTED[:1]
        with self.assertRaises(ValueError):compare(a,b)
    def test_malformed_header(self):
        for b in (b"",b"dex\n035\0"+bytes(104),b"dex\n039\0"+bytes(104)):
            with self.assertRaises(ValueError):parse(b)
if __name__=="__main__":unittest.main(verbosity=2)
