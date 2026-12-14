"""Independent visual and save comparison of the actual native safe-HUD trial.

Exact archives only. The adapter APK fixes sampled battle controls, not home.
Do not interpret component-specific evidence as full UI or hardware approval.
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image
import audit_api36_end_turn_outline as end
import audit_api36_unit_card_outline as unit
import audit_api36_home_footer_outline as footer

P="pending_orders/android/"
OLD="57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053"
NEW="7185caa237d03b6a59f839055cf14f36541d832e82690a761d233dda5e9913e2"
BUILD="785d5555ff3c10728e91ce53cd7575057f294ada7aea0abb617c36a65d1c791e"
APK="632e384063f5304bd68291d57816787c1bea7ca5d976efdf0349d072ccd36584"
HEAD="01f90c827d9dbe204e0fccdd55222a4398ad87b5"
CARD_FRAMES=("cancel_a-before","confirm_a-before","confirm_b-before","preview_a-before","preview_b-before",
             "restage_b-before","battle-resumed-pending","battle-preview-a","battle-preview-b","battle-restaged-b")
END_FRAMES=("battle-initial","battle-baseline","battle-preview-a","battle-restaged-a","battle-resumed-pending",
            "battle-committed-a","battle-preview-b","battle-cold","battle-committed-b")


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(b):return hashlib.sha256(b).hexdigest()


def archive(path,pin,count):
    b=Path(path).read_bytes();need(sha(b)==pin,"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(b))
    need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z


def image(b):
    with Image.open(io.BytesIO(b)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong screenshot geometry")
        return im.convert("RGB")


def focus(z,r,name,pid):
    raw=z.read(P+name);need(sha(raw)==r["focus"][name],"Focus digest mismatch")
    f=json.loads(raw);need(f["pid"]==pid,"Focus PID mismatch")
    rows=set(re.findall(r"type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)",f["windows"]))
    need(rows=={("0","1014","2280","1080","true","BOTTOM")},"Navigation rectangle mismatch")
    return f


def audit(old,new,build):
    with archive(old,OLD,277) as a,archive(new,NEW,281) as b,archive(build,BUILD,8) as c:
        r=json.loads(b.read(P+"pending-order-receipt.json"))
        prev=json.loads(a.read(P+"pending-order-receipt.json"))
        replay=json.loads(b.read("pending_orders/archive-replay.json"))
        layout=json.loads(b.read("pending_orders/safe-hud-runtime.json"))
        nav=json.loads(b.read("pending_orders/nav-visible-replay.json"))
        need(b.read("pending_orders/source_commit.txt").decode().strip()==b.read("pending_orders/harness_commit.txt").decode().strip()==c.read("source_commit.txt").decode().strip()==HEAD,"Source mismatch")
        apk=c.read("TARVOKA-playable-emulator-qa.apk")
        need(sha(apk)==r["apk_sha256"]==replay["apk_sha256"]==nav["apk_sha256"]==APK,"APK mismatch")
        need(c.read("apk.sha256").decode().split()==[APK,"TARVOKA-playable-emulator-qa.apk"],"APK receipt mismatch")
        with zipfile.ZipFile(io.BytesIO(apk)) as z:need(z.testzip() is None,"APK CRC mismatch")
        ref=c.read("pending-reference.json")
        need(sha(ref)==r["reference_sha256"]==replay["reference_sha256"] and c.read("pending-reference.sha256").decode().split()==[sha(ref),"pending-reference.json"],"Reference mismatch")
        need(r["status"]==replay["status"]=="PASS" and r["schema"]==7 and r["physical_phone"] is False and r["manual_slot_absent"] is True,"Runtime scope mismatch")
        need(r["taps"]==13 and r["back_events"]==r["edge_callback_count"]==1 and r["cancel_method"]=="SYSTEM_EDGE_SWIPE","Action contract mismatch")
        need(r["states"]==prev["states"]==replay["states"] and r["checkpoints"]==prev["checkpoints"] and len(r["checkpoints"])==15,"Save receipt delta")
        for name,h in {**r["states"],**r["checkpoints"]}.items():
            raw=b.read(P+name+".json");need(raw==a.read(P+name+".json") and sha(raw)==h,"Actual save bytes differ")
        for name,h in r["focus"].items():need(sha(b.read(P+name))==h,"Focus manifest mismatch")
        need(len(r["focus"])==117 and nav["verified_phases"]==42,"Runtime focus/phase count mismatch")
        pid,cold=r["original_pid"],r["cold_pid"]
        need((pid,cold)==("3908","5933") and layout["pids"]==[pid,cold] and layout["status"]=="PASS","Layout/PID mismatch")
        need(len(layout["controls"])==2 and layout["native_layout_receipts"]==2,"Unexpected layout inventory")
        for row in layout["controls"]:
            need(row["surface"]==[0,0,2280,1080] and row["safe"]==[0,0,2280,1014],"Layout geometry mismatch")
            v=row["controls"]["end_turn_button"]
            need(abs(v[0]-1960.5)<.01 and abs(v[1]-895)<.01 and abs(v[2]-2251.5)<.01 and abs(v[3]-988)<.01,"End Turn layout mismatch")
        for name,row in replay["frames"].items():need(sha(b.read(P+name+".png"))==row["sha256"],"Accepted frame digest mismatch")
        def read_frame(n):
            raw=b.read(P+n+".png")
            if n.endswith("-before"):
                action=json.loads(b.read(P+n[:-7]+"-tap.json"));need(action["captures"]["before"]==sha(raw),"Action capture mismatch")
                for phase in ("before","dispatch","after"):focus(b,r,"focus-tap-"+action["name"]+"-"+phase+".json",action["pid"])
            return image(raw)
        action=json.loads(b.read(P+"end_initial-tap.json"))
        need(action["physical"]==[2106,942],"Wrong actual End Turn point")
        first=end.inspect(read_frame("end_initial-before"),1014,action["physical"])
        need(first["visible_outline_bbox"]==[1961,896,2251,988],"Initial End Turn raster changed")
        ends={}
        for n in END_FRAMES:
            row=end.inspect(read_frame(n),1014,[2106,942])
            need(row["visible_outline_bbox"]==first["visible_outline_bbox"] and row["outline_clearance_px"]==26,"End Turn raster moved")
            ends[n]=row["visible_outline_bbox"]
        cards={}
        for n in CARD_FRAMES:
            row=unit.inspect(read_frame(n),1014)
            need(row["visible_outline_bbox"]==[27,852,510,988] and row["outline_clearance_px"]==26,"Selected card raster changed")
            cards[n]=row["visible_outline_bbox"]
        need(b.read(P+"battle-restaged-a.png")==b.read(P+"battle-resumed-pending.png"),"Hot resume raster changed")
        # The adapter did not change home layout. A positive game receipt must
        # not hide the still-clipped menu.
        raw=b.read(P+"launch.png")
        need(raw==a.read(P+"launch.png")==b.read(P+"cold-home.png"),"Unexpected home raster delta")
        try:footer.inspect(image(raw),1014)
        except ValueError as exc:
            need("complete faction-footer outline" in str(exc),"Unexpected home rejection")
        else:raise ValueError("Known clipped home unexpectedly accepted")
        edge=json.loads(b.read(P+"cancel_a-tap.json"))
        need(edge["pid"]==pid and edge["swipe"]==[2240,540,1940,540,450] and edge["physical"] is None,"Edge action mismatch")
        f=focus(b,r,"focus-tap-cancel_a-dispatch.json",pid)
        w=re.findall(r"(?m)^\s*mCurrentFocus=(Window\{[^}]+\})$",f["windows"]);need(len(w)==1,"Edge focus missing")
        log=b.read(P+"final-logcat.txt").decode().splitlines()
        dispatch=[i for i,l in enumerate(log) if "startBackNavigation currentTask=" in l and "currentFocus="+w[0] in l]
        commit=[i for i,l in enumerate(log) if re.fullmatch(r"I/TARVOKA_BACK_BRIDGE\(\s*"+pid+r"\): committed",l)]
        need(len(dispatch)==len(commit)==1 and dispatch[0]<commit[0],"Edge dispatch chronology mismatch")
        return dict(scope="exact native adapter APK sampled battle visuals and actual saves",apk_sha256=APK,
                    source_commit=HEAD,end_turn_gold_frames=ends,unit_card_frames=cards,
                    minimum_sampled_outline_clearance_px=26,save_checkpoints_byte_identical=15,
                    hot_resume_frame_identical=True,actual_system_dispatches=1,committed_callbacks=1,
                    sampled_battle_controls_pass=True,home_footer_pass=False,
                    limitations=["One pending-B frame has disabled blue-grey End Turn border; gold detector not applied to it.",
                                 "Only the sampled controls and archive are assessed; map/hitbox/full UI not certified."],
                    full_ui_certified=False,hardware_certified=False,production_approved=False)


if __name__=="__main__":
    if len(sys.argv)!=4:raise SystemExit("Usage: audit_api36_native_adapter_visual.py OLD.zip NEW.zip BUILD.zip")
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
