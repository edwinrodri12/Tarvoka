"""Independent same-APK manual-save parity and actual command clipping audit."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

P="android/"
PINS=(("c52e388d0538f452ddf61353b38d7c2367abf5f36acb32a3f995ce33197eb1da",207),
      ("30a502c6b74891bab5a0e0cff81998f2a41b6ba5bf27b927e2a237fc5c7b35f3",258),
      ("c2f54229a61c11096df7b9b9d4f0d776570a87d724d2972fbfd80b59b828c689",200),
      ("b5df9a9388a0f0da0ff0af36d7b370af92bc353c8f8849a24f791e02b82f5e17",92),
      ("6a761c620fba7fe41aa50af38d9cee2ffd6b29380d509c54a0bdc44107ce3a2e",8))
APK="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
SOURCE="d1424add7fed7a0fb797458dbc6b39fd85157a3f"
HARNESS="5288aa335d6a1bb0e1080f99b941bb946073e608"
REF="1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5"
SAVES={"first":("first-auto","after_first"),"manual":("first-manual","after_first"),"second":("second-auto","after_second"),"third":("third-auto","after_third")}
CHECKS={"resume-auto":"first","resume-manual":"manual","second-manual":"manual","cold-auto":"second","cold-manual":"manual","third-manual":"manual"}
ACTIONS={"home":[2096,76],"home_relaunch":[2096,76],"end_initial":[2106,942],"end_after_first":[2106,942],"end_relaunch":[2106,942],"menu_after_first":[2216,60],"save":[629,625],"resume":[629,363]}
LEGACY_BOXES=[[21,174,2238,891,12634],[49,259,1161,787,4699],[1228,258,992,789,11355],[1244,866,961,166,4447]]
CLIPPED_BOXES=[[21,174,2238,840,9571],[49,259,1161,755,3435],[1228,258,992,756,8209],[1244,866,961,148,2485]]


def need(ok,msg):
    if not ok:raise ValueError(msg)

def sha(raw):return hashlib.sha256(raw).hexdigest()

def archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z

def obj(z,name):return json.loads(z.read(name))

def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong image geometry")
        return np.asarray(im.convert("RGB"))

def delta(a,b):
    m=np.any(image(a)!=image(b),axis=2);y,x=np.where(m)
    return {"changed_pixels":int(m.sum()),"bbox":[int(x.min()),int(y.min()),int(x.max()+1),int(y.max()+1)] if len(x) else None}

def command_outline(raw):
    a=image(raw).astype(np.int16);r,g,b=a.transpose(2,0,1)
    mask=((b>=150)&(g>=95)&(b-g>=15)&(g-r>=40)).astype(np.uint8)
    _,_,stats,_=cv2.connectedComponentsWithStats(mask)
    boxes=[row.tolist() for row in stats[1:] if row[2]>250 and row[3]>100 and row[4]>500]
    return {"cyan_components_xywh_area":boxes,"cyan_below_navigation_top":int(mask[1014:].sum())}

def focus(raw,pid):
    f=json.loads(raw);need(f["pid"]==pid,"Focus PID mismatch")
    w=re.findall(r"(?m)^\s*mCurrentFocus=(Window\{[^}]+\})$",f["windows"])
    need(len(w)==1 and "com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp" in w[0],"Unexpected focused window")
    for kind,expected in (("statusBars",("0","0","2280","66","false","TOP")),("navigationBars",("0","1014","2280","1080","true","BOTTOM"))):
        rows=set(re.findall(r"type="+kind+r"\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)",f["windows"]))
        need(rows=={expected},"Unexpected actual bar geometry")
    return w[0]

def network(raw):
    n=json.loads(raw)
    need(n["airplane"]=="enabled" and n["wifi"]=="0","Wrong offline settings")
    need(re.findall(r"(?m)^Active default network: (.*)$",n["connectivity"])==["none"],"Unexpected default network")
    need(re.findall(r"(?ms)^Current Networks:\n(.*?)^Status for known UIDs:",n["connectivity"]) and not re.findall(r"(?ms)^Current Networks:\n(.*?)^Status for known UIDs:",n["connectivity"])[0].strip(),"Unexpected network inventory")

def audit(paths):
    need(len(paths)==5,"Five exact archives required")
    a,b,h,f,apk=[archive(p,pin) for p,pin in zip(paths,PINS)]
    try:
        ref=obj(apk,"battle-reference.json")
        need(sha(apk.read("battle-reference.json"))==REF and sha(apk.read("TARVOKA-playable-emulator-qa.apk"))==APK,"Wrong immutable build")
        receipts=[];replays=[];vis=[]
        for z,mode,pids,fc in ((a,"normal",("3858","5393"),77),(b,"offline",("3756","4981"),79)):
            for n in ("source_commit.txt","main-source.sha256","apk.sha256","battle-reference.json","battle-reference.sha256"):
                need(z.read(n)==apk.read(n),"Source/build receipt mismatch")
            need(z.read("source_commit.txt").decode().strip()==SOURCE and z.read("harness_commit.txt").decode().strip()==HARNESS,"Source/harness mismatch")
            r=obj(z,P+"active-battle-receipt.json");q=obj(z,"archive-replay.json");v=obj(z,"visual-replay.json")
            need(r["schema"]==6 and r["status"]==q["status"]=="PASS" and r["apk_sha256"]==q["apk_sha256"]==v["apk_sha256"]==APK and q["reference_sha256"]==REF,"Lifecycle identity mismatch")
            need((r["original_pid"],r["cold_pid"])==pids and len(r["focus"])==fc and r["physical_phone"] is False,"Process/focus mismatch")
            need(all(sha(z.read(P+n))==d for n,d in {**r["focus"],**r["terminal_evidence"]}.items()),"Evidence digest mismatch")
            for k,(filename,state) in SAVES.items():
                raw=z.read(P+filename+".json");need(json.loads(raw)==ref[state] and sha(raw)==r["saves"][k],"Saved state mismatch")
            need(r["saves"]["first"]==r["saves"]["manual"] and len({r["saves"][n] for n in ("first","second","third")})==3,"Manual/automatic slot identity mismatch")
            for n,k in CHECKS.items():
                need(sha(z.read(P+n+".json"))==r["checkpoints"][n]==r["saves"][k],"Checkpoint changed")
            need(len(q["frames"])==10 and all(sha(z.read(P+n+".png"))==row["sha256"] for n,row in q["frames"].items()),"Accepted raster digest mismatch")
            need(v["verified_bar_phases"]==24 and set(v["actions"])==set(ACTIONS),"Visual action inventory mismatch")
            for name,point in ACTIONS.items():
                act=obj(z,P+name+"-tap.json");row=v["actions"][name]
                need(act["physical"]==row["visual"]["physical"]==point and act["pid"]==(pids[1] if name in ("home_relaunch","end_relaunch") else pids[0]),"Wrong action")
                need(sha(z.read(P+name+"-before-tap.png"))==row["visual"]["frame_sha256"],"Dispatch frame digest mismatch")
                raw=z.read("visual-dispatch/"+name+"-focus.json")
                need(sha(raw)==row["dispatch_focus_sha256"],"Dispatch focus hash mismatch")
                w=focus(raw,act["pid"])
                need(all(focus(z.read(P+"focus-tap-"+name+"-"+phase+".json"),act["pid"])==w for phase in ("before","after")),"Window changed during action")
                need(8<=point[0]<=2272 and 8<=point[1]<=1006,"Input under bar")
            net=r["network"];need(net["mode"]==mode and len(net["snapshots"])==(47 if mode=="offline" else 0),"Network receipt mismatch")
            for n,d in net["snapshots"].items():
                raw=z.read(P+"network-"+n+".json");need(sha(raw)==d,"Network hash mismatch");network(raw)
            receipts.append(r);replays.append(q);vis.append(v)
        r,s=receipts;need(r["saves"]==s["saves"] and r["checkpoints"]==s["checkpoints"],"Cross-run save receipts differ")
        for n in set(CHECKS)|{v[0] for v in SAVES.values()}:
            need(a.read(P+n+".json")==b.read(P+n+".json"),"Cross-run save bytes differ")
        frames={}
        for n in replays[0]["frames"]:
            d=delta(a.read(P+n+".png"),b.read(P+n+".png"))
            expected=0 if n in ("launch","cold-home") else 9 if n=="command" else 1
            need(d["changed_pixels"]==expected,"Unexpected accepted raster delta")
            frames[n]=d
        transient={}
        for n in ACTIONS:
            for phase in ("before","after"):
                key=n+"-"+phase+"-tap.png";transient[key]=delta(a.read(P+key),b.read(P+key))
        need({n:transient[n]["changed_pixels"] for n in transient if transient[n]["changed_pixels"]>9}==
             {"end_initial-after-tap.png":59332,"end_after_first-after-tap.png":65969,"end_relaunch-after-tap.png":57649},"Transient action differences changed")
        old=command_outline(h.read(P+"command.png"))
        need(old["cyan_components_xywh_area"]==LEGACY_BOXES and old["cyan_below_navigation_top"]==12854,"Legacy command border geometry changed")
        clipped={}
        for z,name in ((a,"normal"),(b,"offline"),(f,"long_resume_rejected")):
            q=command_outline(z.read(P+"command.png"));need(q["cyan_components_xywh_area"]==CLIPPED_BOXES and q["cyan_below_navigation_top"]==0,"Clipped command contour changed")
            clipped[name]=q
        failure=obj(f,P+"unified-lifecycle-receipt.json")
        need(failure["apk_sha256"]==APK and failure["status"]=="FAIL" and failure["error"]=="Archived control raster differs; no input: save","Wrong prolonged run rejection")
        need(set(failure["actions"])=={"home","end_initial","menu_after_first"} and all(row["completed"] for row in failure["actions"].values()) and failure["cycles"]==[] and failure["checkpoints"]=={} and set(failure["saves"])=={"first-auto"},"Unexpected actions or suspension")
        need(f.read(P+"command.png")==a.read(P+"command.png"),"Rejected command raster differs from passing same-APK command")
        roi=(60,585,1196,665);l,t,rr,bb=roi
        old_pixels=image(h.read(P+"save-before-tap.png"))[t:bb,l:rr]
        new_pixels=image(f.read(P+"save-before.png"))[t:bb,l:rr]
        diff=np.abs(old_pixels.astype(np.int16)-new_pixels.astype(np.int16))
        need(int(np.any(diff!=0,axis=2).sum())==6275 and int((diff.max(axis=2)>25).sum())==0,"Old save reference delta changed")
        need(np.array_equal(new_pixels,image(a.read(P+"save-before-tap.png"))[t:bb,l:rr]),"Same-APK Save ROI not identical")
        return {"scope":"exact paired manual-save lifecycle and observed command clipping","source_commit":SOURCE,"apk_sha256":APK,
                "three_turns_and_manual_slot_pass_both":True,"checkpoints_identical":6,"save_files_identical":4,
                "sampled_offline_boundaries":47,"continuous_network_attestation":False,"focus_samples":[77,79],"bar_phases_each":24,
                "accepted_frame_deltas":frames,"action_frame_deltas":transient,"legacy_command":old,"clipped_command":clipped,
                "prolonged_run_save_not_dispatched":True,"same_apk_command_reference_available":True,
                "obsolete_save_roi_changed_pixels":6275,"obsolete_save_roi_mean_absolute":round(float(diff.mean()),8),
                "command_full_visual_pass":False,"prolonged_recovery_certified":False,"hardware_certified":False,"production_approved":False}
    finally:
        for z in (a,b,h,f,apk):z.close()

if __name__=="__main__":
    print(json.dumps(audit(sys.argv[1:]),indent=2))
