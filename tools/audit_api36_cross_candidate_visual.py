"""Cross-candidate visual evidence. Never pool home and battle passes across APKs."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageChops
import audit_api36_end_turn_outline as end
import audit_api36_unit_card_outline as unit
import audit_api36_home_footer_outline as footer
import audit_api36_safe_content_home_anchor as anchor
import audit_api36_battle_marker_calibration as markers

P="pending_orders/android/"
PINS=(
    ("57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053",277),
    ("1e0d807ec2217356810719ab1c90c7a6da4f5f9288439762f89d08f16b1f92f1",20),
    ("c1d789158083d4f60dc57fb8c3d81000fe475ea4c70a7a226b1ab73224c92c82",18),
    ("4f9aa0bb6700e53c6638bb0fda8c99b0353a2eab081931ab3603e64fb8204d03",303),
    ("e8f080990e6caeffc29e697d27ae1a862914c0a382f0ea6db49b841e01abc2d0",8))
ROOT_APK="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3"
CONSOLIDATED_APK="dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1"
ROOT_HEAD="f6a2745f1fee8a1300eb21067c293535a59fa144"
CONSOLIDATED_HEAD="276513c049cc69fc052e287a032145b5cfaacff4"
ENTRY_HEAD="655c6765106570bbc8433b42ba329f8288c0ab1b"
OLD_APK="e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7"
END_FRAMES=("battle-initial","battle-baseline","battle-preview-a","battle-restaged-a",
            "battle-resumed-pending","battle-committed-a","battle-preview-b","battle-cold","battle-committed-b")
CARD_FRAMES=("cancel_a-before","confirm_a-before","confirm_b-before","preview_a-before","preview_b-before",
             "restage_b-before","battle-resumed-pending","battle-preview-a","battle-preview-b","battle-restaged-b")


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive CRC/inventory mismatch")
    return z


def img(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Screenshot geometry mismatch")
        return im.convert("RGB")


def focus(raw,pid):
    f=json.loads(raw);need(f["pid"]==pid,"Focus PID mismatch")
    windows=f["windows"]
    w=re.findall(r"(?m)^\s*mCurrentFocus=(Window\{[^}]+\})$",windows)
    need(len(w)==1 and "com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp" in w[0],"Wrong focused window")
    rows=set(re.findall(r"type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)",windows))
    need(rows=={("0","1014","2280","1080","true","BOTTOM")},"Wrong visible navigation rectangle")
    return w[0]


def rejected(fn,phrase):
    try:fn()
    except ValueError as exc:
        need(phrase in str(exc),"Unexpected rejection: "+str(exc))
        return str(exc)
    raise ValueError("Unexpected accepted visual gate")


def same_apk_eligible(rows):
    # Eligibility of this *sampled* UI block only, not a release decision.
    # Unknown is never coerced to True and separate APKs cannot share a pass.
    seen=set()
    for row in rows:
        apk=row["apk_sha256"]
        need(re.fullmatch(r"[a-f0-9]{64}",apk) and apk not in seen,"Ambiguous APK matrix")
        seen.add(apk)
    return sorted(row["apk_sha256"] for row in rows
                  if all(row.get(k) is True for k in ("home_footer_pass","battle_controls_pass","gesture_cancel_pass")))


def audit(paths):
    need(len(paths)==5,"Five exact archives required")
    a,b,c,d,e=[archive(p,pin) for p,pin in zip(paths,PINS)]
    try:
        prior=json.loads(a.read(P+"pending-order-receipt.json"))
        root=json.loads(b.read("android/geometry-receipt.json"))
        fail=json.loads(c.read("android/battle-entry-receipt.json"))
        r=json.loads(d.read(P+"pending-order-receipt.json"))
        need(prior["apk_sha256"]==OLD_APK and root["apk_sha256"]==fail["apk_sha256"]==ROOT_APK and r["apk_sha256"]==CONSOLIDATED_APK,"Wrong candidate APK")
        need(b.read("source_commit.txt").decode().strip()==c.read("source_commit.txt").decode().strip()==ROOT_HEAD and c.read("harness-commit.txt").decode().strip()==ENTRY_HEAD,"Wrong root source/harness")
        need(d.read("pending_orders/source_commit.txt").decode().strip()==d.read("pending_orders/harness_commit.txt").decode().strip()==e.read("source_commit.txt").decode().strip()==CONSOLIDATED_HEAD,"Wrong consolidated source/harness")
        apk=e.read("TARVOKA-playable-emulator-qa.apk")
        need(sha(apk)==CONSOLIDATED_APK and e.read("apk.sha256").decode().split()==[CONSOLIDATED_APK,"TARVOKA-playable-emulator-qa.apk"],"Wrong APK bytes")
        with zipfile.ZipFile(io.BytesIO(apk)) as z:need(z.testzip() is None,"APK CRC mismatch")
        need(sha(e.read("pending-reference.json"))==r["reference_sha256"],"Wrong pending reference")
        need(root["game_taps"]==0 and root["gesture_sent"] is False,"Unexpected root tactical input")
        home={}
        for phase in ("initial","resume"):
            raw=b.read("android/"+phase+".png");row=root[phase]
            need(row["pid"]=="3888" and sha(raw)==row["png_sha256"],"Corrected home provenance mismatch")
            w=focus(b.read("android/"+phase+"-focus.json"),"3888")
            need(focus(b.read("android/"+phase+"-focus-after.json"),"3888")==w,"Corrected home window changed")
            foot=footer.inspect(img(raw),1014)
            button=anchor.inspect(img(raw))
            need(foot["visible_outline_bbox"]==[18,900,2262,996] and foot["outline_clearance_px"]==18 and button["center"]==[2107,72],"Corrected home geometry changed")
            home[phase]={"sha256":sha(raw),"footer":foot["visible_outline_bbox"],"margin_px":18,"continue_visual_center":button["center"]}
        need(b.read("android/initial.png")==b.read("android/resume.png"),"Corrected home resume changed")
        # The other run of this very same APK stopped on the Godot splash.
        need(fail["status"]=="FAIL" and fail["error"]=="Home pixels differ from exact corrected reference; no input" and fail["home_actions"]==fail["tactical_actions"]==0 and fail["pid"]=="4242","Startup rejection contract mismatch")
        need(fail["battle_entry_pass"] is False and fail["battle_resume_pass"] is False and not any(n.endswith("home-dispatch.png") for n in c.namelist()),"Unexpected input receipt")
        w=focus(c.read("android/home-focus.json"),"4242")
        need(focus(c.read("android/home-focus-after.json"),"4242")==w,"Failed probe window changed")
        splash=img(c.read("android/home.png"));good=img(b.read("android/initial.png"))
        need(sha(splash.tobytes())=="05df1c87ca27c3456a46ec44e9cc5a763e2bcb97c473d6bafd696cd36ab4eb5f","Startup raster changed")
        need(sha(good.tobytes())=="0a1ff292d1e799f047b11517f88a1d87c7d25b62bf4e955d1d64f96edae8ae91","Home raster changed")
        need(ImageChops.difference(splash.crop((0,1014,2280,1080)),good.crop((0,1014,2280,1080))).getbbox() is None,"System bar differed")
        visible=ImageChops.difference(splash.crop((0,0,2280,1014)),good.crop((0,0,2280,1014)))
        mask=ImageChops.lighter(ImageChops.lighter(visible.getchannel("R"),visible.getchannel("G")),visible.getchannel("B"))
        changed=2280*1014-mask.histogram()[0]
        need(changed==2311918,"Startup visible RGB delta changed")
        log=c.read("android/home-process-log.txt").decode()
        need("I/TARVOKA_SAFE_CONTENT_LAB( 4242): root=0,0,2280,1080 insets=0,0,0,66 padding=0,0,0,66 children=1" in log,"Missing final padding")
        need("active_size=2280x1014, requested_size=2280x1014 buffer{size=2280x1080 transform=0}" in log,"Missing resize buffer diagnostic")
        rejected(lambda:anchor.inspect(splash),"complete continue outline")
        rejected(lambda:footer.inspect(splash,1014),"complete faction-footer outline")
        # Consolidated candidate is a separate APK with successful actual tactics.
        replay=json.loads(d.read("pending_orders/archive-replay.json"))
        phases=json.loads(d.read("pending_orders/safe-hud-phase-replay.json"))
        nav=json.loads(d.read("pending_orders/nav-visible-replay.json"))
        need(r["status"]==replay["status"]=="PASS" and r["original_pid"]=="4152" and r["cold_pid"]=="5979" and r["edge_callback_count"]==r["back_events"]==1 and r["taps"]==13,"Wrong consolidated runtime receipt")
        need(len(r["focus"])==119 and len(r["checkpoints"])==15 and phases["phases"]==18 and nav["verified_phases"]==42,"Wrong sample inventory")
        need(r["states"]==prior["states"] and r["checkpoints"]==prior["checkpoints"],"Saved state receipt changed")
        for n,h in {**r["states"],**r["checkpoints"]}.items():
            raw=d.read(P+n+".json");need(sha(raw)==h and raw==a.read(P+n+".json"),"Canonical save bytes changed")
        for n,h in r["focus"].items():need(sha(d.read(P+n))==h,"Focus digest mismatch")
        for n,row in replay["frames"].items():need(sha(d.read(P+n+".png"))==row["sha256"],"Accepted frame digest mismatch")
        for key,row in phases["records"].items():
            need(sha(d.read(P+"safe-action-phases/"+key+".log"))==row["log_sha256"],"Phase log digest mismatch")
            raw=d.read(P+"focus-tap-"+key+".json")
            need(sha(raw)==row["focus_sha256"],"Phase focus digest mismatch")
            focus(raw,row["pid"])
            need(abs(row["minimum_margin_px"]-26)<.01,"Unexpected tactical margin")
        def raster(n):
            raw=d.read(P+n+".png")
            if n.endswith("-before"):
                action=json.loads(d.read(P+n[:-7]+"-tap.json"))
                need(sha(raw)==action["captures"]["before"],"Action capture digest mismatch")
                for ph in ("before","dispatch","after"):
                    fn="focus-tap-"+action["name"]+"-"+ph+".json"
                    f=d.read(P+fn);need(sha(f)==r["focus"][fn],"Action focus digest mismatch");focus(f,action["pid"])
            return img(raw)
        ends={};cards={}
        for n in END_FRAMES:
            v=end.inspect(raster(n),1014,[2106,942]);need(v["visible_outline_bbox"]==[1961,896,2251,988] and v["outline_clearance_px"]==26,"End Turn contour moved")
            ends[n]=v["visible_outline_bbox"]
        for n in CARD_FRAMES:
            v=unit.inspect(raster(n),1014);need(v["visible_outline_bbox"]==[27,852,510,988] and v["outline_clearance_px"]==26,"Unit card contour moved")
            cards[n]=v["visible_outline_bbox"]
        need(d.read(P+"battle-restaged-a.png")==d.read(P+"battle-resumed-pending.png"),"Hot resume raster changed")
        # Actual marker positions are unchanged on this full-Surface candidate.
        calibration=markers.calibrate(markers.decode(a.read(P+"battle-initial.png")),markers.decode(d.read(P+"battle-initial.png")),1014)
        need(calibration["scale"]==1 and calibration["offset"]==[0.0,0.0] and calibration["max_residual_px"]==0,"Unexpected marker projection")
        raw=d.read(P+"launch.png")
        need(raw==d.read(P+"cold-home.png")==a.read(P+"launch.png"),"Unexpected consolidated menu change")
        rejection=rejected(lambda:footer.inspect(img(raw),1014),"complete faction-footer outline")
        # Explicitly keep results keyed by APK. A passing menu from root-padding
        # must never complete the HUD candidate's missing visual gate.
        rows=[{"apk_sha256":OLD_APK,"home_footer_pass":False,"battle_controls_pass":False,"gesture_cancel_pass":True},
              {"apk_sha256":ROOT_APK,"home_footer_pass":True,"battle_controls_pass":None,"gesture_cancel_pass":None},
              {"apk_sha256":CONSOLIDATED_APK,"home_footer_pass":False,"battle_controls_pass":True,"gesture_cancel_pass":True}]
        need(same_apk_eligible(rows)==[],"Cross-APK evidence was pooled")
        return {"scope":"exact archived candidate visual matrix, no release approval","candidates":rows,"sampled_same_apk_ui_eligible":[],
                "root_home":home,"root_startup_rejection":{"pid":"4242","home_actions":0,"visible_changed_pixels":changed,
                    "navigation_pixels_identical":True,"resize_buffer_rejection_observed":True,"permanent_startup_stall_proven":False},
                "consolidated":{"end_turn_frames":ends,"unit_card_frames":cards,"minimum_visual_clearance_px":26,
                    "tactical_geometry_phases":18,"focus_samples":119,"checkpoints_byte_identical":15,"bar_phases":42,
                    "marker_calibration":calibration,"home_footer_rejection":rejection,"hot_resume_frame_identical":True},
                "full_ui_certified":False,"hardware_certified":False,"production_approved":False}
    finally:
        for z in (a,b,c,d,e):z.close()


if __name__=="__main__":
    print(json.dumps(audit(sys.argv[1:]),indent=2))
