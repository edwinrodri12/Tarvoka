"""Replay the exact original pending-order contract on the measured root-padding APK.

The only changed input is the measured visual coordinate reference. Every
dispatch must match the archived phase's map raster at the measured scale,
actual safe bars, and the current PID. No game source, APK or state writes.
"""
import hashlib
import io
import json
import sys
import zipfile
from pathlib import Path
import cv2
import numpy as np
from PIL import Image
import android_pending_order_trial as trial
import android_pending_back_action as back
import android_nav_visible_guard as nav
from android_safe_content_battle_entry import home_anchor

APK="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3"
REF="a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6"
OLD_ZIP="57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053"
CAL_ZIP="78a255ee3d949cdce52e7835c09b6885b11e72223fffdbb6726bdffb84790c4d"
P="pending_orders/android/"
FIT=np.array([[.93990146,0,68.51234],[0,.93990146,-.54679]],dtype=np.float64)
HOME=[2107,72]
END=[2116,942]
POINTS={"home":HOME,"home_cold":HOME,"end_initial":END,
        "select_a":[937,254],"select_b":[633,405],"select_b_cold":[633,405],
        "preview_a":[1039,304],"restage_a":[1039,304],"confirm_a":[1039,304],
        "preview_b":[734,456],"restage_b":[734,456],"confirm_b":[734,456],
        "unselected_b_dest":[734,456]}


def sha(raw):return hashlib.sha256(raw).hexdigest()


def require(ok,message):
    if not ok:raise ValueError(message)


def checked(path,pin):
    require(sha(Path(path).read_bytes())==pin,"Archive SHA mismatch")
    z=zipfile.ZipFile(path)
    require(z.testzip() is None and len(z.namelist())==len(set(z.namelist())),"Archive CRC/inventory mismatch")
    return z


def rgb(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=="PNG" and im.size==(2280,1080),"Wrong physical frame")
        return np.array(im.convert("RGB"))


def transform(old):
    return cv2.warpAffine(old,FIT,(2280,1080),flags=cv2.INTER_LINEAR)


def score(actual,expected,rect):
    l,t,r,b=rect
    a,b=actual[t:b,l:r],expected[t:b,l:r]
    require(a.shape==b.shape and a.size>0,"Invalid raster comparison")
    diff=np.abs(a.astype(np.int16)-b.astype(np.int16))
    return {"mean_absolute":float(diff.mean()),
            "fraction_over_25":float(np.mean(diff.max(axis=2)>25)),
            "correlation":float(cv2.matchTemplate(a,b,cv2.TM_CCOEFF_NORMED)[0,0])}


def map_guard(raw,oldraw,point):
    actual=rgb(raw);expected=transform(rgb(oldraw))
    # Ignore top HUD, sidebar and footer: check the interior map and the
    # projected target tile separately. The old phase image already encodes
    # the expected selection/pending state for that action.
    broad=score(actual,expected,(400,200,1900,820))
    require(broad["mean_absolute"]<=4.0 and broad["fraction_over_25"]<=.05 and broad["correlation"]>=.95,
            "Map phase/camera differs from measured historical projection")
    x,y=point
    local=score(actual,expected,(x-30,y-30,x+30,y+30))
    require(local["mean_absolute"]<=12.0 and local["fraction_over_25"]<=.18 and local["correlation"]>=.85,
            "Target tile/marker differs from measured historical projection")
    return {"map":broad,"target":local}


def scaled_card(raw,card_detector):
    """Preserve original detector; add a strict complete connected border
    for this measured downscaled raster (one qualifying bottom row)."""
    with Image.open(io.BytesIO(raw)) as im:
        try:
            return card_detector.inspect(im,1014)
        except ValueError as exc:
            require("Missing or ambiguous complete unit-card outline" in str(exc),
                    "Original unit-card rejection: "+str(exc))
    im=rgb(raw)[600:1080,:750].astype(np.int16)
    r,g,b=im.transpose(2,0,1)
    mask=((r>=220)&(g>=140)&(g<=235)&(b<=150)&(r-g>=10)&(g-b>=60)).astype(np.uint8)
    _,labels,stats,_=cv2.connectedComponentsWithStats(mask)
    candidates=[(i,tuple(map(int,row))) for i,row in enumerate(stats)
                if i and 320<=row[2]<=650 and 85<=row[3]<=210 and row[4]>=800]
    require(len(candidates)==1,"Missing or ambiguous connected unit-card border")
    i,(x,y,w,h,area)=candidates[0]
    bbox=[x,y+600,x+w,y+h+600]
    require(all(abs(v-e)<=2 for v,e in zip(bbox,[26,858,479,985])),
            "Scaled card differs from measured complete outline")
    m=labels[y:y+h,x:x+w]==i
    sides={"top":float(m[:8,14:-14].any(axis=0).mean()),
           "bottom":float(m[-8:,14:-14].any(axis=0).mean()),
           "left":float(m[14:-14,:8].any(axis=1).mean()),
           "right":float(m[14:-14,-8:].any(axis=1).mean())}
    require(min(sides.values())>=.98 and 1014-bbox[3]>=8,
            "Scaled card lacks complete sides or navigation clearance")
    return {"scope":"measured_scaled_unit_card_connected_outline_only",
            "visible_outline_bbox":bbox,"side_coverage":sides,
            "outline_clearance_px":1014-bbox[3],"gold_pixels":area,
            "hitbox_certified":False,"full_ui_certified":False,"hardware_certified":False}


def guard_frame(name,raw,oldraw,point,end_detector,card_detector):
    if name in ("home","home_cold"):
        require(point==HOME,"Wrong home point")
        return {"home":home_anchor(raw,1014,point)}
    if name=="end_initial":
        require(point==END,"Wrong measured End Turn point")
        with Image.open(io.BytesIO(raw)) as im:
            outline=end_detector.inspect(im,1014,point)
        require(outline["visible_outline_bbox"]==[1980,899,2253,985],"End Turn extent differs from measured candidate")
        return dict(map_guard(raw,oldraw,POINTS["select_a"]),end_turn=outline)
    if name=="cancel_a":
        card=scaled_card(raw,card_detector)
        # Swipe does not use a game point. The pending-A tile and complete
        # selected card must still match the original phase before dispatch.
        return dict(map_guard(raw,oldraw,POINTS["preview_a"]),unit_card=card)
    require(point==POINTS[name],"Wrong calibrated action point")
    result=map_guard(raw,oldraw,point)
    if name in ("confirm_a","confirm_b","preview_a","preview_b","restage_a","restage_b"):
        result["unit_card"]=scaled_card(raw,card_detector)
    return result


def calibrated_reference(original,calibration,out):
    raw=original.read_bytes();require(sha(raw)==REF,"Wrong original pending reference")
    original_ref=trial.load_reference(original)
    with checked(calibration,CAL_ZIP) as z:
        r=json.loads(z.read("android/battle-entry-receipt.json"))
        require(r["apk_sha256"]==APK and r["battle_entry_pass"] is True and r["battle_resume_pass"] is True and r["tactical_actions"]==0,
                "Missing actual calibration receipt")
        require(r["battle_initial"]["png_sha256"]==sha(z.read("android/battle-calibration.png"))=="cf6475cd676e2f77d58f93d06404db3523fcdea0ab999852ae7bc896f3255268",
                "Wrong calibration frame")
    ref=json.loads(raw)
    for name,(x,y) in POINTS.items():ref["points"][name]=[x/2280,y/1080]
    require({k:v for k,v in ref.items() if k!="points"}=={k:v for k,v in original_ref.items() if k!="points"},"Reference state changed")
    out.write_text(json.dumps(ref,indent=2)+"\n")
    trial.load_reference(out)
    return {"original_sha256":sha(raw),"calibrated_sha256":sha(out.read_bytes()),"points":POINTS,"fit":FIT.tolist(),"states_unchanged":True}


def run(apk,original,history,calibration,out):
    require(sha(apk.read_bytes())==APK,"Wrong exact root-padding APK")
    out.mkdir(parents=True,exist_ok=False)
    root=out/"android";pre=out/"predispatch";pre.mkdir()
    ref=out/"calibrated-reference.json"
    (out/"calibration.json").write_text(json.dumps(calibrated_reference(original,calibration,ref),indent=2)+"\n")
    # Import the exact existing read-only visual detectors from the pinned
    # auditor checkout supplied by workflow. Do not alter legacy fixtures.
    import audit_api36_end_turn_outline as end
    import audit_api36_unit_card_outline as unit
    originals=back.dispatch
    with checked(history,OLD_ZIP) as z:
        def dispatch(action,adb,pid):
            name=action["name"];expected=action["pid"]
            require(name in trial.POINTS and pid()==expected,"Unexpected dispatch identity")
            # Persist raw evidence even when visual preflight refuses input.
            f=trial.qa.focus(expected,pre/(name+"-focus.json"))
            back.require_foreground(f,trial.qa.PKG+"/com.godot.game.GodotApp")
            nav.check(f["windows"],action)
            raw=adb("exec-out","screencap","-p")
            (pre/(name+".png")).write_bytes(raw)
            point=action["physical"]
            visual=guard_frame(name,raw,z.read(P+name+"-before.png"),point,end,unit)
            after=trial.qa.focus(expected,pre/(name+"-focus-after.json"))
            back.require_foreground(after,trial.qa.PKG+"/com.godot.game.GodotApp")
            require(nav.check(after["windows"],action)==nav.check(f["windows"],action),"Pre-dispatch bars changed")
            receipt={"name":name,"pid":expected,"physical":point,"png_sha256":sha(raw),"visual":visual,
                     "focus_sha256":sha((pre/(name+"-focus.json")).read_bytes()),
                     "focus_after_sha256":sha((pre/(name+"-focus-after.json")).read_bytes())}
            (pre/(name+".json")).write_text(json.dumps(receipt,indent=2)+"\n")
            originals(action,adb,pid)
        try:
            back.dispatch=dispatch
            trial.run(apk,ref,root,cancel_with_back=True,edge=True,expected_sdk="36")
        finally:back.dispatch=originals


if __name__=="__main__":
    if len(sys.argv)!=6:raise SystemExit("Usage: android_root_padding_tactical.py APK ORIGINAL_REF HISTORY.zip CALIBRATION.zip OUTPUT")
    run(*map(Path,sys.argv[1:]))
