#!/usr/bin/env python3
"""Independently decode and audit Guard facial WebGL pointer evidence."""
import argparse
import hashlib
import io
import json
import math
import re
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

VIEWS = ((1280, 720, False), (844, 390, True))
VARIANTS = (("protection", 5508), ("jaw", 4928), ("mask", 4848), ("protection", 5508))
SERIALS = (1, 2, 4, 5, 7, 8, 10, 11)
SCRIPT = "tarvoka-guard-lower-face-webgl.cjs"
FILES = {f"{w}x{h}_{i}_{key}.png" for w,h,_ in VIEWS for i,(key,_) in enumerate(VARIANTS)}
FILES |= {"report.json", "studio-version.json", "pointer.log", "mobile-scroll.jsonl", SCRIPT, SCRIPT.removesuffix(".cjs")+".sha256"}
ARCHIVED_PROOF={"guard-pointer-independent.json","tarvoka-guard-pointer-audit.py"}

def require(ok, message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def number(x):
    return type(x) in (int,float) and math.isfinite(x)

def integer(x, minimum=0):
    return type(x) is int and x >= minimum

def rect(v):
    return isinstance(v,list) and len(v)==4 and all(number(x) for x in v) and v[0]<v[2] and v[1]<v[3]

def crop_rect(holder,w,h):
    require(rect(holder) and all(-.001<=x<=1.001 for x in holder),"invalid actual model holder")
    result=(max(0,math.ceil(holder[0]*w)),max(0,math.ceil(holder[1]*h)),
            min(w,math.floor(holder[2]*w)),min(h,math.floor(holder[3]*h)))
    require(result[0]<result[2] and result[1]<result[3],"empty holder")
    return result

def changed(a,b):
    r,g,b=ImageChops.difference(a,b).split()
    return sum(ImageChops.lighter(ImageChops.lighter(r,g),b).histogram()[1:])

def inventory(names):
    return set(names) in (FILES,FILES|ARCHIVED_PROOF)

def read(source):
    if source.is_dir():
        names={p.name for p in source.iterdir()}
        require(inventory(names),"incomplete or unexpected evidence files")
        result={n:(source/n).read_bytes() for n in names}
    else:
        with zipfile.ZipFile(source) as z:
            names=z.namelist()
            require(len(names)==len(set(names)) and inventory(names),"incomplete or duplicate ZIP entries")
            require(all(0<i.file_size<=16*1024*1024 for i in z.infolist()),"invalid ZIP member size")
            require(z.testzip() is None,"ZIP CRC failure")
            result={n:z.read(n) for n in names}
    require(all(0<len(v)<=16*1024*1024 for v in result.values()),"invalid evidence size")
    return result

def audit(source,commit,bundle=None,legacy=False):
    data=read(source)
    report=json.loads(data["report.json"]); manifest=json.loads(data["studio-version.json"])
    require(re.fullmatch("[0-9a-f]{40}",commit) and report["source_commit"]==manifest["source_commit"]==commit,"source mismatch")
    digest=manifest["bundle_sha256"]
    require(isinstance(digest,str) and re.fullmatch("[0-9a-f]{64}",digest) and report["bundle_sha256"]==digest,"bundle receipt mismatch")
    if bundle is not None:
        require(sha(bundle.read_bytes())==digest,"bundle bytes mismatch")
    script_receipt=data[SCRIPT.removesuffix(".cjs")+".sha256"].decode().split()
    require(len(script_receipt)==2 and script_receipt[0]==sha(data[SCRIPT]) and Path(script_receipt[1]).name==SCRIPT,"replay digest mismatch")
    if not legacy:
        require(manifest.get("guard_pointer_replay_sha256")==sha(data[SCRIPT]),"manifest replay digest mismatch")
        require(manifest.get("guard_pointer_audit_sha256")==sha(Path(__file__).read_bytes()),"manifest audit digest mismatch")
        require(all(isinstance(manifest.get(k),str) and re.fullmatch("[0-9a-f]{64}",manifest[k])
                    for k in ("guard_jaw_sha256","guard_lower_mask_sha256")),"missing facial helper provenance")
    require(b"PASS GUARD LOWER FACE REAL WEBGL POINTER" in data["pointer.log"],"missing runtime PASS")
    rows=report["rows"]
    require(isinstance(rows,list) and len(rows)==2,"wrong device inventory")
    summaries=[]; mobile_scrolls=0; touch_moves=0
    for row,(w,h,mobile) in zip(rows,VIEWS):
        require((row["width"],row["height"])==(w,h) and row["mobile"] is mobile and row["errors"]==[],"wrong viewport or runtime errors")
        frames=row["frames"]; repeats=row["repeats"]
        require(len(frames)==4 and len(repeats)==8,"wrong frame/reselection inventory")
        images=[]; scrolls=0; holder=None
        for i,(frame,(key,triangles)) in enumerate(zip(frames,VARIANTS)):
            name=f"{w}x{h}_{i}_{key}.png"
            require(frame["file"]==name and frame["key"]==key and frame["triangles"]==triangles and (frame["width"],frame["height"])==(w,h),"wrong frame identity")
            require(integer(frame["changed"]) and integer(frame["scrolls"]),"invalid frame counters")
            scrolls+=frame["scrolls"]
            require(frame["sha256"]==sha(data[name]),"PNG digest mismatch")
            with Image.open(io.BytesIO(data[name])) as im:
                require(im.format=="PNG" and im.size==(w,h),"invalid decoded PNG")
                rgb=im.convert("RGB")
                require(len(rgb.getcolors(w*h))>=32,"blank render")
            if legacy:
                region=(0,0,int(w*.6),h)
            else:
                region=crop_rect(frame["holder"],w,h)
                require(holder is None or holder==region,"model holder changed")
                holder=region
                activation=frame.get("activation")
                if i:
                    require(activation["accepted"] is True and activation["same_actor"] is True and activation["same_variant"] is False
                            and activation["serial"]==3*i and activation["variant"]==(i if i<3 else 0)
                            and activation["build_delta"]==(1 if i<3 else 0) and activation["hit_delta"]==(0 if i<3 else 1),"invalid actual activation receipt")
                else:
                    require(activation is None,"unexpected initial activation")
            images.append(rgb.crop(region))
        deltas=[changed(a,b) for a,b in zip(images,images[1:])]
        require(all(x>=16 for x in deltas) and changed(images[0],images[-1])==0,"missing raster change or exact restoration")
        require([f["changed"] for f in frames]==[0]+deltas,"reported raster count differs")
        for j,(repeat,serial) in enumerate(zip(repeats,SERIALS)):
            key=VARIANTS[j//2][0]; r=repeat["receipt"]
            require(repeat["key"]==key and repeat["repeat"]==j%2 and integer(repeat["scrolls"]),"invalid repeat identity")
            scrolls+=repeat["scrolls"]
            require(r["serial"]==serial and r["variant"]=={"protection":0,"jaw":1,"mask":2}[key]
                    and all(r[k] is True for k in ("accepted","same_actor","same_variant"))
                    and all(type(r[k]) is int and r[k]==0 for k in ("build_delta","hit_delta")),"invalid repeat receipt")
        inputs=row["input"]
        require(isinstance(inputs,list) and all(e["trusted"] is True and e["target"]=="CANVAS" for e in inputs),"untrusted or noncanvas input")
        kind="touchstart" if mobile else "pointerdown"
        require(sum(e["kind"]==kind for e in inputs)>=11,"missing pointer events")
        if mobile:
            mobile_scrolls=scrolls; touch_moves=sum(e["kind"]=="touchmove" for e in inputs)
            require(touch_moves>=mobile_scrolls and mobile_scrolls>0,"missing mobile drag events")
        summaries.append({"width":w,"height":h,"changed_pixels":deltas,"exact_return":True,"repeats":8,"scrolls":scrolls})
    traces=[json.loads(line) for line in data["mobile-scroll.jsonl"].splitlines()]
    require(len(traces)==mobile_scrolls,"scroll receipt count differs")
    for t in traces:
        d=t["dir"]; a,b=t["before"],t["after"]
        require(type(d) is int and d in (-1,1) and all(number(x["value"]) and rect(x["rect"]) for x in (a,b)),"invalid native scrollbar")
        require(d*(b["value"]-a["value"])>.1 and rect(t["buttonBefore"]) and rect(t["buttonAfter"])
                and d*(t["buttonBefore"][1]-t["buttonAfter"][1])>0,"scroll did not move target")
        require(t["last"]["role"]=="line" and t["last"]["tab"]==1 and t["key"] in {"protection","jaw","mask"},"wrong scroll target")
    result={"source_commit":commit,"bundle_sha256":digest,"bundle_checked":bundle is not None,
            "legacy_region_diagnostic":legacy,"strict":not legacy and bundle is not None,
            "views":summaries,"touch_moves":touch_moves,"mobile_scrolls":mobile_scrolls}
    if ARCHIVED_PROOF <= data.keys():
        require(not legacy and sha(data["tarvoka-guard-pointer-audit.py"])==manifest["guard_pointer_audit_sha256"],"archived auditor differs")
        proof=json.loads(data["guard-pointer-independent.json"])
        require(proof=={**result,"strict":True,"bundle_checked":True},"archived independent receipt differs")
    return result

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path); p.add_argument("--commit",required=True); p.add_argument("--bundle",type=Path)
    p.add_argument("--legacy-region",action="store_true")
    a=p.parse_args()
    print(json.dumps(audit(a.source,a.commit,a.bundle,a.legacy_region),indent=2))
