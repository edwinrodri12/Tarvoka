import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import MagicMock
from map_admission import NativeMapValidator, canonical_map, prepare_map


def sample(w=10, h=8):
    return {"schema_version":1,"title":"Valle del río","player_count":2,"fog":True,
            "terrain":[["plain"]*w for _ in range(h)],
            "units":[{"seat":0,"role":"line","x":0,"y":0},
                     {"seat":1,"role":"line","x":w-1,"y":h-1}]}


def raw(data):
    return json.dumps(data,ensure_ascii=False).encode()


def accept(document):
    return {"ok":True,"code":"validated","digest":hashlib.sha256(document).hexdigest()}


class AdmissionTests(unittest.TestCase):
    def test_three_supported_sizes(self):
        for w,h in ((10,8),(24,18),(40,30)):
            result=prepare_map(raw(sample(w,h)),accept)
            self.assertTrue(result["ok"])
            self.assertEqual((result["width"],result["height"]),(w,h))
            self.assertEqual(result["map_id"],hashlib.sha256(result["document"].encode()).hexdigest())

    def test_canonical_digest_and_integer_normalization(self):
        first=sample(); second=sample(); second["units"][0]["x"]=0.0
        a=prepare_map(raw(first),accept); b=prepare_map(json.dumps(second,sort_keys=True).encode(),accept)
        self.assertEqual(a,b)
        second["units"].reverse()
        self.assertNotEqual(a["map_id"],prepare_map(raw(second),accept)["map_id"])

    def test_duplicate_and_invalid_utf8(self):
        validate=MagicMock()
        for data in (b'{"title":"other",'+raw(sample())[1:],b'\xff',b'[]',b'{"x":NaN}',b'x'*65537):
            self.assertEqual(prepare_map(data,validate),{"ok":False,"code":"invalid_map"})
        validate.assert_not_called()

    def test_injected_fields(self):
        validate=MagicMock()
        for key in ("snapshot","scripts","assets","author","ruleset","winner"):
            self.assertEqual(prepare_map(raw({**sample(),key:"private"}),validate)["code"],"invalid_map")
        for key in ("hp","attack","path","id","faction"):
            data=sample(); data["units"][0][key]=1
            self.assertEqual(prepare_map(raw(data),validate)["code"],"invalid_map")
        validate.assert_not_called()

    def test_title_and_version(self):
        for change in ({"title":" "},{"title":"x"*81},{"title":"hi\nthere"},{"title":"a\u202eb"},
                       {"schema_version":True},{"player_count":4},{"fog":1}):
            self.assertEqual(prepare_map(raw({**sample(),**change}),accept)["code"],"invalid_map")
        self.assertEqual(prepare_map(json.dumps({**sample(),"title":"\ud800"}).encode(),accept)["code"],"invalid_map")

    def test_bad_geometry_and_numeric_types(self):
        for w,h in ((8,10),(11,8),(41,30)):
            self.assertEqual(prepare_map(raw(sample(w,h)),accept)["code"],"invalid_map")
        for value in (-1,10,True,0.5,"1",None):
            data=sample();data["units"][0]["x"]=value
            self.assertEqual(prepare_map(raw(data),accept)["code"],"invalid_map")
        data=raw(sample()).replace(b'"x": 0',b'"x": 0.00000000000000000000001',1)
        self.assertEqual(prepare_map(data,accept)["code"],"invalid_map")
        data=sample();data["terrain"][0][0]={"tile":"plain"}
        self.assertEqual(prepare_map(raw(data),accept)["code"],"invalid_map")
        data=sample();data["terrain"][0].pop()
        self.assertEqual(prepare_map(raw(data),accept)["code"],"invalid_map")

    def test_unit_limit_and_both_seats(self):
        for count in (0,1,129):
            data=sample();data["units"]=[data["units"][0]]*count
            self.assertEqual(prepare_map(raw(data),accept)["code"],"invalid_map")
        data=sample();data["units"][1]["seat"]=0
        self.assertEqual(prepare_map(raw(data),accept)["code"],"invalid_map")

    def test_native_authority_and_receipt_binding(self):
        data=sample();data["units"][0]["role"]="unknown_role"
        def reject(doc):
            return {"ok":False,"code":"invalid_map","digest":hashlib.sha256(doc).hexdigest()}
        self.assertEqual(prepare_map(raw(data),reject),{"ok":False,"code":"invalid_map"})
        for validator in (lambda d:{**accept(d),"snapshot":"secret"},lambda d:{**accept(d),"digest":"0"*64},
                          lambda d:{**accept(d),"ok":1},lambda d:None):
            self.assertEqual(prepare_map(raw(sample()),validator),{"ok":False,"code":"unavailable"})
        self.assertEqual(prepare_map(raw(sample()),MagicMock(side_effect=RuntimeError("private")))["code"],"unavailable")


class NativeAdapterTests(unittest.TestCase):
    def setUp(self):
        self.folder=tempfile.TemporaryDirectory();self.addCleanup(self.folder.cleanup)
        self.peer=Path(self.folder.name)/"peer.py"
        self.doc=canonical_map(raw(sample()))[0]

    def run_peer(self,source,timeout=2):
        self.peer.write_text(source)
        return prepare_map(self.doc,NativeMapValidator([sys.executable,str(self.peer)],timeout=timeout))

    def test_actual_private_subprocess(self):
        result=self.run_peer('''import sys,pathlib,json,hashlib
p,q=map(pathlib.Path,sys.argv[1:]);assert p.parent==q.parent and p.parent.stat().st_mode&0o077==0
assert p.stat().st_mode&0o077==0
q.write_text(json.dumps({'ok':True,'code':'validated','digest':hashlib.sha256(p.read_bytes()).hexdigest()}))''')
        self.assertTrue(result["ok"])

    def test_subprocess_faults(self):
        for source in ("raise SystemExit(2)","pass", "import sys,pathlib;pathlib.Path(sys.argv[2]).write_bytes(b'x'*1025)",
                       "import sys,pathlib;pathlib.Path(sys.argv[2]).symlink_to(sys.argv[1])"):
            self.assertEqual(self.run_peer(source)["code"],"unavailable")
        self.assertEqual(self.run_peer("import time;time.sleep(2)",timeout=.1)["code"],"unavailable")


if __name__=="__main__":unittest.main(verbosity=2)
