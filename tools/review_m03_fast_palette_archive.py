"""Independently replay the opt-in fast-palette measurement; never certify FPS."""
import argparse
import hashlib
import io
import json
import statistics
import unittest
from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageChops

SIZE=(1200,800)
NAMES={f"{kind}-{angle}-{phase}.png" for kind in ("baseline","repeat","pooled") for angle in range(2) for phase in range(3)}
def need(ok, msg):
    if not ok:
        raise ValueError(msg)
def digest(raw):
    return hashlib.sha256(raw).hexdigest()
def exact_int(x):
    return type(x) is int and x>0
def rgb(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==SIZE and im.mode=="RGB","actual RGB PNG")
        return im.copy()
def diff(a,b):
    channels=ImageChops.difference(a,b).split()
    peak=ImageChops.lighter(ImageChops.lighter(channels[0],channels[1]),channels[2])
    h=peak.histogram()
    return {"pixels_changed":sum(h[1:]),"pixels_gt3":sum(h[4:]),"max_channel_delta":max(i for i,n in enumerate(h) if n)}
def review(z):
    names=z.namelist()
    need(len(names)==len(set(names)),"duplicate archive member")
    need({n for n in names if n.endswith(".png")}==NAMES,"exact 18-frame inventory")
    doc=json.loads(z.read("receipt.json"))
    need(doc["revision"]=="1.39" and type(doc["models"]) is int and doc["models"]==36,"candidate identity")
    need(set(doc["frames"])==NAMES,"exact receipt inventory")
    frames={}
    for name in sorted(NAMES):
        raw=z.read(name)
        need(digest(raw)==doc["frames"][name],"PNG SHA "+name)
        frames[name]=rgb(raw)
    timing={}
    for mode in ("ordinary","palette"):
        values=doc[mode+"_us"]
        need(isinstance(values,list) and len(values)==12 and all(exact_int(v) for v in values),"12 integer timing samples")
        med=statistics.median(values)
        need(type(doc[mode+"_median_us"]) in (int,float) and med==doc[mode+"_median_us"],"median mismatch")
        timing[mode]={"median_us":med,"min_us":min(values),"max_us":max(values)}
        counts=doc[mode]
        need(set(counts)=={"all","fx","physical"} and all(exact_int(v) for v in counts.values()) and counts["all"]==counts["fx"]+counts["physical"],"resource accounting")
    need(doc["palette"]["fx"]==doc["ordinary"]["fx"] and doc["palette"]["physical"]<doc["ordinary"]["physical"],"FX isolation/resource reduction")
    rows=[]
    for angle in range(2):
        for phase in range(3):
            suffix=f"{angle}-{phase}.png"
            a,b,c=(frames[p+"-"+suffix] for p in ("baseline","repeat","pooled"))
            rows.append({"angle":angle,"phase":phase,"ordinary_repeat":diff(a,b),"candidate_baseline":diff(a,c),"candidate_repeat":diff(b,c)})
    for key,field in (("unpooled_repeat_exact","ordinary_repeat"),("palette_exact","candidate_baseline")):
        expected=[row[field]["pixels_changed"]==0 for row in rows]
        need(isinstance(doc[key],list) and all(type(v) is bool for v in doc[key]) and doc[key]==expected,"raster claim mismatch "+key)
    stable=all(row["ordinary_repeat"]["pixels_changed"]==0 for row in rows)
    parity=stable and all(row["candidate_baseline"]["pixels_changed"]==0 for row in rows)
    need(type(doc["candidate_pass"]) is bool and doc["candidate_pass"]==parity,"candidate verdict mismatch")
    improvement=100*(1-timing["palette"]["median_us"]/timing["ordinary"]["median_us"])
    return {"scope":"software renderer, construction time only; no Android FPS or hardware approval","timing":timing,"median_construction_improvement_pct":improvement,
            "resources":{"ordinary":doc["ordinary"],"palette":doc["palette"]},"ordinary_repeat_stable":stable,"exact_candidate_parity":parity,
            "eligible_for_promotion":False,"rows":rows}
class Contract(unittest.TestCase):
    def fixture(self, mutate=lambda d:None, omitted=None, duplicate=False):
        buf=io.BytesIO(); data=io.BytesIO()
        Image.new("RGB",SIZE,(13,24,35)).save(data,format="PNG")
        raw=data.getvalue()
        d={"revision":"1.39","models":36,"frames":dict.fromkeys(NAMES,digest(raw)),
           "ordinary_us":[20]*12,"palette_us":[19]*12,"ordinary_median_us":20,"palette_median_us":19,
           "ordinary":{"all":10,"fx":4,"physical":6},"palette":{"all":8,"fx":4,"physical":4},
           "unpooled_repeat_exact":[True]*6,"palette_exact":[True]*6,"candidate_pass":True}
        mutate(d)
        with ZipFile(buf,"w") as z:
            z.writestr("receipt.json",json.dumps(d))
            for n in sorted(NAMES-{omitted}):
                z.writestr(n,raw)
            if duplicate:
                import warnings
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    z.writestr("receipt.json",json.dumps(d))
        return ZipFile(buf)
    def test_valid(self):
        with self.fixture() as z:
            r=review(z)
            self.assertTrue(r["exact_candidate_parity"])
            self.assertFalse(r["eligible_for_promotion"])
    def test_missing(self):
        with self.fixture(omitted="repeat-0-0.png") as z,self.assertRaisesRegex(ValueError,"inventory"):
            review(z)
    def test_duplicate(self):
        with self.fixture(duplicate=True) as z,self.assertRaisesRegex(ValueError,"duplicate"):
            review(z)
    def test_hash(self):
        with self.fixture(lambda d:d["frames"].update({"baseline-0-0.png":"0"*64})) as z,self.assertRaisesRegex(ValueError,"SHA"):
            review(z)
    def test_median(self):
        with self.fixture(lambda d:d.update(ordinary_median_us=1)) as z,self.assertRaisesRegex(ValueError,"median"):
            review(z)
    def test_boolean_timing(self):
        with self.fixture(lambda d:d["ordinary_us"].__setitem__(0,True)) as z,self.assertRaisesRegex(ValueError,"timing"):
            review(z)
    def test_raster_claim(self):
        with self.fixture(lambda d:d.update(palette_exact=[False]*6)) as z,self.assertRaisesRegex(ValueError,"raster claim"):
            review(z)
    def test_verdict(self):
        with self.fixture(lambda d:d.update(candidate_pass=False)) as z,self.assertRaisesRegex(ValueError,"verdict"):
            review(z)
    def test_difference(self):
        a=Image.new("RGB",(2,2)); b=a.copy(); b.putpixel((0,0),(0,5,0)); b.putpixel((1,1),(1,0,0))
        self.assertEqual(diff(a,b),{"pixels_changed":2,"pixels_gt3":1,"max_channel_delta":5})
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path,nargs="?")
    p.add_argument("--out",type=Path)
    p.add_argument("--self-test",action="store_true")
    a=p.parse_args()
    if a.self_test:
        unittest.main(argv=["review", "-v"])
    need(a.archive is not None and a.out is not None,"archive and output required")
    with ZipFile(a.archive) as z:
        result=review(z)
    result["archive_sha256"]=digest(a.archive.read_bytes())
    a.out.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
    print("PASS independent M03 fast palette replay",json.dumps(result,sort_keys=True))
