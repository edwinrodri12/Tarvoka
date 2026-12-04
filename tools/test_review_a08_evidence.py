"""Negative cases for identity/PNG checks, using synthetic fixtures only."""
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from review_a08_evidence import browser, read_json, rgb, identity, unique

class AuditTests(unittest.TestCase):
    def test_identity_rejects_wrong_revision_source_and_hash(self):
        src, model = "a"*40, "b"*64
        manifest = {"source_commit":src, "bundle_sha256":"c"*64, "a08":"V1.6 EN REVISION", "a08_source_sha256":model}
        self.assertEqual(identity(manifest,src,model)["a08"],"V1.6 EN REVISION")
        for k,v in [("source_commit","d"*40),("a08_source_sha256","d"*64),("a08","V1.6 FINAL"),("bundle_sha256","bad")]:
            with self.subTest(k=k), self.assertRaises(ValueError):
                identity(dict(manifest, **{k:v}),src,model)

    def test_duplicate_names_keys_and_nonfinite(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            file=root/"report.json"
            for malformed in ['{"a":1,"a":2}', '{"a":NaN}']:
                file.write_text(malformed)
                with self.assertRaises(ValueError):
                    read_json(file)
            (root/"other").mkdir()
            (root/"other"/file.name).write_text("{}")
            with self.assertRaises(ValueError):
                unique(root,file.name)

    def test_bad_png_dimensions(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"frame.png"
            Image.new("RGB",(80,60)).save(p)
            self.assertEqual(rgb(p,(80,60)).size,(80,60))
            with self.assertRaises(ValueError):
                rgb(p,(60,80))

    def test_browser_wrong_origin_identity_and_aliases(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            m={"source_commit":"a"*40,"bundle_sha256":"c"*64,"a08":"V1.6 EN REVISION","a08_source_sha256":"b"*64}
            r={"manifest":m,"served":m,"base":"http://127.0.0.1:8129/","reports":[]}
            (root/"studio-version.json").write_text(json.dumps(m))
            (root/"report.json").write_text(json.dumps(r))
            with self.assertRaisesRegex(ValueError,"alias inventory"):
                browser(root,"a"*40,"b"*64)
            with self.assertRaisesRegex(ValueError,"public origin"):
                browser(root,"a"*40,"b"*64,True)
            with self.assertRaisesRegex(ValueError,"Wrong source"):
                browser(root,"d"*40,"b"*64)

if __name__ == "__main__":
    unittest.main()
