"""Synthetic negative fixtures; no live WebGL claim."""
import json
import tempfile
import unittest
from pathlib import Path
from PIL import Image, ImageDraw
from review_a08_evidence import ALIASES,ACTIONS,sha
from review_a08_exhaust_evidence import audit,source_identity

class FourModeAudit(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name)
        self.src="a"*40
        self.pck=self.root/"index.pck"
        self.pck.write_bytes(b"synthetic package fixture")
        self.identity=dict(model_sha256="b"*64,finish_sha256="c"*64,exhaust_sha256="d"*64,adapter_sha256="e"*64)
        self.manifest=dict(source_commit=self.src,bundle_sha256=sha(self.pck),a08="V1.10.3 EN REVISION",a08_source_sha256="b"*64,a08_finish_source_sha256="c"*64,a08_exhaust_source_sha256="d"*64,a08_optional_review="structural-v1",a08_cockpit_review="conformal-v1",a08_exhaust_review="conformal-v1")
        self.reports=[dict(manifest=dict(self.manifest),served=dict(self.manifest),base="http://127.0.0.1:8129/",reports=[]) for _ in range(4)]
        for alias,(w,h) in ALIASES.items():
            base=self.reports[0]["base"]+"?unidad="+alias+"&rev="+self.src
            info=dict(role="bomber",revision="1.10.3",same_selector=True,lod=13,stage=0,factions=8,damage_states=5,visible_meshes=83,triangles=3656,transparent=0,width_ratio=.8,height_ratio=.7,actions=sorted(ACTIONS))
            row=dict(alias=alias,width=w,height=h,url=base,info=info,errors=[])
            image=Image.new("RGB",(w,h),(20,30,40))
            for i in range(20):
                ImageDraw.Draw(image).rectangle((i*w//20,0,(i+1)*w//20-1,h//2),fill=(i*12,110,200-i*9))
            self.reports[0]["reports"].append(row)
            image.save(self.root/f"a08-{alias}.png")
            for j,(mode,key,prefix,meshes,tris,extra) in enumerate((("structural","revision-estructural","review",100,4132,476),("cockpit","revision-cabina","cockpit",106,4572,916),("exhaust","revision-motores","exhaust",110,4820,1164)),1):
                ImageDraw.Draw(image).rectangle((40*j,h-40,40*j+19,h-21),fill=(230,240,250))
                image.save(self.root/f"a08-{prefix}-{alias}.png")
                self.reports[j]["reports"].append(dict(row,url=base+"&arte="+key,info=dict(info,review=mode,review_active=True,review_extra_triangles=extra,visible_meshes=meshes,triangles=tris),changed=400))
        self.write()
    def tearDown(self):
        self.tmp.cleanup()
    def write(self):
        (self.root/"studio-version.json").write_text(json.dumps(self.reports[0]["manifest"]))
        for filename,report in zip(("report.json","optional-review.json","cockpit-review.json","exhaust-review.json"),self.reports):
            (self.root/filename).write_text(json.dumps(report))
    def verify(self):
        return audit(self.root,self.src,self.identity,self.pck)
    def test_good(self):
        self.assertEqual(self.verify()["exhaust"]["bundle_sha256"],sha(self.pck))
    def test_wrong_bundle(self):
        self.pck.write_bytes(b"other")
        with self.assertRaisesRegex(ValueError,"archived PCK"):self.verify()
    def test_wrong_source(self):
        self.identity["exhaust_sha256"]="f"*64
        with self.assertRaisesRegex(ValueError,"manifest identity"):self.verify()
    def test_wrong_receipt(self):
        self.reports[3]["served"]["a08_exhaust_review"]="wrong"
        self.write()
        with self.assertRaisesRegex(ValueError,"Fourth receipt differs"):self.verify()
    def test_wrong_route(self):
        self.reports[3]["reports"][0]["url"]+="&extra=1"
        self.write()
        with self.assertRaisesRegex(ValueError,"fourth route"):self.verify()
    def test_wrong_topology(self):
        self.reports[3]["reports"][0]["info"]["triangles"]=4572
        self.write()
        with self.assertRaisesRegex(ValueError,"fourth topology"):self.verify()
    def test_wrong_controls(self):
        self.reports[3]["reports"][0]["info"]["actions"]=[]
        self.write()
        with self.assertRaisesRegex(ValueError,"Fourth changed actions"):self.verify()
    def test_missing_frame(self):
        (self.root/"a08-exhaust-a08.png").unlink()
        with self.assertRaisesRegex(ValueError,"exactly one"):self.verify()
    def test_source_contract(self):
        model,finish,exhaust,adapter=[self.root/(n+".gd") for n in ("model","finish","exhaust","adapter")]
        model.write_text('const REVISION := "1.10.3"\npreload("res://scripts/ui/A08InspectionFinishV110.gd")\npreload("res://scripts/ui/A08ExhaustInspectionReview.gd")')
        finish.write_text('const STRUCTURE_FLAG:String="a08_structural_panel_review"\nconst COCKPIT_FLAG:String="a08_cockpit_intake_review"\nconst COCKPIT_TRIANGLE_BUDGET:int=440\nfunc _conformal_canopy_frame(')
        exhaust.write_text('const FLAG:String="a08_exhaust_conformal_review"\nconst TRIANGLE_BUDGET:int=248\nfunc apply(')
        adapter.write_text('revision-motores _a08_exhaust_requested A08ExhaustReview.FLAG')
        self.assertEqual(source_identity(model,finish,exhaust,adapter)["exhaust_sha256"],sha(exhaust))
        adapter.write_text("revision-cabina")
        with self.assertRaisesRegex(ValueError,"adapter contract"):source_identity(model,finish,exhaust,adapter)

if __name__=="__main__":unittest.main()
