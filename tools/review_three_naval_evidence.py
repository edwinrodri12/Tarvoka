#!/usr/bin/env python3
"""Audit the exact isolated naval Web package, native/browser and roundtrip
artifacts together. Independent of Godot and browser execution. Not a
certificate of public deployment or source/bytecode equivalence.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
from PIL import Image
from review_m07_v16_package import inventory, compiled_receipts, unique_json

MODELS=("M04FrigateV1","M04StudioControlsV1","M04StudioFrameV1",
        "M02MissileBoatV1","M02BattleActionsV1","M06SubmarineV1","M06BattleActionsV1","M08SurfaceDroneV1",
        "M08StudioControlsV1","M08StudioFrameV1","M07StudioFrameV16",
        "BastionStudioAdapter","CampUnifiedStudioAdapterV1","UnitModels3D")
SIZES={(1280,720),(844,390)}
ROUTE=["m04_frigate","submarine","m08_usv","m04_frigate"]
M06_FRAMES={"idle","move","attack","impact","surface","d2","d3","restored"}
M02_FRAMES={"idle","move","attack","impact","damage2","damage3","sink","restored"}
CASES={
    "m06": (M06_FRAMES,{(1280,720,"m06",False),(844,390,"submarino",True)},
            (("move","idle","move"),("attack","idle","attack"),("impact","attack","impact"),
             ("fire","d2","d3"),("repair","d3","restored")),"fire",10),
    "m02": (M02_FRAMES,{(1280,720,"m02",False),(844,390,"lancha_misilera",True)},
            (("move","idle","move"),("attack","idle","attack"),("impact","idle","impact"),
             ("damage3","damage2","damage3"),("sink","damage3","sink"),("restoration","sink","restored")),"damage3",20)
}
ROUND_FRAMES={"m04-D3","m06-D0","m08-return","m04-D0"}

def require(ok,message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def archive(path,digest):
    require(Path(path).stat().st_size<=128*1024*1024,"archive exceeds audit limit")
    require(sha(Path(path).read_bytes())==digest,"archive hash differs")
    z=ZipFile(path)
    try:
        entries=z.infolist()
        require(len(entries)<=256 and len({x.filename for x in entries})==len(entries),"duplicate or excessive ZIP entries")
        require(sum(x.file_size for x in entries)<=256*1024*1024,"expanded archive exceeds audit limit")
        require(all(not PurePosixPath(x.filename).is_absolute() and ".." not in PurePosixPath(x.filename).parts for x in entries),"unsafe ZIP path")
        require(z.testzip() is None,"ZIP CRC differs")
        return z
    except BaseException:
        z.close()
        raise

def array_json(data):
    def unique(pairs):
        result={}
        for key,value in pairs:
            require(key not in result,"duplicate JSON key")
            result[key]=value
        return result
    result=json.loads(data,object_pairs_hook=unique)
    require(isinstance(result,list),"expected JSON report array")
    return result

def frame(z,name,dimensions=None):
    raw=z.read(name)
    with Image.open(io.BytesIO(raw)) as image:
        require(image.format=="PNG" and image.width*image.height<=4_000_000,"invalid frame dimensions/format")
        im=image.convert("RGBA")
    require(im.getchannel("A").getextrema()==(255,255),"nonopaque frame "+name)
    require(any(lo!=hi for lo,hi in im.convert("RGB").getextrema()),"uniform frame "+name)
    if dimensions:
        require(im.size==dimensions,"wrong frame size "+name)
    return raw,im

def verify(web,evidence,roundtrip,source):
    m=unique_json(web.read("studio-version.json"))
    require(m==unique_json(evidence.read("m08-shared/studio-version.json"))==unique_json(roundtrip.read("studio-version.json")),"manifest mismatch across artifacts")
    require(m["source_commit"]==source and m["status"]=="isolated-preview-not-deployed","unexpected checkout or publication scope")
    require((m["m04_revision"],m["m06_revision"],m["m08_revision"])==("V1.3","1.5.8","V1.5"),"model revision mismatch")
    require(m["m02_revision"]=="1.4.6","M02 revision mismatch")
    pack=web.read("index.pck")
    require(sha(pack)==m["bundle_sha256"],"PCK SHA256 differs")
    entries=inventory(pack)
    compiled=compiled_receipts(pack,entries,MODELS)
    require(len(compiled)==2*len(MODELS),"compiled module coverage differs")
    expected=set()
    matched=0
    for role in ("m04","m08"):
        rows=array_json(evidence.read(role+"-browser/report.json"))
        cases={(x["width"],x["height"],x["stage"]) for x in rows}
        require(len(rows)==4 and cases=={(*d,s) for d in SIZES for s in (0,3)},"incomplete browser matrix "+role)
        for x in rows:
            dims=(x["width"],x["height"])
            name=f'{role}-browser/{role}-{dims[0]}-D{x["stage"]}.png'
            expected.add(name)
            raw,im=frame(evidence,name,dims)
            require(x["source_commit"]==source and x["bundle_sha256"]==m["bundle_sha256"] and not x["errors"],"browser provenance/error "+role)
            require(sha(raw)==x["png_sha256"] and sha(im.convert("RGB").tobytes())==x["rgb_sha256"],"browser frame hash differs "+name)
            if x["stage"]==0:
                require(x["manual"]["passed"] is True,"manual selector proof absent")
            matched+=1
        for width,_ in SIZES:
            for stage in (0,3):
                name=f"{role}-shared/{role}-{width}-D{stage}.png"
                expected.add(name); frame(evidence,name)
    for role,(frames,case_set,pairs,warm_key,warm_min) in CASES.items():
        receipt=unique_json(evidence.read(role+"-browser/receipt.json"))
        require(receipt["manifest"]==m,role+" receipt manifest differs")
        require(len(receipt["reports"])==2 and {(x["width"],x["height"],x["alias"],x["touch"]) for x in receipt["reports"]}==case_set,role+" coverage differs")
        require(all(t["result"] in ("confirmed","scroll") for t in receipt["trace"]),role+" missed or inconsistent input")
        require(any(t["result"]=="scroll" for t in receipt["trace"]),role+" no native scroll")
        for row in receipt["reports"]:
            require(row["render"]["lost"]==0 and row["render"]["contexts"]==1 and row["transfer"]["sha256"]==m["bundle_sha256"] and row["transfer"]["bytes"]==len(pack),role+" actual transfer/context differs")
            require(set(row["frames"])==frames,role+" frame inventory differs")
            rasters={}
            for label,f in row["frames"].items():
                name=f'{role}-browser/{row["alias"]}-{label}.png'
                expected.add(name)
                raw,im=frame(evidence,name,(row["width"],row["height"]))
                x0,y0,x1,y1=f["crop"]
                require(all(type(x) is int for x in f["crop"]) and 0<=x0<x1<=im.width and 0<=y0<y1<=im.height and x1-x0>=80 and y1-y0>=80,"invalid viewport crop")
                cropped=im.crop((x0,y0,x1,y1))
                require(sha(raw)==f["frame"] and sha(cropped.tobytes())==f["viewport"],role+" raster hash differs "+name)
                rasters[label]=(tuple(f["crop"]),cropped.convert("RGB").tobytes())
                matched+=1
            require(set(row["heldPhases"])=={"move","attack","impact"},role+" held-phase coverage differs")
            for action,phase in row["heldPhases"].items():
                h,res,done=(phase[k] for k in ("receipt","resumed","completed"))
                ident=h["playback_id"]
                require(type(ident) is int and ident>0 and h["paused"] is True,role+" invalid held playback")
                require(res["playback_id"]==ident and res["resumes"]==h["resumes"]+1 and res["paused"] is False,role+" resume did not preserve playback")
                require(done["playback_id"]==done["completed_id"]==ident and done["playing"] is False and done["paused"] is False,role+" invalid natural completion")
            require(set(row["pixelProof"])=={key for key,_,_ in pairs},role+" raster comparison coverage differs")
            for key,first,second in pairs:
                c0,a=rasters[first]
                c1,b=rasters[second]
                require(c0==c1 and len(a)==len(b),role+" crop moved")
                changed=warm=0
                for i in range(0,len(a),3):
                    red,green,blue=b[i:i+3]
                    if max(abs(a[i]-red),abs(a[i+1]-green),abs(a[i+2]-blue))>=12:
                        changed+=1
                        if red>130 and red>green+20 and green>blue+10:
                            warm+=1
                require(row["pixelProof"][key]=={"changed_pixels":changed,"warm_changed_pixels":warm},role+" pixel comparison differs "+key)
                require(changed>=35 and (key!=warm_key or warm>=warm_min),role+" actual raster threshold failed "+key)
    require({n for n in evidence.namelist() if n.endswith(".png")}==expected,"unexpected/missing native or browser frames")
    rows=array_json(roundtrip.read("report.json"))
    require(len(rows)==2 and {(r["width"],r["height"]) for r in rows}==SIZES,"roundtrip coverage differs")
    transition_count=0
    expected_round=set()
    for row in rows:
        require(row["source_commit"]==source and row["bundle_sha256"]==m["bundle_sha256"] and row["route"]==ROUTE,"roundtrip identity differs")
        require(len(row["transitions"])==3,"incomplete selector transitions")
        prev=None
        actors=set()
        for i,t in enumerate(row["transitions"]):
            a,b=t["before"],t["after"]
            require(a["role"]==ROUTE[i] and b["role"]==ROUTE[i+1] and a["same_viewport"] and b["same_viewport"] and a["viewport_id"]==b["viewport_id"]==row["viewport"],"selector role or viewport changed")
            require(a["items"]==b["items"] and a["model_id"]!=b["model_id"] and not b["menu_open"],"selector did not replace actor")
            require(prev is None or prev==a["model_id"],"discontinuous actor chain")
            require(b["model_id"] not in actors,"reused actor")
            actors.add(a["model_id"]); actors.add(b["model_id"]); prev=b["model_id"]
            transition_count+=1
        require(row["transitions"][-1]["after"]["model"]["stage"]==0,"unhealthy M04 return")
        require(len(row["captures"])==4 and {f["label"] for f in row["captures"]}==ROUND_FRAMES,"incomplete roundtrip frames")
        require(len({f["rgb"] for f in row["captures"]})==4,"identical transition frames")
        for f in row["captures"]:
            name=f'{row["width"]}-{f["label"]}.png'
            expected_round.add(name)
            raw,im=frame(roundtrip,name,(row["width"],row["height"]))
            require(sha(raw)==f["png"] and sha(im.convert("RGB").tobytes())==f["rgb"],"roundtrip frame hash differs "+name)
            matched+=1
    require({n for n in roundtrip.namelist() if n.endswith(".png")}==expected_round,"unexpected roundtrip frames")
    return {"source_commit":source,"bundle_sha256":m["bundle_sha256"],"pck_resources":len(entries),"compiled_pairs":len(MODELS),"opaque_frames":len(expected)+len(expected_round),"matched_frame_hashes":matched,"selector_transitions":transition_count,"scope":"isolated artifact audit, no public deployment"}

def main():
    p=argparse.ArgumentParser()
    for name in ("web","evidence","roundtrip"):
        p.add_argument("--"+name,required=True)
        p.add_argument("--"+name+"-sha256",required=True)
    p.add_argument("--source",required=True)
    p.add_argument("--out",type=Path,required=True)
    args=p.parse_args()
    with archive(args.web,args.web_sha256) as web, archive(args.evidence,args.evidence_sha256) as evidence, archive(args.roundtrip,args.roundtrip_sha256) as roundtrip:
        result=verify(web,evidence,roundtrip,args.source)
    args.out.write_text(json.dumps(result,indent=2)+"\n")
    print("PASS exact four-naval artifact audit:",json.dumps(result))
if __name__=="__main__":
    main()
