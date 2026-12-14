"""Calibrate actual battle captures from exact root-padding entry trial.
Does not authorize input or certify battle state, gesture, hardware or full UI.
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
import numpy as np
from PIL import Image
import audit_api36_battle_marker_calibration as marker
import audit_api36_end_turn_outline as end

PIN="78a255ee3d949cdce52e7835c09b6885b11e72223fffdbb6726bdffb84790c4d"
APK="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3"
HEAD="f6a2745f1fee8a1300eb21067c293535a59fa144"
HARNESS="5ba0b4fab73526f6ff5b3bc3c8170b90fb680f10"
HOME="b4e3676b24d15214acce4c7cb14e7b355f01b5b719fb7fa455bae2c815913539"
FRAMES={"battle-calibration":"cf6475cd676e2f77d58f93d06404db3523fcdea0ab999852ae7bc896f3255268",
        "battle-resumed-calibration":"9fffeb74d18ba28f2156b2f61eb96cc52d4fb50ac92a9679abfb5351b0dcafc1"}
P="android/"


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(b):return hashlib.sha256(b).hexdigest()


def audit(old,runtime):
    ref=marker.reference(old)
    raw=Path(runtime).read_bytes();need(sha(raw)==PIN,"Archive SHA mismatch")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist()))==74 and z.testzip() is None,"Archive inventory/CRC mismatch")
        def load(n):return json.loads(z.read(P+n+".json"))
        r=load("battle-entry-receipt")
        need(z.read("source_commit.txt").decode().strip()==HEAD and z.read("harness-commit.txt").decode().strip()==HARNESS,"Source mismatch")
        need(z.read("apk.sha256").decode().split()==[APK,"TARVOKA-playable-emulator-qa.apk"],"APK receipt mismatch")
        need(r["apk_sha256"]==APK and r["schema"]==1 and r["status"]=="PASS","Trial mismatch")
        need(r["battle_entry_pass"] and r["battle_resume_pass"] and r["home_actions"]==1 and r["tactical_actions"]==0,"Unexpected action scope")
        need(r["pid"]=="4015" and not r["initial_autosave_verified"] and r["pre_entry_saves"]==r["entry_saves"]==r["resume_saves"]=={},"Save scope mismatch")
        for k in ("gesture_certified","tactical_input_certified","full_ui_certified","hardware_certified","production_approved"):
            need(r[k] is False,"Unexpected certification")
        trace=load("home-readiness-trace")
        need([row["status"] for row in trace]==["REJECT","READY","READY"],"Unexpected readiness sequence")
        for row in trace:
            need(row["pid"]==r["pid"] and sha(z.read(P+row["name"]+".png"))==row["png_sha256"],"Readiness hash mismatch")
        need(sha(z.read(P+"home.png"))==sha(z.read(P+"home-dispatch.png"))==HOME==r["home"]["png_sha256"],"Home receipt mismatch")
        result={}
        arrays=[]
        for n,h in FRAMES.items():
            raw=z.read(P+n+".png")
            row=r["battle_initial" if n=="battle-calibration" else "battle_resumed"]
            need(sha(raw)==h==row["png_sha256"] and row["pid"]==r["pid"],"Battle frame identity mismatch")
            need(row["geometry"]==r["home"]["geometry"] and row["bars"]==r["home"]["bars"],"Live geometry changed")
            for suffix in ("-focus","-focus-after"):
                f=load(n+suffix);need(f["pid"]==r["pid"],"Focus PID mismatch")
                need(re.findall(r"(?m)^\s*mCurrentFocus=(.*)$",f["windows"]) and "playableqa/com.godot.game.GodotApp" in f["windows"],"Focus identity missing")
                rows=set(re.findall(r"type=navigationBars\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)",f["windows"]))
                need(rows=={("0","1014","2280","1080","true","BOTTOM")},"Navigation geometry mismatch")
            frame=marker.decode(raw);arrays.append(frame)
            c=marker.calibrate(ref,frame,1014)
            need(abs(c["scale"]-.93990146)<1e-7 and c["max_residual_px"]<.21,"Actual marker geometry mismatch")
            im=Image.open(io.BytesIO(raw));outline=end.outline(im)
            l,t,rr,b=outline["visible_outline_bbox"];point=[(l+rr)//2,(t+b)//2]
            e=end.inspect(im,1014,point)
            need(e["visible_outline_bbox"]==[1980,899,2253,985] and e["outline_clearance_px"]==29,"End Turn visual outline mismatch")
            result[n]=dict(frame_sha256=h,marker_calibration=c,end_turn=e,proposed_end_turn_visual_center=point)
        need(result["battle-calibration"]["marker_calibration"]==result["battle-resumed-calibration"]["marker_calibration"],"Marker calibration changed on resume")
        changed=int(np.count_nonzero(np.any(arrays[0]!=arrays[1],axis=2)))
        need(changed==4,"Unexpected resume RGB delta")
        return dict(scope="actual root-padding battle entry and visual calibration only",apk_sha256=APK,pid=r["pid"],
                    home_actions=1,tactical_actions=0,frames=result,resume_changed_rgb_pixels=changed,
                    battle_entry_pass=True,battle_resume_pass=True,initial_autosave_verified=False,
                    hitbox_certified=False,gesture_certified=False,input_authorized=False,hardware_certified=False,production_approved=False)


if __name__=="__main__":
    if len(sys.argv)!=3:raise SystemExit("Usage: audit_api36_safe_entry_calibration.py OLD.zip ENTRY.zip")
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
