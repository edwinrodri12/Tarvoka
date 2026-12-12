import copy
import io
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image, ImageDraw
import review_guard_pointer_evidence as q

COMMIT="a"*40

class PointerAuditTest(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name)
        self.bundle=self.root/"bundle.pck"; self.bundle.write_bytes(b"fixture")
        self.evidence=self.root/"evidence"; self.evidence.mkdir()
        digest=q.sha(self.bundle.read_bytes())
        self.manifest={"source_commit":COMMIT,"bundle_sha256":digest,
                       "guard_pointer_replay_sha256":q.sha(b"fixture replay"),
                       "guard_pointer_audit_sha256":q.sha(Path(q.__file__).read_bytes()),
                       "guard_jaw_sha256":"b"*64,"guard_lower_mask_sha256":"c"*64}
        self.report={**self.manifest,"rows":[]}
        self.put("studio-version.json",self.manifest)
        self.write(q.SCRIPT,b"fixture replay")
        self.write(q.SCRIPT.removesuffix(".cjs")+".sha256",(q.sha(b"fixture replay")+"  /tmp/"+q.SCRIPT+"\n").encode())
        self.write("pointer.log",b"PASS GUARD LOWER FACE REAL WEBGL POINTER\n")
        for w,h,mobile in q.VIEWS:
            row={"width":w,"height":h,"mobile":mobile,"frames":[],"repeats":[],"input":[],"errors":[]}
            base=Image.new("RGB",(w,h))
            draw=ImageDraw.Draw(base)
            for i in range(64):
                draw.point((i,0),fill=(i,i,i))
            for i,(key,triangles) in enumerate(q.VARIANTS):
                im=base.copy()
                if i in (1,2):
                    ImageDraw.Draw(im).rectangle((20,20,39,39),fill=(255,i,0))
                buf=io.BytesIO(); im.save(buf,format="PNG"); raw=buf.getvalue()
                name=f"{w}x{h}_{i}_{key}.png"; self.write(name,raw)
                activation=None if i==0 else {"accepted":True,"same_actor":True,"same_variant":False,"serial":3*i,"variant":i if i<3 else 0,"build_delta":int(i<3),"hit_delta":int(i==3)}
                row["frames"].append({"file":name,"key":key,"triangles":triangles,"width":w,"height":h,"scrolls":0,"changed":0 if i==0 else 400,"sha256":q.sha(raw),"holder":[0,0,.6,1],"activation":activation})
            for j,serial in enumerate(q.SERIALS):
                key=q.VARIANTS[j//2][0]
                row["repeats"].append({"key":key,"repeat":j%2,"scrolls":int(mobile and j==0),"receipt":{"accepted":True,"same_actor":True,"same_variant":True,"serial":serial,"variant":{"protection":0,"jaw":1,"mask":2}[key],"build_delta":0,"hit_delta":0}})
            row["input"]=[{"kind":"touchstart" if mobile else "pointerdown","trusted":True,"target":"CANVAS"} for _ in range(11)]
            if mobile:
                row["input"].append({"kind":"touchmove","trusted":True,"target":"CANVAS"})
            self.report["rows"].append(row)
        self.trace={"dir":1,"key":"protection","before":{"value":0,"rect":[.99,0,1,1]},"after":{"value":20,"rect":[.99,0,1,1]},"buttonBefore":[.6,2,.99,2.1],"buttonAfter":[.6,1,.99,1.1],"last":{"role":"line","tab":1}}
        self.put("mobile-scroll.jsonl",self.trace)
        self.put("report.json",self.report)

    def write(self,name,data):
        (self.evidence/name).write_bytes(data)

    def put(self,name,obj):
        self.write(name,json.dumps(obj).encode())

    def check(self):
        return q.audit(self.evidence,COMMIT,self.bundle)

    def test_valid_strict(self):
        self.assertTrue(self.check()["strict"])

    def test_legacy_never_strict(self):
        self.assertFalse(q.audit(self.evidence,COMMIT,self.bundle,True)["strict"])

    def test_receipt_tampering(self):
        for field,value in (("serial",99),("same_actor",False),("build_delta",1),("hit_delta",1)):
            with self.subTest(field=field):
                r=copy.deepcopy(self.report); r["rows"][0]["repeats"][0]["receipt"][field]=value
                self.put("report.json",r)
                with self.assertRaises(ValueError): self.check()

    def test_frame_tampering(self):
        for field,value in (("changed",399),("holder",[0,0,.5,1]),("sha256","0"*64)):
            with self.subTest(field=field):
                r=copy.deepcopy(self.report); r["rows"][1]["frames"][1][field]=value
                self.put("report.json",r)
                with self.assertRaises(ValueError): self.check()

    def test_activation_tampering(self):
        self.report["rows"][0]["frames"][1]["activation"]["same_actor"]=False
        self.put("report.json",self.report)
        with self.assertRaises(ValueError): self.check()

    def test_wrong_touch_direction(self):
        self.trace["after"]["value"]=-20
        self.put("mobile-scroll.jsonl",self.trace)
        with self.assertRaises(ValueError): self.check()

    def test_bundle_mismatch(self):
        self.bundle.write_bytes(b"wrong")
        with self.assertRaises(ValueError): self.check()

    def test_archived_proof_pair(self):
        receipt=self.check()
        self.put("guard-pointer-independent.json",receipt)
        with self.assertRaises(ValueError): self.check()
        self.write("tarvoka-guard-pointer-audit.py",Path(q.__file__).read_bytes())
        self.assertEqual(self.check(),receipt)
        self.assertFalse(q.audit(self.evidence,COMMIT)["strict"])
        self.put("guard-pointer-independent.json",{**receipt,"mobile_scrolls":99})
        with self.assertRaises(ValueError): self.check()

    def test_manifest_provenance(self):
        for key in ("guard_pointer_replay_sha256","guard_pointer_audit_sha256","guard_jaw_sha256","guard_lower_mask_sha256"):
            with self.subTest(key=key):
                m=copy.deepcopy(self.manifest); del m[key]
                self.put("studio-version.json",m)
                with self.assertRaises(ValueError): self.check()

    def test_untrusted_input(self):
        self.report["rows"][1]["input"][0]["trusted"]=False
        self.put("report.json",self.report)
        with self.assertRaises(ValueError): self.check()

class BodyPointerAuditTest(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name); self.bundle=self.root/"bundle.pck"
        self.bundle.write_bytes(b"body fixture")
        self.evidence=self.root/"evidence"; self.evidence.mkdir()
        replay=b"body replay"
        self.manifest={"source_commit":COMMIT,"bundle_sha256":q.sha(self.bundle.read_bytes()),
                       "guard_pointer_replay_sha256":q.sha(replay),
                       "guard_pointer_audit_sha256":q.sha(Path(q.__file__).read_bytes()),
                       "guard_lower_body_sha256":"d"*64}
        self.report={**self.manifest,"rows":[]}
        self.put("studio-version.json",self.manifest)
        self.write(q.SCRIPT,replay)
        self.write(q.SCRIPT.removesuffix(".cjs")+".sha256",(q.sha(replay)+"  /tmp/"+q.SCRIPT+"\n").encode())
        self.write("pointer.log",b"PASS GUARD LOWER BODY REAL WEBGL POINTER\n")
        for w,h,mobile in q.VIEWS:
            row={"width":w,"height":h,"mobile":mobile,"holder":[0,0,.6,1],"frames":[],"input":[]}
            original=Image.new("RGBA",(w,h),(0,0,0,255))
            draw=ImageDraw.Draw(original)
            for j in range(64):
                draw.point((j,0),fill=(j,j,j,255))
            for i in range(5):
                active=bool(i%2); im=original.copy()
                # Alpha-only difference proves the independent gate reads all
                # four channels rather than comparing only RGB or PNG bytes.
                if active:
                    ImageDraw.Draw(im).rectangle((20,20,39,39),fill=(0,0,0,128))
                buf=io.BytesIO(); im.save(buf,format="PNG"); raw=buf.getvalue()
                name=f"{w}x{h}_{i}.png"; self.write(name,raw)
                parts=[{"name":n,"mesh_id":str(-9223372036854775600+j%3 if active else -9223372036854775700+j),
                        "material_id":str(-9223372036854775500+j),
                        "triangles":44 if active else 12,"visible":True,"opaque":True}
                       for j,n in enumerate(sorted(q.BODY_PARTS))]
                receipt=None if not i else {"serial":i,"requested":active,"accepted":True,"active":active,"same_actor":True}
                row["frames"].append({"active":active,"receipt":receipt,"scrolls":int(mobile and i==1),
                                      "parts":parts,"changed":400 if active else 0,"file":name,"sha256":q.sha(raw),
                                      "width":w,"height":h})
            row["input"]=[{"kind":"touchstart" if mobile else "pointerdown","trusted":True,"target":"CANVAS"} for _ in range(4)]
            if mobile:
                row["input"].append({"kind":"touchmove","trusted":True,"target":"CANVAS"})
            self.report["rows"].append(row)
        self.trace={"dir":1,"key":"lower_body","before":{"value":0,"rect":[.99,0,1,1]},
                    "after":{"value":20,"rect":[.99,0,1,1]},"buttonBefore":[.6,2,.99,2.1],
                    "buttonAfter":[.6,1,.99,1.1],"last":{"role":"line","tab":1}}
        self.put("mobile-scroll.jsonl",self.trace); self.put("report.json",self.report)

    def write(self,name,data):
        (self.evidence/name).write_bytes(data)

    def put(self,name,obj):
        self.write(name,json.dumps(obj).encode())

    def check(self):
        return q.audit_body(self.evidence,COMMIT,self.bundle)

    def test_exact_rgba_and_reuse(self):
        result=self.check()
        self.assertTrue(result["strict"])
        self.assertEqual([r["changed_pixels"] for r in result["views"]],[[0,400,0,400,0]]*2)
        self.assertTrue(all(r["warm_reuse"] for r in result["views"]))
        self.assertFalse(q.audit_body(self.evidence,COMMIT)["strict"])

    def test_bad_receipts(self):
        for field,value in (("serial",99),("same_actor",False),("active",False),("accepted",False)):
            with self.subTest(field=field):
                report=copy.deepcopy(self.report)
                report["rows"][0]["frames"][1]["receipt"][field]=value
                self.put("report.json",report)
                with self.assertRaises(ValueError): self.check()

    def test_resource_ids_are_lossless_signed_int64_strings(self):
        for value in ("1","-1","9223372036854775807","-9223372036854775808"):
            self.assertTrue(q.body_resource_id(value))
        for value in (0,1,9223372036854775807,"0","-0","+1","01","1e3","9223372036854775808","-9223372036854775809"):
            self.assertFalse(q.body_resource_id(value))

    def test_bad_resources(self):
        for index,field,value in ((1,"material_id",99),(3,"mesh_id","999"),(4,"mesh_id","999"),
                                  (1,"triangles",12),(1,"opaque",False),(1,"name","RodilleraX")):
            with self.subTest(index=index,field=field):
                report=copy.deepcopy(self.report)
                report["rows"][0]["frames"][index]["parts"][0][field]=value
                self.put("report.json",report)
                with self.assertRaises(ValueError): self.check()

    def test_bad_raster_count_and_exact_return(self):
        report=copy.deepcopy(self.report); report["rows"][0]["frames"][1]["changed"]=399
        self.put("report.json",report)
        with self.assertRaises(ValueError): self.check()
        report=copy.deepcopy(self.report)
        name=report["rows"][0]["frames"][4]["file"]
        with Image.open(self.evidence/name) as im:
            image=im.convert("RGBA")
        image.putpixel((25,25),(0,0,0,128))
        buf=io.BytesIO(); image.save(buf,format="PNG"); raw=buf.getvalue()
        self.write(name,raw); report["rows"][0]["frames"][4]["sha256"]=q.sha(raw)
        report["rows"][0]["frames"][4]["changed"]=1
        self.put("report.json",report)
        with self.assertRaises(ValueError): self.check()

    def test_body_provenance_and_bundle(self):
        for key in ("guard_lower_body_sha256","guard_pointer_replay_sha256","guard_pointer_audit_sha256"):
            with self.subTest(key=key):
                m=copy.deepcopy(self.manifest); del m[key]; self.put("studio-version.json",m)
                with self.assertRaises(ValueError): self.check()
        self.put("studio-version.json",self.manifest)
        self.bundle.write_bytes(b"bad")
        with self.assertRaises(ValueError): self.check()

    def test_scroll_and_input(self):
        self.trace["after"]["value"]=-20; self.put("mobile-scroll.jsonl",self.trace)
        with self.assertRaises(ValueError): self.check()
        self.trace["after"]["value"]=20; self.put("mobile-scroll.jsonl",self.trace)
        self.report["rows"][1]["input"][0]["trusted"]=False; self.put("report.json",self.report)
        with self.assertRaises(ValueError): self.check()

    def test_archived_receipt_and_inventory(self):
        result=self.check()
        self.put("guard-lower-body-pointer-independent.json",result)
        with self.assertRaises(ValueError): self.check()
        self.write("tarvoka-guard-pointer-audit.py",Path(q.__file__).read_bytes())
        self.assertEqual(self.check(),result)
        self.write("unexpected.png",b"bad")
        with self.assertRaises(ValueError): self.check()

class HeadPointerAuditTest(unittest.TestCase):
    def setUp(self):
        tmp=tempfile.TemporaryDirectory(); self.addCleanup(tmp.cleanup)
        self.root=Path(tmp.name); self.bundle=self.root/"bundle.pck"
        self.bundle.write_bytes(b"combined fixture")
        self.evidence=self.root/"evidence"; self.evidence.mkdir()
        replay=b"combined replay"
        self.manifest={"source_commit":COMMIT,"bundle_sha256":q.sha(self.bundle.read_bytes()),
                       "guard_pointer_replay_sha256":q.sha(replay),
                       "guard_pointer_audit_sha256":q.sha(Path(q.__file__).read_bytes()),
                       **{k:hex(i+10)[2:]*64 for i,k in enumerate(q.HEAD_KEYS)}}
        self.report={**self.manifest,"rows":[]}
        self.put("studio-version.json",self.manifest)
        self.write(q.SCRIPT,replay)
        self.write(q.SCRIPT.removesuffix(".cjs")+".sha256",(q.sha(replay)+"  /tmp/"+q.SCRIPT+"\n").encode())
        self.write("pointer.log",b"PASS GUARD COMBINED HEAD BODY REAL WEBGL POINTER\n")
        for w,h,mobile in q.VIEWS:
            camera={"available":True,"active":False,"actor":"100","viewport":"200","lod":8,"size":4.0,"transform":"body"}
            close={**camera,"active":True,"size":.8,"transform":"face"}
            def body(active):
                return [{"name":n,"mesh_id":str(1000+j%3 if active else 500+j),"material_id":str(2000+j),
                         "triangles":44 if active else 12,"visible":True,"opaque":True} for j,n in enumerate(sorted(q.BODY_PARTS))]
            def receipt(i,active,head=False):
                return {"serial":i,"requested":active,"accepted":True,"active":active,"same_actor":True,**({"same_viewport":True,"same_camera":True} if head else {})}
            row={"width":w,"height":h,"mobile":mobile,"holder":[0,0,.6,1],"frames":[],"input":[],
                 "body_camera":camera,"close_camera":close,"restored_camera":camera,
                 "original_body":body(False),"active_body":body(True),"restored_body":body(False),
                 "body_on":{"receipt":receipt(5,True),"scrolls":int(mobile)},"body_off":{"receipt":receipt(6,False),"scrolls":0},
                 "enter_scrolls":0,"exit_scrolls":0,"whole_body":[]}
            original=Image.new("RGBA",(w,h),(0,0,0,255)); draw=ImageDraw.Draw(original)
            for j in range(64): draw.point((j,0),fill=(j,j,j,255))
            def save(name,im):
                buf=io.BytesIO(); im.save(buf,format="PNG"); raw=buf.getvalue()
                self.write(name,raw)
                return {"file":name,"sha256":q.sha(raw),"width":w,"height":h}
            for i in range(5):
                active=bool(i%2); im=original.copy()
                if active: ImageDraw.Draw(im).rectangle((20,20,39,39),fill=(0,0,0,128))
                parts=[{"name":n,"mesh_id":str(3000+j if active and n!=q.REFLECTION else 2500+j),"material_id":str(4000+j),
                        "triangles":112 if active and t==44 else t,"visible":not active or n!=q.REFLECTION,"opaque":True}
                       for j,(n,t) in enumerate(sorted(q.HEAD_PARTS.items()))]
                row["frames"].append({**save(f"{w}x{h}_{i}.png",im),"active":active,
                                      "receipt":receipt(i,active,True) if i else None,"scrolls":0,"parts":parts,
                                      "body_parts":body(True),"camera":close,"changed":400 if active else 0,
                                      "triangles":5668+(124 if active else 0),"meshes":67 if active else 68})
            row["whole_body"]=[save(f"{w}x{h}_body_{suffix}.png",original) for suffix in ("before","after")]
            row["input"]=[{"kind":"touchstart" if mobile else "pointerdown","trusted":True,"target":"CANVAS"} for _ in range(8)]
            if mobile: row["input"].append({"kind":"touchmove","trusted":True,"target":"CANVAS"})
            self.report["rows"].append(row)
        self.trace={"dir":1,"key":"lower_body","before":{"value":0,"rect":[.99,0,1,1]},
                    "after":{"value":20,"rect":[.99,0,1,1]},"buttonBefore":[.6,2,.99,2.1],
                    "buttonAfter":[.6,1,.99,1.1],"last":{"role":"line","tab":1}}
        self.put("mobile-scroll.jsonl",self.trace); self.put("report.json",self.report)

    def write(self,name,data):
        (self.evidence/name).write_bytes(data)

    def put(self,name,obj):
        self.write(name,json.dumps(obj).encode())

    def check(self):
        return q.audit_head(self.evidence,COMMIT,self.bundle)

    def test_combined_strict(self):
        result=self.check()
        self.assertTrue(result["strict"])
        self.assertTrue(all(r["whole_body_restored"] and r["warm_reuse"] for r in result["views"]))
        self.assertEqual([r["changed_pixels"] for r in result["views"]],[[0,400,0,400,0]]*2)

    def test_combined_corruption(self):
        for key,value in (("triangles",5668),("meshes",68),("camera",{}),("changed",399)):
            with self.subTest(key=key):
                broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1][key]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()
        for key,value in (("same_actor",False),("same_viewport",False),("same_camera",False),("serial",99)):
            with self.subTest(key=key):
                broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1]["receipt"][key]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()

    def test_combined_resource_isolation(self):
        for i,part,key,value in ((1,"body_parts","mesh_id","999"),(3,"parts","mesh_id","999"),
                                 (1,"parts","material_id","999"),(4,"parts","mesh_id","999")):
            with self.subTest(i=i,part=part,key=key):
                broken=copy.deepcopy(self.report); broken["rows"][1]["frames"][i][part][0][key]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()

    def test_whole_body_restoration(self):
        broken=copy.deepcopy(self.report)
        rec=broken["rows"][0]["whole_body"][1]
        with Image.open(self.evidence/rec["file"]) as im:
            image=im.convert("RGBA")
        image.putpixel((25,25),(0,0,0,128))
        buf=io.BytesIO(); image.save(buf,format="PNG"); raw=buf.getvalue()
        self.write(rec["file"],raw); rec["sha256"]=q.sha(raw)
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()

    def test_provenance_and_input(self):
        for key in q.HEAD_KEYS:
            with self.subTest(key=key):
                manifest=copy.deepcopy(self.manifest); del manifest[key]
                self.put("studio-version.json",manifest)
                with self.assertRaises(ValueError): self.check()
        self.put("studio-version.json",self.manifest)
        self.report["rows"][1]["input"][0]["trusted"]=False
        self.put("report.json",self.report)
        with self.assertRaises(ValueError): self.check()

class ShellPointerAuditTest(unittest.TestCase):
    # Reuse the already independently tested head fixture as a basis.
    def setUp(self):
        fixture=HeadPointerAuditTest(methodName="test_combined_strict")
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        self.evidence=fixture.evidence
        self.bundle=fixture.bundle
        self.manifest=fixture.manifest
        self.report=fixture.report
        self.trace=fixture.trace
        for i,key in enumerate(q.SHELL_KEYS):
            self.manifest[key]=f"{i+1:02x}"*32
            self.report[key]=self.manifest[key]
        self.write("pointer.log",b"PASS GUARD THREE INDEPENDENT COMPARISONS WEBGL POINTER\n")
        def shell(active):
            return [{"name":n,"mesh_id":str(6000+j if active else 5000+j),"material_id":str(7000+j),
                     "triangles":counts[1] if active else (120 if counts[0] is None else counts[0]),
                     "kind":"cylinder" if not active and n=="CuelloProtegido" else "array",
                     "visible":True,"opaque":True} for j,(n,counts) in enumerate(sorted(q.SHELL_PARTS.items()))]
        def head(active):
            return [{"name":n,"mesh_id":str(3000+j if active and n!=q.REFLECTION else 2500+j),"material_id":str(4000+j),
                     "triangles":112 if active and t==44 else t,"visible":not active or n!=q.REFLECTION,"opaque":True}
                    for j,(n,t) in enumerate(sorted(q.HEAD_PARTS.items()))]
        def click(serial,active,head=False):
            return {"receipt":{"serial":serial,"requested":active,"accepted":True,"active":active,"same_actor":True,
                               **({"same_viewport":True,"same_camera":True} if head else {})},"scrolls":0}
        for row in self.report["rows"]:
            row["initial_body"]=row["original_body"]
            row["initial_shell"]=shell(False)
            row["restored_shell"]=shell(False)
            row["initial_head"]=head(False)
            row["active_head"]=head(True)
            row["restored_head"]=head(False)
            row["body_on"]["receipt"]["serial"]=7
            row["body_off"]["receipt"]["serial"]=8
            row["head_on"]=click(5,True,True)
            row["head_off"]=click(6,False,True)
            for i,frame in enumerate(row["frames"]):
                active=bool(i%2)
                frame["parts"]=shell(active)
                frame["head_parts"]=head(True)
                frame["triangles"]=5792+(364 if active else 0)
                frame["meshes"]=67
            row["input"] += [{"kind":"touchstart" if row["mobile"] else "pointerdown","trusted":True,"target":"CANVAS"} for _ in range(2)]
        self.trace["key"]="shell_compare"
        self.put("studio-version.json",self.manifest)
        self.put("mobile-scroll.jsonl",self.trace)
        self.put("report.json",self.report)

    def write(self,name,data):
        (self.evidence/name).write_bytes(data)

    def put(self,name,obj):
        self.write(name,json.dumps(obj).encode())

    def check(self):
        return q.audit_shell(self.evidence,COMMIT,self.bundle)

    def test_shell_strict(self):
        result=self.check()
        self.assertTrue(result["strict"])
        self.assertTrue(all(r["three_independent_controls"] and r["triangle_delta"]==364 for r in result["views"]))
        self.assertEqual([r["changed_pixels"] for r in result["views"]],[[0,400,0,400,0]]*2)
        self.assertFalse(q.audit_shell(self.evidence,COMMIT)["strict"])

    def test_shell_geometry_and_resource_isolation(self):
        for index,group,field,value in ((1,"parts","triangles",1),(1,"parts","kind","cylinder"),
                                        (3,"parts","mesh_id","999"),(1,"parts","material_id","999"),
                                        (1,"head_parts","mesh_id","999"),(1,"body_parts","mesh_id","999"),
                                        (4,"parts","mesh_id","999")):
            with self.subTest(index=index,group=group,field=field):
                broken=copy.deepcopy(self.report)
                broken["rows"][0]["frames"][index][group][0][field]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()
        broken=copy.deepcopy(self.report)
        broken["rows"][0]["restored_shell"][0]["mesh_id"]="999"
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()

    def test_shell_camera_and_receipts(self):
        for field,value in (("same_actor",False),("same_viewport",False),("same_camera",False),("serial",99)):
            with self.subTest(field=field):
                broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1]["receipt"][field]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()
        for key in ("body_on","head_on","head_off","body_off"):
            with self.subTest(key=key):
                broken=copy.deepcopy(self.report); broken["rows"][1][key]["receipt"]["serial"]=99
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()

    def test_shell_provenance(self):
        for key in q.SHELL_KEYS:
            with self.subTest(key=key):
                manifest=copy.deepcopy(self.manifest); del manifest[key]
                self.put("studio-version.json",manifest)
                with self.assertRaises(ValueError): self.check()
        self.put("studio-version.json",self.manifest)
        self.bundle.write_bytes(b"wrong")
        with self.assertRaises(ValueError): self.check()

    def test_shell_raster_and_input(self):
        broken=copy.deepcopy(self.report)
        broken["rows"][0]["frames"][1]["changed"]=399
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()
        broken=copy.deepcopy(self.report)
        broken["rows"][1]["input"][0]["trusted"]=False
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()
        broken=copy.deepcopy(self.report)
        rec=broken["rows"][0]["whole_body"][1]
        with Image.open(self.evidence/rec["file"]) as im:
            image=im.convert("RGBA")
        image.putpixel((25,25),(0,0,0,128))
        buf=io.BytesIO(); image.save(buf,format="PNG"); raw=buf.getvalue()
        self.write(rec["file"],raw); rec["sha256"]=q.sha(raw)
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()

    def test_shell_archive(self):
        receipt=self.check()
        self.put("guard-shell-pointer-independent.json",receipt)
        with self.assertRaises(ValueError): self.check()
        self.write("tarvoka-guard-pointer-audit.py",Path(q.__file__).read_bytes())
        self.assertEqual(self.check(),receipt)
        self.write("extra.png",b"extra")
        with self.assertRaises(ValueError): self.check()

class MaskPointerAuditTest(unittest.TestCase):
    def setUp(self):
        fixture=ShellPointerAuditTest(methodName="test_shell_strict")
        fixture.setUp()
        self.addCleanup(fixture.doCleanups)
        self.evidence=fixture.evidence; self.bundle=fixture.bundle
        self.manifest=fixture.manifest; self.report=fixture.report; self.trace=fixture.trace
        for i,key in enumerate(q.MASK_KEYS):
            self.manifest[key]=f"{i+1:02x}"*32
            self.report[key]=self.manifest[key]
        self.write("pointer.log",b"PASS GUARD FOUR INDEPENDENT COMPARISONS WEBGL POINTER\n")
        def mask(active):
            return [{"name":n,"mesh_id":str(9000+j if active else 8000+j),"material_id":str(10000+j),
                     "triangles":count,"visible":True,"opaque":True} for j,(n,count) in enumerate(sorted(q.MASK_PARTS.items()))]
        def click(serial,active,head=True):
            return {"receipt":{"serial":serial,"requested":active,"accepted":True,"active":active,"same_actor":True,
                               **({"same_viewport":True,"same_camera":True} if head else {})},"scrolls":0}
        for row in self.report["rows"]:
            row["initial_mask"]=mask(False); row["restored_mask"]=mask(False)
            row["active_shell"]=copy.deepcopy(row["frames"][1]["parts"])
            row["mask_on"]={"receipt":{"serial":15,"variant":2,"accepted":True,"same_variant":False,"same_actor":True,"build_delta":0,"hit_delta":1},"scrolls":0}
            row["mask_off"]={"receipt":{**row["mask_on"]["receipt"],"serial":16,"variant":0},"scrolls":0}
            row["body_on"]["receipt"]["serial"]=9; row["body_off"]["receipt"]["serial"]=10
            row["head_on"]["receipt"]["serial"]=7; row["head_off"]["receipt"]["serial"]=8
            row["shell_on"]=click(5,True); row["shell_off"]=click(6,False)
            for i,frame in enumerate(row["frames"]):
                frame["parts"]=mask(bool(i%2)); frame["shell_parts"]=copy.deepcopy(row["active_shell"])
                frame["triangles"]=4848+160+124+364
            row["input"] += [{"kind":"touchstart" if row["mobile"] else "pointerdown","trusted":True,"target":"CANVAS"} for _ in range(4)]
        self.trace["key"]="mask_surface"
        self.put("studio-version.json",self.manifest); self.put("mobile-scroll.jsonl",self.trace); self.put("report.json",self.report)

    def write(self,name,data):
        (self.evidence/name).write_bytes(data)

    def put(self,name,obj):
        self.write(name,json.dumps(obj).encode())

    def check(self):
        return q.audit_mask(self.evidence,COMMIT,self.bundle)

    def test_mask_strict(self):
        result=self.check()
        self.assertTrue(result["strict"])
        self.assertTrue(all(x["four_independent_controls"] and x["triangle_delta"]==0 for x in result["views"]))
        self.assertEqual([x["changed_pixels"] for x in result["views"]],[[0,400,0,400,0]]*2)

    def test_mask_isolation(self):
        for group,field,value in (("parts","triangles",1),("parts","material_id","999"),("shell_parts","mesh_id","999"),
                                  ("body_parts","mesh_id","999"),("head_parts","mesh_id","999")):
            with self.subTest(group=group,field=field):
                broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1][group][0][field]=value
                self.put("report.json",broken)
                with self.assertRaises(ValueError): self.check()
        for index in (3,4):
            broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][index]["parts"][0]["mesh_id"]="999"
            self.put("report.json",broken)
            with self.assertRaises(ValueError): self.check()

    def test_mask_receipts_and_raster(self):
        for field,value in (("same_camera",False),("serial",99),("same_actor",False),("same_viewport",False)):
            broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1]["receipt"][field]=value
            self.put("report.json",broken)
            with self.assertRaises(ValueError): self.check()
        broken=copy.deepcopy(self.report); broken["rows"][0]["mask_on"]["receipt"]["build_delta"]=1
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()
        broken=copy.deepcopy(self.report); broken["rows"][0]["frames"][1]["changed"]=399
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()

    def test_mask_provenance_input_archive(self):
        for key in q.MASK_KEYS:
            manifest=copy.deepcopy(self.manifest); del manifest[key]
            self.put("studio-version.json",manifest)
            with self.assertRaises(ValueError): self.check()
        self.put("studio-version.json",self.manifest)
        broken=copy.deepcopy(self.report); broken["rows"][1]["input"][0]["trusted"]=False
        self.put("report.json",broken)
        with self.assertRaises(ValueError): self.check()
        self.put("report.json",self.report)
        receipt=self.check()
        self.put("guard-mask-pointer-independent.json",receipt)
        with self.assertRaises(ValueError): self.check()
        self.write("tarvoka-guard-pointer-audit.py",Path(q.__file__).read_bytes())
        self.assertEqual(self.check(),receipt)

if __name__=="__main__": unittest.main()
