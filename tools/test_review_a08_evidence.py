"""Negative cases for identity/PNG checks, using synthetic fixtures only."""
import hashlib
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw
from review_a08_evidence import browser, read_json, rgb, identity, unique, native_plan, model_identity, bastion, comparison_evidence

class AuditTests(unittest.TestCase):
    def test_identity_rejects_wrong_revision_source_and_hash(self):
        src, model = "a"*40, "b"*64
        manifest = {"source_commit":src, "bundle_sha256":"c"*64, "a08":"V1.6 EN REVISION", "a08_source_sha256":model}
        self.assertEqual(identity(manifest,src,model)["a08"],"V1.6 EN REVISION")
        for k,v in [("source_commit","d"*40),("a08_source_sha256","d"*64),("a08","V1.6 FINAL"),("bundle_sha256","bad")]:
            with self.subTest(k=k), self.assertRaises(ValueError):
                identity(dict(manifest, **{k:v}),src,model)

    def test_modern_finish_digest_required_from_independent_source(self):
        src, model, finish = "a"*40, "b"*64, "e"*64
        manifest = {"source_commit":src, "bundle_sha256":"c"*64,
                    "a08":"V1.10.3 EN REVISION", "a08_source_sha256":model}
        field = "a08_finish_source_sha256"
        with self.assertRaisesRegex(ValueError,"Missing independent finish"):
            identity(manifest,src,model)
        with self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
            identity(manifest,src,model,finish)
        manifest[field] = finish
        self.assertEqual(identity(manifest,src,model,finish)[field],finish)
        for invalid in (None, "bad", "f"*64):
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError,"finish digest"):
                identity(manifest,src,model,invalid)
        for invalid in (None, "", "f"*64):
            with self.subTest(manifest_value=invalid), self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
                identity(dict(manifest, **{field:invalid}),src,model,finish)

    def test_legacy_finish_field_optional_but_never_unverified(self):
        src, model, finish = "a"*40, "b"*64, "e"*64
        m = {"source_commit":src, "bundle_sha256":"c"*64,
             "a08":"V1.10.2 EN REVISION", "a08_source_sha256":model}
        field = "a08_finish_source_sha256"
        self.assertNotIn(field,identity(m,src,model,finish))
        m[field] = finish
        self.assertEqual(identity(m,src,model,finish)[field],finish)
        with self.assertRaisesRegex(ValueError,"Missing independent finish"):
            identity(m,src,model)
        with self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
            identity(m,src,model,"f"*64)

    def test_browser_finish_identity_rejects_mutated_served_and_public_proof(self):
        src, model, finish = "a"*40, "b"*64, "e"*64
        field = "a08_finish_source_sha256"
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            m = {"source_commit":src, "bundle_sha256":"c"*64,
                 "a08":"V1.10.3 EN REVISION", "a08_source_sha256":model, field:finish}
            r = {"manifest":m, "served":dict(m), "base":"http://127.0.0.1:8129/", "reports":[]}
            (root/"studio-version.json").write_text(json.dumps(m))
            def write():
                (root/"report.json").write_text(json.dumps(r))
            write()
            with self.assertRaisesRegex(ValueError,"alias inventory"):
                browser(root,src,model,expected_finish=finish)
            for bad in (None,"f"*64):
                r["served"][field] = bad
                write()
                with self.assertRaisesRegex(ValueError,"Wrong A08 finish"):
                    browser(root,src,model,expected_finish=finish)
            r["served"] = dict(m)
            r["base"] = "https://edwinrodri12.github.io/Tarvoka/"
            write()
            with self.assertRaisesRegex(ValueError,"Public identity differs"):
                browser(root,src,model,True,dict(m, **{field:"f"*64}),expected_finish=finish)
            with self.assertRaisesRegex(ValueError,"alias inventory"):
                browser(root,src,model,True,identity(m,src,model,finish),expected_finish=finish)
            # Historical identity cannot silently acquire a new field between receipts.
            m["a08"] = "V1.10.2 EN REVISION"
            del m[field]
            r["served"]["a08"] = m["a08"]
            r["base"] = "http://127.0.0.1:8129/"
            (root/"studio-version.json").write_text(json.dumps(m))
            write()
            with self.assertRaisesRegex(ValueError,"Served identity differs"):
                browser(root,src,model,expected_finish=finish)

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

    def test_optional_review_exact_independent_receipt(self):
        from review_a08_evidence import ALIASES, ACTIONS
        src,model,finish="a"*40,"b"*64,"e"*64
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            m=dict(source_commit=src,bundle_sha256="c"*64,a08="V1.10.3 EN REVISION",
                   a08_source_sha256=model,a08_finish_source_sha256=finish,a08_optional_review="structural-v1")
            standard=dict(manifest=m,served=dict(m),base="http://127.0.0.1:8129/",reports=[])
            review=dict(manifest=dict(m),served=dict(m),base=standard["base"],reports=[])
            for alias,(width,height) in ALIASES.items():
                url=standard["base"]+"?unidad="+alias+"&rev="+src
                old=dict(role="bomber",revision="1.10.3",same_selector=True,lod=13,stage=0,factions=8,
                         damage_states=5,visible_meshes=83,triangles=3656,transparent=0,
                         width_ratio=.8,height_ratio=.7,actions=sorted(ACTIONS))
                new=dict(old,review="structural",review_active=True,review_extra_triangles=476,
                         visible_meshes=100,triangles=4132)
                row=dict(alias=alias,width=width,height=height,url=url,info=old,errors=[])
                standard["reports"].append(row)
                image=Image.new("RGB",(width,height),(20,30,40))
                draw=ImageDraw.Draw(image)
                for i in range(20):
                    draw.rectangle((i*width//20,0,(i+1)*width//20-1,height//2),fill=(i*12,110,200-i*9))
                image.save(root/f"a08-{alias}.png")
                edited=image.copy()
                ImageDraw.Draw(edited).rectangle((20,height-40,39,height-21),fill=(230,240,250))
                edited.save(root/f"a08-review-{alias}.png")
                review["reports"].append(dict(row,url=url+"&arte=revision-estructural",info=new,changed=400))
            (root/"studio-version.json").write_text(json.dumps(m))
            def write():
                (root/"report.json").write_text(json.dumps(standard))
                (root/"optional-review.json").write_text(json.dumps(review))
            def verify():
                return browser(root,src,model,expected_finish=finish,expected_optional="structural-v1")
            write()
            with self.assertRaisesRegex(ValueError,"independently expected"):
                browser(root,src,model,expected_finish=finish)
            self.assertEqual(verify()["optional"]["pixel_differences"],{"a08":400,"bombardero":400})
            row=review["reports"][0]
            for key,bad,reason in (("changed",399,"difference mismatch"),("url",row["url"]+"&extra=1","inspected URL"),
                                   ("errors",["bad"],"browser errors")):
                saved=row[key];row[key]=bad;write()
                with self.subTest(key=key),self.assertRaisesRegex(ValueError,reason): verify()
                row[key]=saved
            for key,bad in (("triangles",4133),("review_active",False),("review_extra_triangles",0)):
                saved=row["info"][key];row["info"][key]=bad;write()
                with self.subTest(key=key),self.assertRaisesRegex(ValueError,"topology or framing"): verify()
                row["info"][key]=saved
            review["served"]["a08_optional_review"]="other";write()
            with self.assertRaisesRegex(ValueError,"receipt mismatch"): verify()
            review["served"]=dict(m)
            standard["reports"][0]["info"]["review"]="structural";write()
            with self.assertRaisesRegex(ValueError,"unexpectedly experimental"): verify()
            del standard["reports"][0]["info"]["review"];write()
            (root/"optional-review.json").unlink()
            with self.assertRaisesRegex(ValueError,"exactly one optional-review"): verify()

    def test_conformal_cockpit_three_modes(self):
        from review_a08_evidence import ALIASES,ACTIONS
        src,model,finish="a"*40,"b"*64,"e"*64
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            m=dict(source_commit=src,bundle_sha256="c"*64,a08="V1.10.3 EN REVISION",
                   a08_source_sha256=model,a08_finish_source_sha256=finish,
                   a08_optional_review="structural-v1",a08_cockpit_review="conformal-v1")
            reports=[dict(manifest=dict(m),served=dict(m),base="http://127.0.0.1:8129/",reports=[]) for _ in range(3)]
            names=["report.json","optional-review.json","cockpit-review.json"]
            for alias,(width,height) in ALIASES.items():
                url=reports[0]["base"]+"?unidad="+alias+"&rev="+src
                info=dict(role="bomber",revision="1.10.3",same_selector=True,lod=13,stage=0,
                          factions=8,damage_states=5,visible_meshes=83,triangles=3656,transparent=0,
                          width_ratio=.8,height_ratio=.7,actions=sorted(ACTIONS))
                row=dict(alias=alias,width=width,height=height,url=url,info=info,errors=[])
                image=Image.new("RGB",(width,height),(20,30,40))
                for i in range(20):
                    ImageDraw.Draw(image).rectangle((i*width//20,0,(i+1)*width//20-1,height//2),fill=(i*12,110,200-i*9))
                reports[0]["reports"].append(row)
                image.save(root/f"a08-{alias}.png")
                ImageDraw.Draw(image).rectangle((20,height-40,39,height-21),fill=(230,240,250))
                image.save(root/f"a08-review-{alias}.png")
                structural=dict(info,review="structural",review_active=True,review_extra_triangles=476,visible_meshes=100,triangles=4132)
                reports[1]["reports"].append(dict(row,url=url+"&arte=revision-estructural",info=structural,changed=400))
                ImageDraw.Draw(image).rectangle((60,height-40,79,height-21),fill=(190,100,70))
                image.save(root/f"a08-cockpit-{alias}.png")
                third=dict(info,review="cockpit",review_active=True,review_extra_triangles=916,visible_meshes=106,triangles=4572)
                reports[2]["reports"].append(dict(row,url=url+"&arte=revision-cabina",info=third,changed=400))
            (root/"studio-version.json").write_text(json.dumps(m))
            def write():
                for filename,report in zip(names,reports):
                    (root/filename).write_text(json.dumps(report))
            def verify():
                return browser(root,src,model,expected_finish=finish,expected_optional="structural-v1",expected_cockpit="conformal-v1")
            write()
            self.assertEqual(verify()["cockpit"]["pixel_differences"],{"a08":400,"bombardero":400})
            with self.assertRaisesRegex(ValueError,"independently expected optional review"):
                browser(root,src,model,expected_finish=finish,expected_optional="structural-v1")
            row=reports[2]["reports"][0]
            for key,bad,reason in (("changed",399,"difference mismatch"),("url",row["url"].replace("revision-cabina","revision-estructural"),"inspected URL"),
                                   ("errors",["failure"],"browser errors")):
                saved=row[key];row[key]=bad;write()
                with self.subTest(key=key),self.assertRaisesRegex(ValueError,reason):verify()
                row[key]=saved
            for key,bad in (("review","structural"),("triangles",4132),("review_extra_triangles",476),("review_active",False)):
                saved=row["info"][key];row["info"][key]=bad;write()
                with self.subTest(key=key),self.assertRaisesRegex(ValueError,"topology or framing"):verify()
                row["info"][key]=saved
            write()
            (root/"cockpit-review.json").unlink()
            with self.assertRaisesRegex(ValueError,"exactly one cockpit-review"):verify()

    def test_conformal_cockpit_source_capability(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);model=root/"model.gd";finish=root/"finish.gd"
            model.write_text('const REVISION := "1.10.3"\nconst F=preload("res://scripts/ui/A08InspectionFinishV110.gd")\n')
            structural='const STRUCTURE_FLAG:String="a08_structural_panel_review"\n'
            cockpit='const COCKPIT_FLAG:String="a08_cockpit_intake_review"\n'
            finish.write_text(structural+cockpit+'const COCKPIT_TRIANGLE_BUDGET:int=360\n')
            with self.assertRaisesRegex(ValueError,"Unsupported independent cockpit source"):model_identity(model,finish)
            finish.write_text(structural+cockpit+'const COCKPIT_TRIANGLE_BUDGET:int=440\nfunc _conformal_canopy_frame(): pass\n')
            self.assertEqual(model_identity(model,finish)["cockpit_review"],"conformal-v1")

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
