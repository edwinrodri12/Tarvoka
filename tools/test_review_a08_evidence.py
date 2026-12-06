"""Negative cases for identity/PNG checks, using synthetic fixtures only."""
import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image
from review_a08_evidence import browser, read_json, rgb, identity, unique, native_plan, model_identity, bastion, comparison_evidence

class AuditTests(unittest.TestCase):
    def test_identity_rejects_wrong_revision_source_and_hash(self):
        src, model = "a"*40, "b"*64
        manifest = {"source_commit":src, "bundle_sha256":"c"*64, "a08":"V1.6 EN REVISION", "a08_source_sha256":model}
        self.assertEqual(identity(manifest,src,model)["a08"],"V1.6 EN REVISION")
        for k,v in [("source_commit","d"*40),("a08_source_sha256","d"*64),("a08","V1.6 FINAL"),("bundle_sha256","bad")]:
            with self.subTest(k=k), self.assertRaises(ValueError):
                identity(dict(manifest, **{k:v}),src,model)

    def test_finish_provenance_and_legacy(self):
        source, model, finish = "a"*40, "b"*64, "d"*64
        old = {"source_commit":source,"a08_source_sha256":model,"bundle_sha256":"c"*64,"a08":"V1.10.2 EN REVISION"}
        new = dict(old,a08="V1.10.3 EN REVISION")
        self.assertNotIn("a08_finish_source_sha256",identity(old,source,model,finish))
        with self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
            identity(new,source,model,finish)
        valid = dict(new,a08_finish_source_sha256=finish)
        self.assertEqual(identity(valid,source,model,finish)["a08_finish_source_sha256"],finish)
        for supplied, expected in [("e"*64,finish),("bad",finish),(None,finish),(finish,None)]:
            with self.subTest(supplied=supplied,expected=expected), self.assertRaises(ValueError):
                identity(dict(new,a08_finish_source_sha256=supplied),source,model,expected)
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            report={"manifest":valid,"served":dict(valid,a08_finish_source_sha256="e"*64),"base":"http://127.0.0.1:8129/","reports":[]}
            (root/"studio-version.json").write_text(json.dumps(valid))
            (root/"report.json").write_text(json.dumps(report))
            with self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
                browser(root,source,model,expected_finish=finish)
            report["served"]=valid
            (root/"report.json").write_text(json.dumps(report))
            with self.assertRaisesRegex(ValueError,"alias inventory"):
                browser(root,source,model,expected_finish=finish)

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

    def test_exact_revision_inventories(self):
        for rev, frames, pairs in [("1.6",25,33),("1.9.1",25,33),("1.10",33,37),("1.10.1",37,39),("1.10.2",41,41),("1.10.3",47,44)]:
            with self.subTest(revision=rev):
                names, comparisons = native_plan(rev)
                self.assertEqual((len(names), len(comparisons)), (frames,pairs))
                self.assertTrue(all(a in names and b in names for a,b in comparisons))
        with self.assertRaisesRegex(ValueError,"Unsupported"):
            native_plan("1.10.99")

    def test_exact_model_and_finish_dependency(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            model=root/"model.gd"
            finish=root/"finish.gd"
            model.write_text('const REVISION := "1.9.1"\n')
            self.assertEqual(model_identity(model)["revision"],"1.9.1")
            model.write_text('const REVISION := "1.10.2"\nconst F=preload("res://scripts/ui/A08InspectionFinishV110.gd")\n')
            with self.assertRaisesRegex(ValueError,"dependency"):
                model_identity(model)
            finish.write_text("extends RefCounted")
            self.assertEqual(model_identity(model,finish)["finish_sha256"],hashlib.sha256(finish.read_bytes()).hexdigest())
            finish.write_text("")
            with self.assertRaisesRegex(ValueError,"Missing"):
                model_identity(model,finish)

    def test_modern_comparison_is_required(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            for rev in ("1.10.1","1.10.2","1.10.3"):
                with self.subTest(revision=rev), self.assertRaisesRegex(ValueError,"hashes.json"):
                    comparison_evidence(root,rev)
            for rev in ("1.6","1.9.1","1.10"):
                self.assertEqual(comparison_evidence(root,rev),{})

    def test_bastion_receipt_rejects_duplicate_pixels_and_background(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            hashes={}
            for i,name in enumerate(f"{role}_{j}.png" for role in ("apc","bomber") for j in range(3)):
                path=root/name
                image=Image.new("RGB",(160,120),(20,30,40))
                image.putpixel((20+i,20),(200,50,90))
                image.save(path)
                hashes[name]=hashlib.sha256(path.read_bytes()).hexdigest()
            metrics={role:{"visible_meshes":5,"triangles":10,"distinct_override_materials":2,"textured_meshes":3} for role in ("apc","bomber")}
            (root/"hashes.json").write_text(json.dumps(hashes))
            (root/"metrics.json").write_text(json.dumps(metrics))
            self.assertTrue(bastion(root,True)["same_background"])
            self.assertTrue(comparison_evidence(root,"1.10.3")["bastion_comparison"]["same_background"])
            p=root/"bomber_0.png"
            image=Image.open(p).copy()
            image.putpixel((0,0),(1,2,3))
            image.save(p)
            hashes[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
            (root/"hashes.json").write_text(json.dumps(hashes))
            with self.assertRaisesRegex(ValueError,"background"):
                comparison_evidence(root,"1.10.3")
            Image.open(root/"apc_0.png").save(p,compress_level=0)
            hashes[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
            (root/"hashes.json").write_text(json.dumps(hashes))
            with self.assertRaisesRegex(ValueError,"Duplicate"):
                bastion(root,True)

if __name__ == "__main__":
    unittest.main()
