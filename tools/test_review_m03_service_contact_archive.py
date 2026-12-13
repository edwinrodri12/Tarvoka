import unittest
import json
from review_m03_service_contact_archive import manifest,verify_report,SOURCES,PASS
H="a"*64
def m(paths):return "".join(H+"  "+p+"\n" for p in sorted(paths)).encode()
class ArchiveTests(unittest.TestCase):
    def test_exact(self):self.assertEqual(set(manifest(m(SOURCES))),SOURCES)
    def test_missing(self):
        with self.assertRaises(ValueError):manifest(m(list(SOURCES)[:-1]))
    def test_duplicate(self):
        with self.assertRaises(ValueError):manifest(m(SOURCES)+m([next(iter(SOURCES))]))
    def test_unknown(self):
        with self.assertRaises(ValueError):manifest(m(SOURCES|{"../fake"}))
    def test_bad_digest(self):
        with self.assertRaises(ValueError):manifest(m(SOURCES).replace(b"a"*64,b"z"*64,1))
    def test_exact_report(self):verify_report((json.dumps({"frames":24})+"\n"+PASS+"\n").encode(),{"frames":24})
    def test_changed_report(self):
        with self.assertRaises(ValueError):verify_report((json.dumps({"frames":24})+"\n"+PASS+"\n").encode(),{"frames":23})
    def test_missing_pass(self):
        with self.assertRaises(ValueError):verify_report(b"{}\n",{})
if __name__=="__main__":unittest.main()
