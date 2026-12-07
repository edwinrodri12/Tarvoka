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

if __name__=="__main__": unittest.main()
