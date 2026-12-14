"""Compare connected/offline trials of one immutable consolidated APK.

The 68 offline checks are sampled, not continuous attestation. Preserve
transient action-frame differences instead of claiming all pixels match.
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

P="pending_orders/android/"
PINS=(("4f9aa0bb6700e53c6638bb0fda8c99b0353a2eab081931ab3603e64fb8204d03",303),
      ("954aaa16a68e42f52f000140943fad8f4f304abbc9aece0c5252bd2e43815a51",360))
APK="dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1"
SOURCE="276513c049cc69fc052e287a032145b5cfaacff4"
HARNESS="e58a7dcfffaea7fead4602fff287450ae94301b8"
EXPECTED_DELTAS={"end_initial-after.png":([828,201,1452,280],49063),
                 "home-after.png":([30,891,2256,1014],34672)}

def need(ok,message):
    if not ok:raise ValueError(message)

def sha(b):return hashlib.sha256(b).hexdigest()

def archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive CRC/inventory mismatch")
    return z

def obj(z,name):return json.loads(z.read(name))

def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong screenshot geometry")
        return im.convert("RGB")

def delta(a,b):
    d=ImageChops.difference(image(a),image(b))
    mask=ImageChops.lighter(ImageChops.lighter(d.getchannel("R"),d.getchannel("G")),d.getchannel("B"))
    return {"bbox":list(d.getbbox()) if d.getbbox() else None,"changed_pixels":2280*1080-mask.histogram()[0]}

def network_sample(raw):
    n=json.loads(raw)
    need(n["airplane"]=="enabled" and n["wifi"]=="0","Offline settings changed")
    need(re.findall(r"(?m)^Active default network: (.*)$",n["connectivity"])==["none"],"Active default network present or ambiguous")

def audit(connected,offline):
    with archive(connected,PINS[0]) as a,archive(offline,PINS[1]) as b:
        prefix="pending_orders/"
        for name in ("source_commit.txt","main-source.sha256","apk.sha256","pending-reference.json","pending-reference.sha256"):
            need(a.read(prefix+name)==b.read(prefix+name),"Shared build provenance mismatch")
        need(a.read(prefix+"source_commit.txt").decode().strip()==SOURCE and a.read(prefix+"harness_commit.txt").decode().strip()==SOURCE and b.read(prefix+"harness_commit.txt").decode().strip()==HARNESS,"Source/harness mismatch")
        r,s=[obj(z,P+"pending-order-receipt.json") for z in (a,b)]
        for z,v,pids,count in ((a,r,("4152","5979"),119),(b,s,("3715","5376"),111)):
            need(v["status"]=="PASS" and v["schema"]==7 and v["apk_sha256"]==APK and v["edge_callback_count"]==v["back_events"]==1 and v["taps"]==13,"Runtime scope mismatch")
            need((v["original_pid"],v["cold_pid"])==pids and len(v["focus"])==count,"Runtime identity mismatch")
            need(all(sha(z.read(P+n))==h for n,h in v["focus"].items()),"Focus digest mismatch")
            need(all(sha(z.read(P+n))==h for n,h in v["terminal_evidence"].items()),"Terminal digest mismatch")
        need(r["states"]==s["states"] and r["checkpoints"]==s["checkpoints"] and len(s["checkpoints"])==15,"Canonical save receipt mismatch")
        for n,h in {**s["states"],**s["checkpoints"]}.items():
            need(a.read(P+n+".json")==b.read(P+n+".json") and sha(b.read(P+n+".json"))==h,"Save bytes changed")
        snapshots=s["offline_network"]["snapshots"]
        need(s["offline_network"]["mode"]=="offline" and len(snapshots)==68 and "offline_network" not in r,"Offline scope mismatch")
        need({n for n in b.namelist() if n.startswith(P+"offline-network/")}=={P+"offline-network/"+n+".json" for n in snapshots},"Offline inventory mismatch")
        for n,h in snapshots.items():
            raw=b.read(P+"offline-network/"+n+".json");need(sha(raw)==h,"Offline sample digest mismatch");network_sample(raw)
        need(obj(b,prefix+"offline-replay.json")=={"mode":"offline","snapshots":68,"continuous_network_attestation":False},"Offline replay scope mismatch")
        frames=[obj(z,prefix+"archive-replay.json")["frames"] for z in (a,b)]
        need(set(frames[0])==set(frames[1]) and len(frames[0])==12,"Accepted frame inventory mismatch")
        hashes={}
        for n in frames[0]:
            raw=a.read(P+n+".png")
            need(raw==b.read(P+n+".png") and sha(raw)==frames[0][n]["sha256"]==frames[1][n]["sha256"],"Accepted frame differs")
            image(raw);hashes[n]=sha(raw)
        phases=[obj(z,prefix+"safe-hud-phase-replay.json") for z in (a,b)]
        need(all(v["status"]=="PASS" and v["phases"]==18 for v in phases) and set(phases[0]["records"])==set(phases[1]["records"]),"Tactical phase inventory mismatch")
        geometries={}
        for n,x in phases[0]["records"].items():
            y=phases[1]["records"][n]
            for z,row in ((a,x),(b,y)):
                need(sha(z.read(P+"safe-action-phases/"+n+".log"))==row["log_sha256"],"Phase log digest mismatch")
                need(sha(z.read(P+"focus-tap-"+n+".json"))==row["focus_sha256"],"Phase focus digest mismatch")
            px,py=[{k:v for k,v in row.items() if k not in ("pid","log_sha256","focus_sha256")} for row in (x,y)]
            need(px==py and abs(px["minimum_margin_px"]-26)<.01,"Tactical geometry changed")
            geometries[n]=px["minimum_margin_px"]
        need(all(obj(z,prefix+"nav-visible-replay.json")["verified_phases"]==42 for z in (a,b)),"Bar phase count mismatch")
        names=[n for n in a.namelist() if n.startswith(P) and n.endswith("-tap.json")]
        need(len(names)==14 and set(names)=={n for n in b.namelist() if n.startswith(P) and n.endswith("-tap.json")},"Action inventory mismatch")
        identical=[];differences={}
        for n in names:
            x,y=[obj(z,n) for z in (a,b)]
            need(all(x.get(k)==y.get(k) for k in ("name","physical","method","swipe")),"Action coordinates changed")
            for ph in ("before","after"):
                name=x["name"]+"-"+ph+".png"
                ar,br=[z.read(P+name) for z in (a,b)]
                need(sha(ar)==x["captures"][ph] and sha(br)==y["captures"][ph],"Action frame digest mismatch")
                if ar==br:identical.append(name)
                else:
                    d=delta(ar,br)
                    need(name in EXPECTED_DELTAS and (d["bbox"],d["changed_pixels"])==EXPECTED_DELTAS[name],"Unexpected transient action raster delta")
                    differences[name]=d
        need(len(identical)==26 and set(differences)==set(EXPECTED_DELTAS),"Transient frame inventory mismatch")
        # These are the still-clipped home rasters of this APK. Never use the
        # successful offline run to imply the separate unified menu is proven.
        need(hashes["launch"]==hashes["cold-home"]=="6850a8a95b251a75fd0790362629f4f16cf324c8c5b01d139592846e14f3dae8","Known home raster changed")
        return {"scope":"exact connected/offline paired archived run, same APK","source_commit":SOURCE,"apk_sha256":APK,
                "connected_pids":[r["original_pid"],r["cold_pid"]],"offline_pids":[s["original_pid"],s["cold_pid"]],
                "sampled_offline_boundaries":68,"continuous_network_attestation":False,"canonical_save_checkpoints_identical":15,
                "accepted_frame_hashes_identical":hashes,"tactical_geometry_phases_identical":geometries,
                "action_frames_identical":sorted(identical),"transient_action_frame_differences":differences,
                "gesture_cancel_pass_both":True,"home_visual_pass":False,"network_causality_certified":False,
                "full_ui_certified":False,"hardware_certified":False,"production_approved":False}

if __name__=="__main__":
    if len(sys.argv)!=3:raise SystemExit("Usage: audit_api36_consolidated_offline_pair.py CONNECTED.zip OFFLINE.zip")
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
