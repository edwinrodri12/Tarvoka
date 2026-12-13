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

def read(source, check_inventory=inventory):
    if source.is_dir():
        names={p.name for p in source.iterdir()}
        require(check_inventory(names),"incomplete or unexpected evidence files")
        result={n:(source/n).read_bytes() for n in names}
    else:
        with zipfile.ZipFile(source) as z:
            names=z.namelist()
            require(len(names)==len(set(names)) and check_inventory(names),"incomplete or duplicate ZIP entries")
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

# The optional lower-body report is an independent artifact. Never relax
# the already certified facial evidence inventory or its legacy contract.
BODY_PARTS={"FaccionCinturon","BolsilloPierna_-1","BolsilloPierna_1","Rodillera_-1","Rodillera_1"}
BODY_FILES={f"{w}x{h}_{i}.png" for w,h,_ in VIEWS for i in range(5)}
BODY_FILES|={"report.json","studio-version.json","pointer.log",SCRIPT,SCRIPT.removesuffix(".cjs")+".sha256"}
BODY_ARCHIVE={"guard-lower-body-pointer-independent.json","tarvoka-guard-pointer-audit.py"}

def body_inventory(names):
    names=set(names)
    return (BODY_FILES <= names <= BODY_FILES|BODY_ARCHIVE|{"mobile-scroll.jsonl"}
            and (not names&BODY_ARCHIVE or BODY_ARCHIVE<=names))

def rgba_changed(a,b):
    channels=ImageChops.difference(a,b).split()
    mask=channels[0]
    for channel in channels[1:]:
        mask=ImageChops.lighter(mask,channel)
    return sum(mask.histogram()[1:])

def body_resource_id(value):
    return (isinstance(value,str) and re.fullmatch(r"-?[1-9][0-9]{0,18}",value) is not None
            and -(2**63)<=int(value)<2**63)

def body_parts(parts,active):
    require(isinstance(parts,list) and len(parts)==5,"invalid body part inventory")
    result={}
    for part in parts:
        name=part["name"]
        require(name in BODY_PARTS and name not in result,"unknown or duplicate body part")
        require(part["visible"] is True and part["opaque"] is True and
                type(part["triangles"]) is int and part["triangles"]==(44 if active else 12),
                "invalid live body geometry")
        require(all(body_resource_id(part[k]) for k in ("mesh_id","material_id")),
                "invalid live resource identity")
        result[name]=(part["mesh_id"],part["material_id"])
    if active:
        require(len({x[0] for x in result.values()})==3,"candidate meshes not shared")
    return result

def audit_body(source,commit,bundle=None):
    data=read(source,body_inventory)
    report=json.loads(data["report.json"]); manifest=json.loads(data["studio-version.json"])
    require(re.fullmatch("[0-9a-f]{40}",commit) and report["source_commit"]==manifest["source_commit"]==commit,"source mismatch")
    digest=manifest.get("bundle_sha256")
    body_digest=manifest.get("guard_lower_body_sha256")
    require(all(isinstance(x,str) and re.fullmatch("[0-9a-f]{64}",x) for x in (digest,body_digest)),
            "invalid bundle or body helper provenance")
    require(report.get("bundle_sha256")==digest and report.get("guard_lower_body_sha256")==body_digest,
            "bundle/body receipt mismatch")
    if bundle is not None:
        require(sha(bundle.read_bytes())==digest,"bundle bytes mismatch")
    replay=data[SCRIPT.removesuffix(".cjs")+".sha256"].decode().split()
    require(len(replay)==2 and replay[0]==sha(data[SCRIPT]) and Path(replay[1]).name==SCRIPT and
            manifest.get("guard_pointer_replay_sha256")==replay[0],"replay digest mismatch")
    require(manifest.get("guard_pointer_audit_sha256")==sha(Path(__file__).read_bytes()),"auditor digest mismatch")
    require(b"PASS GUARD LOWER BODY REAL WEBGL POINTER" in data["pointer.log"],"missing runtime PASS")
    rows=report["rows"]
    require(isinstance(rows,list) and len(rows)==2,"wrong device inventory")
    summaries=[]; mobile_scrolls=0; touch_moves=0
    for row,(w,h,mobile) in zip(rows,VIEWS):
        require((row["width"],row["height"])==(w,h) and row["mobile"] is mobile,"wrong device identity")
        region=crop_rect(row["holder"],w,h)
        frames=row["frames"]
        require(isinstance(frames,list) and len(frames)==5,"wrong body frame inventory")
        original=None; candidate=None; images=[]; scrolls=0
        for i,frame in enumerate(frames):
            active=bool(i%2); name=f"{w}x{h}_{i}.png"
            require(frame["active"] is active and frame["file"]==name and
                    (frame["width"],frame["height"])==(w,h),"wrong body frame identity")
            require(integer(frame["changed"]) and integer(frame["scrolls"]),"invalid body frame counters")
            scrolls+=frame["scrolls"]
            receipt=frame["receipt"]
            if i:
                require(isinstance(receipt,dict) and set(receipt)=={"serial","requested","accepted","active","same_actor"}
                        and integer(receipt["serial"],1) and receipt["serial"]==i and
                        receipt["requested"] is active and receipt["active"] is active and
                        receipt["accepted"] is True and receipt["same_actor"] is True,
                        "invalid actual body activation receipt")
            else:
                require(receipt is None and frame["scrolls"]==0,"unexpected initial body activation")
            parts=body_parts(frame["parts"],active)
            if i==0:
                original=parts
            elif active:
                require(all(parts[k][0]!=original[k][0] and parts[k][1]==original[k][1] for k in BODY_PARTS),
                        "candidate changed material or retained original mesh")
                if candidate is None:
                    candidate=parts
                else:
                    require(parts==candidate,"warm candidate resource identity changed")
            else:
                require(parts==original,"original resource identity not restored")
            require(frame["sha256"]==sha(data[name]),"body PNG digest mismatch")
            with Image.open(io.BytesIO(data[name])) as im:
                require(im.format=="PNG" and im.size==(w,h),"invalid decoded body PNG")
                image=im.convert("RGBA")
                colors=image.getcolors(w*h)
                require(colors is not None and len(colors)>=32,"blank body render")
                images.append(image.crop(region))
        deltas=[rgba_changed(images[0],x) for x in images]
        require(deltas[0]==deltas[2]==deltas[4]==0 and deltas[1]>=16 and deltas[3]>=16 and
                rgba_changed(images[1],images[3])==0,"body raster not restored or no visible delta")
        require([f["changed"] for f in frames]==deltas,"reported body raster count differs")
        inputs=row["input"]
        require(isinstance(inputs,list) and all(e["trusted"] is True and e["target"]=="CANVAS" for e in inputs),
                "untrusted or noncanvas body input")
        kind="touchstart" if mobile else "pointerdown"
        require(sum(e["kind"]==kind for e in inputs)>=4,"missing actual body input")
        if mobile:
            mobile_scrolls=scrolls; touch_moves=sum(e["kind"]=="touchmove" for e in inputs)
            require(touch_moves>=mobile_scrolls,"missing mobile body drag events")
        summaries.append({"width":w,"height":h,"changed_pixels":deltas,"exact_return":True,
                          "warm_reuse":True,"activations":4,"scrolls":scrolls})
    traces=[json.loads(line) for line in data.get("mobile-scroll.jsonl",b"").splitlines()]
    require(len(traces)==mobile_scrolls,"body scroll receipt count differs")
    for t in traces:
        d=t["dir"]; a,b=t["before"],t["after"]
        require(type(d) is int and d in (-1,1) and all(number(x["value"]) and rect(x["rect"]) for x in (a,b)),
                "invalid body scrollbar")
        require(d*(b["value"]-a["value"])>.1 and rect(t["buttonBefore"]) and rect(t["buttonAfter"]) and
                d*(t["buttonBefore"][1]-t["buttonAfter"][1])>0,"body scrollbar did not move target")
        require(t["key"]=="lower_body" and t["last"]["role"]=="line" and t["last"]["tab"]==1,"wrong body scroll target")
    result={"source_commit":commit,"bundle_sha256":digest,"guard_lower_body_sha256":body_digest,
            "bundle_checked":bundle is not None,"strict":bundle is not None,"views":summaries,
            "touch_moves":touch_moves,"mobile_scrolls":mobile_scrolls}
    if BODY_ARCHIVE<=data.keys():
        require(sha(data["tarvoka-guard-pointer-audit.py"])==manifest["guard_pointer_audit_sha256"],"archived body auditor differs")
        require(json.loads(data["guard-lower-body-pointer-independent.json"])=={**result,"strict":True,"bundle_checked":True},
                "archived body independent receipt differs")
    return result

HEAD_PARTS={"V2_BordeFrontalCasco":44,"V2_VisorOpacoPBR":44,
            "V2_OrejeraMoldeada_-1":160,"V2_OrejeraMoldeada_1":160,"V2_ReflejoCristalFisico":12}
REFLECTION="V2_ReflejoCristalFisico"
HEAD_KEYS=("guard_head_comparison_sha256","guard_curved_visor_sha256","guard_ear_surface_sha256","guard_lower_body_sha256")
HEAD_FILES=BODY_FILES|{f"{w}x{h}_body_{suffix}.png" for w,h,_ in VIEWS for suffix in ("before","after")}
HEAD_ARCHIVE={"guard-head-pointer-independent.json","tarvoka-guard-pointer-audit.py"}

def head_inventory(names):
    names=set(names)
    return HEAD_FILES<=names<=HEAD_FILES|HEAD_ARCHIVE|{"mobile-scroll.jsonl"} and (not names&HEAD_ARCHIVE or HEAD_ARCHIVE<=names)

def head_parts(parts,active):
    require(isinstance(parts,list) and len(parts)==5,"invalid head part inventory")
    result={}
    for part in parts:
        name=part["name"]
        require(name in HEAD_PARTS and name not in result,"invalid head part identity")
        expected=112 if active and HEAD_PARTS[name]==44 else HEAD_PARTS[name]
        require(type(part["triangles"]) is int and part["triangles"]==expected and part["opaque"] is True
                and part["visible"] is (not active or name!=REFLECTION),"invalid head geometry or reflection")
        require(all(body_resource_id(part[k]) for k in ("mesh_id","material_id")),"invalid head resource identity")
        result[name]=(part["mesh_id"],part["material_id"])
    return result

def activation(receipt,serial,active,head=False):
    keys={"serial","requested","accepted","active","same_actor"}|({"same_viewport","same_camera"} if head else set())
    require(isinstance(receipt,dict) and set(receipt)==keys and type(receipt["serial"]) is int and receipt["serial"]==serial
            and receipt["requested"] is active and receipt["active"] is active
            and all(receipt[k] is True for k in keys-{"serial","requested","active"}),"invalid combined actual activation")

def decoded_frame(data,record,name,w,h,region):
    require(record["file"]==name and (record["width"],record["height"])==(w,h)
            and record["sha256"]==sha(data[name]),"combined frame identity or digest mismatch")
    with Image.open(io.BytesIO(data[name])) as im:
        require(im.format=="PNG" and im.size==(w,h),"invalid combined decoded PNG")
        image=im.convert("RGBA")
        require(len(image.getcolors(w*h))>=32,"blank combined render")
        return image.crop(region)

def audit_head(source,commit,bundle=None):
    data=read(source,head_inventory)
    report=json.loads(data["report.json"]); manifest=json.loads(data["studio-version.json"])
    require(re.fullmatch("[0-9a-f]{40}",commit) and report["source_commit"]==manifest["source_commit"]==commit,"source mismatch")
    digest=manifest.get("bundle_sha256")
    require(isinstance(digest,str) and re.fullmatch("[0-9a-f]{64}",digest) and report.get("bundle_sha256")==digest,"bundle mismatch")
    for key in HEAD_KEYS:
        value=manifest.get(key)
        require(isinstance(value,str) and re.fullmatch("[0-9a-f]{64}",value) and report.get(key)==value,"missing combined helper provenance")
    if bundle is not None:
        require(sha(bundle.read_bytes())==digest,"bundle bytes mismatch")
    replay=data[SCRIPT.removesuffix(".cjs")+".sha256"].decode().split()
    require(len(replay)==2 and replay[0]==sha(data[SCRIPT])==manifest.get("guard_pointer_replay_sha256")
            and Path(replay[1]).name==SCRIPT,"combined replay digest mismatch")
    require(manifest.get("guard_pointer_audit_sha256")==sha(Path(__file__).read_bytes()),"combined audit digest mismatch")
    require(b"PASS GUARD COMBINED HEAD BODY REAL WEBGL POINTER" in data["pointer.log"],"missing combined runtime PASS")
    rows=report["rows"]
    require(isinstance(rows,list) and len(rows)==2,"wrong combined device inventory")
    summaries=[]; mobile_scrolls=0; touch_moves=0
    for row,(w,h,mobile) in zip(rows,VIEWS):
        require((row["width"],row["height"])==(w,h) and row["mobile"] is mobile,"wrong combined device")
        region=crop_rect(row["holder"],w,h)
        body_cam=row["body_camera"]; close_cam=row["close_camera"]
        require(body_cam["available"] is True and body_cam["active"] is False and close_cam["available"] is True and close_cam["active"] is True
                and body_cam["lod"]==close_cam["lod"]==8 and row["restored_camera"]==body_cam
                and all(body_resource_id(body_cam[k]) and body_cam[k]==close_cam[k] for k in ("actor","viewport"))
                and number(body_cam["size"]) and number(close_cam["size"]) and 0<close_cam["size"]<body_cam["size"]*.65
                and all(isinstance(c["transform"],str) and c["transform"] for c in (body_cam,close_cam)),"combined camera identity or restoration")
        original_body=body_parts(row["original_body"],False)
        active_body=body_parts(row["active_body"],True)
        require(body_parts(row["restored_body"],False)==original_body
                and all(original_body[k][0]!=active_body[k][0] and original_body[k][1]==active_body[k][1] for k in BODY_PARTS),"combined body resource restoration")
        activation(row["body_on"]["receipt"],5,True)
        activation(row["body_off"]["receipt"],6,False)
        counters=[row["enter_scrolls"],row["exit_scrolls"],row["body_on"]["scrolls"],row["body_off"]["scrolls"]]
        require(all(integer(x) for x in counters),"invalid combined scroll counters")
        scrolls=sum(counters)
        frames=row["frames"]
        require(isinstance(frames,list) and len(frames)==5,"wrong head frame inventory")
        original=None; candidate=None; images=[]
        for i,frame in enumerate(frames):
            active=bool(i%2)
            require(frame["active"] is active and frame["triangles"]==5668+(124 if active else 0)
                    and frame["meshes"]==(67 if active else 68) and frame["camera"]==close_cam
                    and body_parts(frame["body_parts"],True)==active_body,"combined live geometry or camera changed")
            require(integer(frame["scrolls"]) and integer(frame["changed"]),"invalid head counters")
            scrolls+=frame["scrolls"]
            if i:
                activation(frame["receipt"],i,active,True)
            else:
                require(frame["receipt"] is None and frame["scrolls"]==0,"unexpected initial head activation")
            parts=head_parts(frame["parts"],active)
            if i==0:
                original=parts
            elif active:
                require(all(parts[k][1]==original[k][1] and ((parts[k][0]==original[k][0])==(k==REFLECTION)) for k in HEAD_PARTS),"head material/mesh identity changed incorrectly")
                if candidate is None:
                    candidate=parts
                else:
                    require(parts==candidate,"warm head resource identity changed")
            else:
                require(parts==original,"head original resource not restored")
            images.append(decoded_frame(data,frame,f"{w}x{h}_{i}.png",w,h,region))
        deltas=[rgba_changed(images[0],x) for x in images]
        require(deltas[0]==deltas[2]==deltas[4]==0 and deltas[1]>=64 and deltas[3]>=64
                and rgba_changed(images[1],images[3])==0 and [f["changed"] for f in frames]==deltas,"combined head raster did not restore")
        whole=row["whole_body"]
        require(isinstance(whole,list) and len(whole)==2,"missing whole body restoration")
        a,b=(decoded_frame(data,rec,f"{w}x{h}_body_{suffix}.png",w,h,region) for rec,suffix in zip(whole,("before","after")))
        require(rgba_changed(a,b)==0,"combined whole body raster did not restore")
        inputs=row["input"]
        require(isinstance(inputs,list) and all(e["trusted"] is True and e["target"]=="CANVAS" for e in inputs),"untrusted combined input")
        require(sum(e["kind"]==("touchstart" if mobile else "pointerdown") for e in inputs)>=8,"missing actual combined pointer events")
        if mobile:
            mobile_scrolls=scrolls; touch_moves=sum(e["kind"]=="touchmove" for e in inputs)
            require(touch_moves>=mobile_scrolls,"missing mobile combined scroll")
        summaries.append({"width":w,"height":h,"changed_pixels":deltas,"exact_return":True,"warm_reuse":True,"whole_body_restored":True,"scrolls":scrolls})
    traces=[json.loads(line) for line in data.get("mobile-scroll.jsonl",b"").splitlines()]
    require(len(traces)==mobile_scrolls,"combined scroll inventory mismatch")
    for t in traces:
        d=t["dir"]; a,b=t["before"],t["after"]
        require(type(d) is int and d in (-1,1) and all(number(x["value"]) and rect(x["rect"]) for x in (a,b))
                and d*(b["value"]-a["value"])>.1 and rect(t["buttonBefore"]) and rect(t["buttonAfter"])
                and d*(t["buttonBefore"][1]-t["buttonAfter"][1])>0,"invalid combined scroll direction")
        require(t["key"] in {"lower_body","face_closeup","head_compare","body"} and t["last"]["role"]=="line"
                and t["last"]["tab"]==1,"wrong combined scroll target")
    result={"source_commit":commit,"bundle_sha256":digest,**{k:manifest[k] for k in HEAD_KEYS},
            "bundle_checked":bundle is not None,"strict":bundle is not None,"views":summaries,
            "touch_moves":touch_moves,"mobile_scrolls":mobile_scrolls}
    if HEAD_ARCHIVE<=data.keys():
        require(sha(data["tarvoka-guard-pointer-audit.py"])==manifest["guard_pointer_audit_sha256"]
                and json.loads(data["guard-head-pointer-independent.json"])=={**result,"strict":True,"bundle_checked":True},"archived combined receipt mismatch")
    return result

SHELL_PARTS={"V2_CascoEsferoideCerrado":(100,320),"V3_IdentidadFrenteCascoMapa":(176,176),"CuelloProtegido":(None,264)}
SHELL_KEYS=HEAD_KEYS+("guard_shell_comparison_sha256","guard_helmet_shell_sha256","guard_neck_collar_sha256","guard_trim_sha256")
SHELL_ARCHIVE={"guard-shell-pointer-independent.json","tarvoka-guard-pointer-audit.py"}

def shell_inventory(names):
    names=set(names)
    return HEAD_FILES<=names<=HEAD_FILES|SHELL_ARCHIVE|{"mobile-scroll.jsonl"} and (not names&SHELL_ARCHIVE or SHELL_ARCHIVE<=names)

def shell_parts(parts,active):
    require(isinstance(parts,list) and len(parts)==3,"wrong shell part inventory")
    result={}
    for part in parts:
        name=part["name"]
        require(name in SHELL_PARTS and name not in result,"invalid shell part")
        expected=SHELL_PARTS[name][int(active)]
        n=part["triangles"]
        require(integer(n,1) and (expected is None or n==expected)
                and part["kind"]==("cylinder" if expected is None else "array")
                and part["visible"] is True and part["opaque"] is True,"invalid shell geometry")
        require(all(body_resource_id(part[k]) for k in ("mesh_id","material_id")),"invalid shell resource identity")
        result[name]=(part["mesh_id"],part["material_id"],n)
    return result

def audit_shell(source,commit,bundle=None):
    data=read(source,shell_inventory)
    report=json.loads(data["report.json"]); manifest=json.loads(data["studio-version.json"])
    require(re.fullmatch("[0-9a-f]{40}",commit) and report["source_commit"]==manifest["source_commit"]==commit,"source mismatch")
    digest=manifest.get("bundle_sha256")
    require(isinstance(digest,str) and re.fullmatch("[0-9a-f]{64}",digest) and report.get("bundle_sha256")==digest,"bundle mismatch")
    for key in SHELL_KEYS:
        value=manifest.get(key)
        require(isinstance(value,str) and re.fullmatch("[0-9a-f]{64}",value) and report.get(key)==value,"missing shell helper provenance")
    if bundle is not None:
        require(sha(bundle.read_bytes())==digest,"bundle bytes mismatch")
    replay=data[SCRIPT.removesuffix(".cjs")+".sha256"].decode().split()
    require(len(replay)==2 and replay[0]==sha(data[SCRIPT])==manifest.get("guard_pointer_replay_sha256")
            and Path(replay[1]).name==SCRIPT,"shell replay digest mismatch")
    require(manifest.get("guard_pointer_audit_sha256")==sha(Path(__file__).read_bytes()),"shell audit digest mismatch")
    require(b"PASS GUARD THREE INDEPENDENT COMPARISONS WEBGL POINTER" in data["pointer.log"],"missing shell runtime PASS")
    rows=report["rows"]
    require(isinstance(rows,list) and len(rows)==2,"wrong shell device inventory")
    summaries=[]; mobile_scrolls=0; touch_moves=0
    for row,(w,h,mobile) in zip(rows,VIEWS):
        require((row["width"],row["height"])==(w,h) and row["mobile"] is mobile,"wrong shell device")
        region=crop_rect(row["holder"],w,h)
        body_cam=row["body_camera"]; close_cam=row["close_camera"]
        require(body_cam["available"] is True and body_cam["active"] is False and close_cam["available"] is True and close_cam["active"] is True
                and body_cam["lod"]==close_cam["lod"]==8 and row["restored_camera"]==body_cam
                and all(body_resource_id(body_cam[k]) and body_cam[k]==close_cam[k] for k in ("actor","viewport"))
                and number(body_cam["size"]) and number(close_cam["size"]) and 0<close_cam["size"]<body_cam["size"]*.65
                and all(isinstance(c["transform"],str) and c["transform"] for c in (body_cam,close_cam)),"shell camera identity or restoration")
        original_shell=shell_parts(row["initial_shell"],False)
        original_head=head_parts(row["initial_head"],False)
        original_body=body_parts(row["initial_body"],False)
        active_head=head_parts(row["active_head"],True)
        active_body=body_parts(row["active_body"],True)
        require(shell_parts(row["restored_shell"],False)==original_shell
                and head_parts(row["restored_head"],False)==original_head
                and body_parts(row["restored_body"],False)==original_body,"three original resource sets not restored")
        require(all(active_body[k][0]!=original_body[k][0] and active_body[k][1]==original_body[k][1] for k in BODY_PARTS)
                and all(active_head[k][1]==original_head[k][1] and ((active_head[k][0]==original_head[k][0])==(k==REFLECTION)) for k in HEAD_PARTS),"invalid independent head/body state")
        # The prior body and combined-head suites must already have run on
        # this exact page. Their serials are intentionally not reset.
        for key,serial,active,head in (("body_on",7,True,False),("head_on",5,True,True),
                                       ("head_off",6,False,True),("body_off",8,False,False)):
            activation(row[key]["receipt"],serial,active,head)
        counters=[row["enter_scrolls"],row["exit_scrolls"]]+[row[k]["scrolls"] for k in ("body_on","body_off","head_on","head_off")]
        require(all(integer(x) for x in counters),"invalid shell scroll counters")
        scrolls=sum(counters)
        frames=row["frames"]
        require(isinstance(frames,list) and len(frames)==5,"wrong shell frame inventory")
        candidate=None; images=[]
        delta=220+264-original_shell["CuelloProtegido"][2]
        for i,frame in enumerate(frames):
            active=bool(i%2)
            require(frame["active"] is active and frame["triangles"]==5792+(delta if active else 0)
                    and frame["meshes"]==67 and frame["camera"]==close_cam
                    and head_parts(frame["head_parts"],True)==active_head
                    and body_parts(frame["body_parts"],True)==active_body,"shell changed independent geometry or camera")
            require(integer(frame["scrolls"]) and integer(frame["changed"]),"invalid shell frame counters")
            scrolls+=frame["scrolls"]
            if i:
                activation(frame["receipt"],i,active,True)
            else:
                require(frame["receipt"] is None and frame["scrolls"]==0,"unexpected initial shell activation")
            parts=shell_parts(frame["parts"],active)
            if active:
                require(all(parts[k][0]!=original_shell[k][0] and parts[k][1]==original_shell[k][1] for k in SHELL_PARTS),"shell material or mesh identity changed incorrectly")
                if candidate is None:
                    candidate=parts
                else:
                    require(parts==candidate,"warm shell resource identity changed")
            else:
                require(parts==original_shell,"original shell resource not restored")
            images.append(decoded_frame(data,frame,f"{w}x{h}_{i}.png",w,h,region))
        deltas=[rgba_changed(images[0],x) for x in images]
        require(deltas[0]==deltas[2]==deltas[4]==0 and deltas[1]>=64 and deltas[3]>=64
                and rgba_changed(images[1],images[3])==0 and [f["changed"] for f in frames]==deltas,"shell raster did not restore")
        whole=row["whole_body"]
        require(isinstance(whole,list) and len(whole)==2,"missing full body restoration")
        a,b=(decoded_frame(data,rec,f"{w}x{h}_body_{suffix}.png",w,h,region) for rec,suffix in zip(whole,("before","after")))
        require(rgba_changed(a,b)==0,"all three controls did not restore body raster")
        inputs=row["input"]
        require(isinstance(inputs,list) and all(e["trusted"] is True and e["target"]=="CANVAS" for e in inputs),"untrusted shell input")
        require(sum(e["kind"]==("touchstart" if mobile else "pointerdown") for e in inputs)>=10,"missing actual shell pointer events")
        if mobile:
            mobile_scrolls=scrolls; touch_moves=sum(e["kind"]=="touchmove" for e in inputs)
            require(touch_moves>=mobile_scrolls,"missing mobile shell scroll")
        summaries.append({"width":w,"height":h,"changed_pixels":deltas,"triangle_delta":delta,"original_neck_triangles":original_shell["CuelloProtegido"][2],
                          "exact_return":True,"warm_reuse":True,"whole_body_restored":True,"three_independent_controls":True,"scrolls":scrolls})
    traces=[json.loads(line) for line in data.get("mobile-scroll.jsonl",b"").splitlines()]
    require(len(traces)==mobile_scrolls,"shell scroll inventory mismatch")
    for t in traces:
        d=t["dir"]; a,b=t["before"],t["after"]
        require(type(d) is int and d in (-1,1) and all(number(x["value"]) and rect(x["rect"]) for x in (a,b))
                and d*(b["value"]-a["value"])>.1 and rect(t["buttonBefore"]) and rect(t["buttonAfter"])
                and d*(t["buttonBefore"][1]-t["buttonAfter"][1])>0,"invalid shell scroll direction")
        require(t["key"] in {"lower_body","face_closeup","head_compare","shell_compare","body"} and t["last"]["role"]=="line"
                and t["last"]["tab"]==1,"wrong shell scroll target")
    result={"source_commit":commit,"bundle_sha256":digest,**{k:manifest[k] for k in SHELL_KEYS},
            "bundle_checked":bundle is not None,"strict":bundle is not None,"views":summaries,
            "touch_moves":touch_moves,"mobile_scrolls":mobile_scrolls}
    if SHELL_ARCHIVE<=data.keys():
        require(sha(data["tarvoka-guard-pointer-audit.py"])==manifest["guard_pointer_audit_sha256"]
                and json.loads(data["guard-shell-pointer-independent.json"])=={**result,"strict":True,"bundle_checked":True},"archived shell receipt mismatch")
    return result

MASK_PARTS={"V2_ProteccionBarbilla":44,"V2_Mejilla_-1":80,"V2_Mejilla_1":80}
MASK_KEYS=SHELL_KEYS+("guard_mask_surface_sha256","guard_jaw_sha256","guard_lower_mask_sha256")
MASK_ARCHIVE={"guard-mask-pointer-independent.json","tarvoka-guard-pointer-audit.py"}

def mask_inventory(names):
    names=set(names)
    return HEAD_FILES<=names<=HEAD_FILES|MASK_ARCHIVE|{"mobile-scroll.jsonl"} and (not names&MASK_ARCHIVE or MASK_ARCHIVE<=names)

def mask_parts(parts):
    require(isinstance(parts,list) and len(parts)==3,"invalid mask part inventory")
    result={}
    for part in parts:
        name=part["name"]
        require(name in MASK_PARTS and name not in result,"invalid mask part")
        require(type(part["triangles"]) is int and part["triangles"]==MASK_PARTS[name] and part["visible"] is True and part["opaque"] is True,"invalid mask geometry")
        require(all(body_resource_id(part[k]) for k in ("mesh_id","material_id")),"invalid mask resource identity")
        result[name]=(part["mesh_id"],part["material_id"])
    return result

def face_cache_activation(click,serial,variant):
    r=click["receipt"]
    require(set(r)=={"serial","variant","accepted","same_variant","same_actor","build_delta","hit_delta"}
            and type(r["serial"]) is int and r["serial"]==serial and type(r["variant"]) is int and r["variant"]==variant
            and r["accepted"] is True and r["same_actor"] is True and r["same_variant"] is False
            and type(r["build_delta"]) is int and r["build_delta"]==0 and type(r["hit_delta"]) is int and r["hit_delta"]==1,"invalid mask variant cache activation")

def audit_mask(source,commit,bundle=None):
    data=read(source,mask_inventory)
    report=json.loads(data["report.json"]); manifest=json.loads(data["studio-version.json"])
    require(re.fullmatch("[0-9a-f]{40}",commit) and report["source_commit"]==manifest["source_commit"]==commit,"source mismatch")
    digest=manifest.get("bundle_sha256")
    require(isinstance(digest,str) and re.fullmatch("[0-9a-f]{64}",digest) and report.get("bundle_sha256")==digest,"bundle mismatch")
    for key in MASK_KEYS:
        value=manifest.get(key)
        require(isinstance(value,str) and re.fullmatch("[0-9a-f]{64}",value) and report.get(key)==value,"missing mask helper provenance")
    if bundle is not None:
        require(sha(bundle.read_bytes())==digest,"bundle bytes mismatch")
    replay=data[SCRIPT.removesuffix(".cjs")+".sha256"].decode().split()
    require(len(replay)==2 and replay[0]==sha(data[SCRIPT])==manifest.get("guard_pointer_replay_sha256") and Path(replay[1]).name==SCRIPT,"mask replay digest mismatch")
    require(manifest.get("guard_pointer_audit_sha256")==sha(Path(__file__).read_bytes()),"mask audit digest mismatch")
    require(b"PASS GUARD FOUR INDEPENDENT COMPARISONS WEBGL POINTER" in data["pointer.log"],"missing mask runtime PASS")
    rows=report["rows"]
    require(isinstance(rows,list) and len(rows)==2,"wrong mask device inventory")
    summaries=[]; mobile_scrolls=0; touch_moves=0
    for row,(w,h,mobile) in zip(rows,VIEWS):
        require((row["width"],row["height"])==(w,h) and row["mobile"] is mobile,"wrong mask device")
        region=crop_rect(row["holder"],w,h)
        body_cam=row["body_camera"]; close_cam=row["close_camera"]
        require(body_cam["available"] is True and body_cam["active"] is False and close_cam["available"] is True and close_cam["active"] is True
                and body_cam["lod"]==close_cam["lod"]==8 and row["restored_camera"]==body_cam
                and all(body_resource_id(body_cam[k]) and body_cam[k]==close_cam[k] for k in ("actor","viewport"))
                and number(body_cam["size"]) and number(close_cam["size"]) and 0<close_cam["size"]<body_cam["size"]*.65
                and all(isinstance(c["transform"],str) and c["transform"] for c in (body_cam,close_cam)),"mask camera identity or restoration")
        original_mask=mask_parts(row["initial_mask"])
        original_shell=shell_parts(row["initial_shell"],False)
        original_head=head_parts(row["initial_head"],False)
        original_body=body_parts(row["initial_body"],False)
        active_shell=shell_parts(row["active_shell"],True)
        active_head=head_parts(row["active_head"],True)
        active_body=body_parts(row["active_body"],True)
        require(mask_parts(row["restored_mask"])==original_mask and shell_parts(row["restored_shell"],False)==original_shell
                and head_parts(row["restored_head"],False)==original_head and body_parts(row["restored_body"],False)==original_body,"four original resource sets not restored")
        require(all(active_shell[k][0]!=original_shell[k][0] and active_shell[k][1]==original_shell[k][1] for k in SHELL_PARTS)
                and all(active_body[k][0]!=original_body[k][0] and active_body[k][1]==original_body[k][1] for k in BODY_PARTS)
                and all(active_head[k][1]==original_head[k][1] and ((active_head[k][0]==original_head[k][0])==(k==REFLECTION)) for k in HEAD_PARTS),"invalid independent comparison resources")
        face_cache_activation(row["mask_on"],15,2)
        face_cache_activation(row["mask_off"],16,0)
        controls=(("body_on",9,True,False),("head_on",7,True,True),("shell_on",5,True,True),
                  ("shell_off",6,False,True),("head_off",8,False,True),("body_off",10,False,False))
        for key,serial,active,head in controls:
            activation(row[key]["receipt"],serial,active,head)
        counters=[row["enter_scrolls"],row["exit_scrolls"],row["mask_on"]["scrolls"],row["mask_off"]["scrolls"]]+[row[k]["scrolls"] for k,*_ in controls]
        require(all(integer(x) for x in counters),"invalid mask scroll counters")
        scrolls=sum(counters)
        frames=row["frames"]
        require(isinstance(frames,list) and len(frames)==5,"wrong mask frame inventory")
        candidate=None; images=[]
        total=4848+160+124+220+264-original_shell["CuelloProtegido"][2]
        for i,frame in enumerate(frames):
            active=bool(i%2)
            require(frame["active"] is active and frame["triangles"]==total and frame["meshes"]==67 and frame["camera"]==close_cam
                    and shell_parts(frame["shell_parts"],True)==active_shell and head_parts(frame["head_parts"],True)==active_head
                    and body_parts(frame["body_parts"],True)==active_body,"mask changed independent geometry or camera")
            require(integer(frame["scrolls"]) and integer(frame["changed"]),"invalid mask frame counters")
            scrolls+=frame["scrolls"]
            if i: activation(frame["receipt"],i,active,True)
            else: require(frame["receipt"] is None and frame["scrolls"]==0,"unexpected initial mask activation")
            parts=mask_parts(frame["parts"])
            if active:
                require(all(parts[k][0]!=original_mask[k][0] and parts[k][1]==original_mask[k][1] for k in MASK_PARTS),"mask material or mesh identity changed incorrectly")
                if candidate is None: candidate=parts
                else: require(parts==candidate,"warm mask resource identity changed")
            else: require(parts==original_mask,"original mask resource not restored")
            images.append(decoded_frame(data,frame,f"{w}x{h}_{i}.png",w,h,region))
        deltas=[rgba_changed(images[0],x) for x in images]
        require(deltas[0]==deltas[2]==deltas[4]==0 and deltas[1]>=16 and deltas[3]>=16
                and rgba_changed(images[1],images[3])==0 and [f["changed"] for f in frames]==deltas,"mask raster did not restore")
        whole=row["whole_body"]
        require(isinstance(whole,list) and len(whole)==2,"missing full body restoration")
        a,b=(decoded_frame(data,rec,f"{w}x{h}_body_{suffix}.png",w,h,region) for rec,suffix in zip(whole,("before","after")))
        require(rgba_changed(a,b)==0,"four controls did not restore body raster")
        inputs=row["input"]
        require(isinstance(inputs,list) and all(e["trusted"] is True and e["target"]=="CANVAS" for e in inputs),"untrusted mask input")
        require(sum(e["kind"]==("touchstart" if mobile else "pointerdown") for e in inputs)>=14,"missing actual mask pointer events")
        if mobile:
            mobile_scrolls=scrolls; touch_moves=sum(e["kind"]=="touchmove" for e in inputs)
            require(touch_moves>=mobile_scrolls,"missing mobile mask scroll")
        summaries.append({"width":w,"height":h,"changed_pixels":deltas,"triangle_delta":0,"exact_return":True,"warm_reuse":True,
                          "whole_body_restored":True,"four_independent_controls":True,"scrolls":scrolls})
    traces=[json.loads(line) for line in data.get("mobile-scroll.jsonl",b"").splitlines()]
    require(len(traces)==mobile_scrolls,"mask scroll inventory mismatch")
    for t in traces:
        d=t["dir"]; a,b=t["before"],t["after"]
        require(type(d) is int and d in (-1,1) and all(number(x["value"]) and rect(x["rect"]) for x in (a,b))
                and d*(b["value"]-a["value"])>.1 and rect(t["buttonBefore"]) and rect(t["buttonAfter"])
                and d*(t["buttonBefore"][1]-t["buttonAfter"][1])>0,"invalid mask scroll direction")
        require(t["key"] in {"lower_body","face_closeup","head_compare","shell_compare","mask_surface","mask","protection","body"}
                and t["last"]["role"]=="line" and t["last"]["tab"]==1,"wrong mask scroll target")
    result={"source_commit":commit,"bundle_sha256":digest,**{k:manifest[k] for k in MASK_KEYS},
            "bundle_checked":bundle is not None,"strict":bundle is not None,"views":summaries,"touch_moves":touch_moves,"mobile_scrolls":mobile_scrolls}
    if MASK_ARCHIVE<=data.keys():
        require(sha(data["tarvoka-guard-pointer-audit.py"])==manifest["guard_pointer_audit_sha256"]
                and json.loads(data["guard-mask-pointer-independent.json"])=={**result,"strict":True,"bundle_checked":True},"archived mask receipt mismatch")
    return result

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path); p.add_argument("--commit",required=True); p.add_argument("--bundle",type=Path)
    modes=p.add_mutually_exclusive_group()
    modes.add_argument("--legacy-region",action="store_true")
    modes.add_argument("--lower-body",action="store_true")
    modes.add_argument("--combined-head",action="store_true")
    modes.add_argument("--combined-shell",action="store_true")
    modes.add_argument("--combined-mask",action="store_true")
    a=p.parse_args()
    result=audit_mask(a.source,a.commit,a.bundle) if a.combined_mask else (audit_shell(a.source,a.commit,a.bundle) if a.combined_shell else (audit_head(a.source,a.commit,a.bundle) if a.combined_head else (audit_body(a.source,a.commit,a.bundle) if a.lower_body else audit(a.source,a.commit,a.bundle,a.legacy_region))))
    print(json.dumps(result,indent=2))
