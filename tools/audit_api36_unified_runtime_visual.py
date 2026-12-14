"""Independent sampled same-APK visual closure for the actual unified trial."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image
import audit_api36_home_faction_row as faction
import audit_api36_home_footer_outline as footer
import audit_api36_safe_content_home_anchor as anchor
import audit_api36_end_turn_outline as end
import audit_api36_unit_card_outline as unit
import audit_api36_battle_marker_calibration as markers

P="pending_orders/android/"
APK="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
HEAD="d1424add7fed7a0fb797458dbc6b39fd85157a3f"
WORKFLOW="8835cd9340d5b879279c7b6d68ada1a26855326b"
PINS=(("343b2bdcf5d31c4c7b2200ee583f7958243a2f101e089cf68f90a55ccd0469c3",304),
      ("6a761c620fba7fe41aa50af38d9cee2ffd6b29380d509c54a0bdc44107ce3a2e",8),
      ("57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053",277),
      ("15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42",111))
END_FRAMES=("battle-initial","battle-baseline","battle-preview-a","battle-restaged-a","battle-resumed-pending","battle-committed-a","battle-preview-b","battle-cold","battle-committed-b")
CARD_FRAMES=("cancel_a-before","confirm_a-before","confirm_b-before","preview_a-before","preview_b-before","restage_b-before","battle-resumed-pending","battle-preview-a","battle-preview-b","battle-restaged-b")

def need(ok,msg):
    if not ok:raise ValueError(msg)

def sha(raw):return hashlib.sha256(raw).hexdigest()

def archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z

def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong raster geometry")
        return im.convert("RGB")

def audit(paths):
    need(len(paths)==4,"Four pinned archives required")
    z,b,old,original=[archive(p,pin) for p,pin in zip(paths,PINS)]
    try:
        prefix="pending_orders/"
        load=lambda n:json.loads(z.read(n))
        r=load(P+"pending-order-receipt.json")
        replay=load(prefix+"archive-replay.json")
        nav=load(prefix+"nav-visible-replay.json")
        phases=load(prefix+"safe-hud-phase-replay.json")
        home=load(prefix+"safe-home-visual-replay.json")
        for n in ("source_commit.txt","main-source.sha256","apk.sha256","pending-reference.json","pending-reference.sha256"):
            need(z.read(prefix+n)==b.read(n),"Runtime/build provenance mismatch")
        need(b.read("source_commit.txt").decode().strip()==z.read(prefix+"harness_commit.txt").decode().strip()==HEAD and z.read(prefix+"workflow_commit.txt").decode().strip()==WORKFLOW,"Source/harness identity mismatch")
        need(sha(b.read("TARVOKA-playable-emulator-qa.apk"))==r["apk_sha256"]==replay["apk_sha256"]==nav["apk_sha256"]==home["apk_sha256"]==APK,"APK identity mismatch")
        need(r["reference_sha256"]==sha(b.read("pending-reference.json")),"Reference mismatch")
        need(r["status"]==replay["status"]==phases["status"]=="PASS" and r["original_pid"]=="3785" and r["cold_pid"]=="5955" and r["edge_callback_count"]==1 and r["taps"]==13,"Runtime contract mismatch")
        need(len(r["focus"])==115 and len(r["checkpoints"])==15 and nav["verified_phases"]==42 and phases["phases"]==18,"Wrong sample inventory")
        prior=json.loads(old.read(P+"pending-order-receipt.json"))
        need(r["states"]==prior["states"] and r["checkpoints"]==prior["checkpoints"],"Canonical states changed")
        for n,h in {**r["states"],**r["checkpoints"]}.items():
            need(z.read(P+n+".json")==old.read(P+n+".json") and sha(z.read(P+n+".json"))==h,"Save bytes changed")
        for n,h in r["focus"].items():need(sha(z.read(P+n))==h,"Focus digest mismatch")
        for n,v in replay["frames"].items():need(sha(z.read(P+n+".png"))==v["sha256"],"Accepted frame digest mismatch")
        for key,v in phases["records"].items():
            need(sha(z.read(P+"safe-action-phases/"+key+".log"))==v["log_sha256"] and sha(z.read(P+"focus-tap-"+key+".json"))==v["focus_sha256"],"Geometry phase evidence mismatch")
            need(abs(v["minimum_margin_px"]-26)<.01,"Tactical geometry margin changed")
        reference=faction.decode(original.read(P+"launch.png"))
        need(home["home_actions"]==2 and home["home_frames_checked"]==4,"Wrong home evidence count")
        homes={}
        for action,accepted,pid in (("home","launch","3785"),("home_cold","cold-home","5955")):
            act=load(P+action+"-tap.json")
            need(act["physical"]==[2096,76] and act["pid"]==pid==home["records"][action]["pid"],"Wrong home action identity")
            for label,n in (("before",action+"-before"),("accepted",accepted)):
                raw=z.read(P+n+".png")
                receipt=home["records"][action][label]
                need(sha(raw)==receipt["frame_sha256"],"Home frame hash mismatch")
                if label=="before":need(sha(raw)==act["captures"]["before"],"Home action digest mismatch")
                else:need(sha(raw)==replay["frames"][n]["sha256"],"Home accepted digest mismatch")
                fr=faction.inspect(reference,faction.decode(raw),1014)
                fo=footer.inspect(image(raw),1014);an=anchor.inspect(image(raw))
                need(fr["faction_row_pass"] and len(fr["icons"])==8 and all(i["lower_score"]>=.90 for i in fr["icons"]),"Home faction row not complete")
                need(fo["visible_outline_bbox"]==[20,884,2261,985] and fo["outline_clearance_px"]==29 and an["center"]==act["physical"],"Home outline changed")
                homes[n]={"sha256":sha(raw),"footer_margin_px":29,"emblems":8,"continue_center":an["center"]}
        need(len({v["sha256"] for v in homes.values()})==1,"Home frames differ")
        def raster(n):
            raw=z.read(P+n+".png")
            if n.endswith("-before"):
                act=load(P+n[:-7]+"-tap.json")
                need(sha(raw)==act["captures"]["before"],"Action raster digest mismatch")
            else:need(sha(raw)==replay["frames"][n]["sha256"],"Accepted raster digest mismatch")
            return image(raw)
        ends={};cards={}
        for n in END_FRAMES:
            v=end.inspect(raster(n),1014,[2106,942])
            need(v["visible_outline_bbox"]==[1961,896,2251,988] and v["outline_clearance_px"]==26,"End Turn visual margin changed")
            ends[n]=26
        for n in CARD_FRAMES:
            v=unit.inspect(raster(n),1014)
            need(v["visible_outline_bbox"]==[27,852,510,988] and v["outline_clearance_px"]==26,"Card visual margin changed")
            cards[n]=26
        cal=markers.calibrate(markers.decode(old.read(P+"battle-initial.png")),markers.decode(z.read(P+"battle-initial.png")),1014)
        need(cal["scale"]==1 and cal["offset"]==[0.0,0.0] and cal["max_residual_px"]==0,"Board scale changed")
        need(z.read(P+"battle-restaged-a.png")==z.read(P+"battle-resumed-pending.png"),"Same-PID resume raster changed")
        edge=load(P+"cancel_a-tap.json")
        need(edge["pid"]=="3785" and edge["swipe"]==[2240,540,1940,540,450],"Gesture identity mismatch")
        f=load(P+"focus-tap-cancel_a-dispatch.json")
        w=re.findall(r"(?m)^\s*mCurrentFocus=(Window\{[^}]+\})$",f["windows"]);need(len(w)==1,"Ambiguous gesture focus")
        log=z.read(P+"final-logcat.txt").decode().splitlines()
        dispatch=[i for i,l in enumerate(log) if "startBackNavigation currentTask=" in l and "currentFocus="+w[0] in l]
        commit=[i for i,l in enumerate(log) if re.fullmatch(r"I/TARVOKA_BACK_BRIDGE\(\s*3785\): committed",l)]
        need(len(dispatch)==len(commit)==1 and dispatch[0]<commit[0],"System gesture chronology mismatch")
        return {"scope":"exact unified APK sampled visual and functional closure","source_commit":HEAD,"apk_sha256":APK,
                "home_frames":homes,"end_turn_frames":ends,"unit_card_frames":cards,"board_calibration":cal,
                "save_checkpoints_identical":15,"focus_samples":115,"tactical_geometry_phases":18,"bar_phases":42,
                "same_pid_resume_raster_identical":True,"home_footer_pass":True,"battle_controls_pass":True,"gesture_cancel_pass":True,
                "sampled_same_apk_ui_eligible":True,"predictive_progress_certified":False,"full_ui_certified":False,
                "hardware_certified":False,"production_approved":False}
    finally:
        for q in (z,b,old,original):q.close()

if __name__=="__main__":
    print(json.dumps(audit(sys.argv[1:]),indent=2))
