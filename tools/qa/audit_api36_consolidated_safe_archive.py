#!/usr/bin/env python3
"""Independent archive replay of the successful API36 game gesture.
Read only, pinned APK and runtime; no new emulator or product certification.
"""
import argparse
import hashlib
import io
import json
import re
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

from PIL import Image, ImageChops
import android_nav_visible_guard as nav
import android_pending_back_action as back
from audit_android_pending_order import audit
import android_safe_hud_phase_proof as phase_proof
from audit_android_safe_hud_runtime import audit as audit_hud

COMMIT="276513c049cc69fc052e287a032145b5cfaacff4"
APK="TARVOKA-playable-emulator-qa.apk"
APK_SHA="dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1"
PINS={"build":(16794374058,"e8f080990e6caeffc29e697d27ae1a862914c0a382f0ea6db49b841e01abc2d0"),
      "runtime":(16798050292,"4f9aa0bb6700e53c6638bb0fda8c99b0353a2eab081931ab3603e64fb8204d03")}
HARNESS={"tools/qa/android_pending_back_action.py","tools/qa/android_pending_order_trial.py",
         "tools/qa/audit_android_pending_order.py","tools/qa/android_nav_visible_guard.py",
         "tools/qa/android_safe_hud_phase_proof.py","tools/qa/audit_android_safe_hud_runtime.py"}


def require(ok,msg):
    if not ok: raise ValueError(msg)


def sha(raw): return hashlib.sha256(raw).hexdigest()


def read(path): return path.read_text(encoding="utf-8").strip()


def obj(path):
    def pairs(items):
        d={}
        for k,v in items:
            require(k not in d,"Duplicate JSON key")
            d[k]=v
        return d
    return json.loads(path.read_bytes(),object_pairs_hook=pairs)


def safe(name):
    p=PurePosixPath(name)
    require(name and not name.startswith("/") and "\\" not in name and
            not re.match(r"^[A-Za-z]:",name) and
            all(k not in ("",".","..") for k in name.rstrip("/").split("/")) and
            p.as_posix()==name.rstrip("/"),"Unsafe ZIP path")
    return p


def unpack(path,role,target):
    require(path.stat().st_size<160*1024*1024,"Archive too large")
    raw=path.read_bytes()
    require(sha(raw)==PINS[role][1],"Archive SHA mismatch: "+role)
    seen=set()
    count=total=0
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        for entry in z.infolist():
            p=safe(entry.filename)
            require(p.as_posix() not in seen,"Duplicate ZIP member")
            seen.add(p.as_posix())
            require(not stat.S_ISLNK(entry.external_attr>>16) and not entry.flag_bits&1,
                    "Unsupported ZIP member")
            total+=entry.file_size
            require(entry.file_size<=128*1024*1024 and total<=512*1024*1024,
                    "Archive expansion bound")
            dest=target.joinpath(*p.parts)
            if entry.is_dir():
                dest.mkdir(parents=True,exist_ok=True)
            else:
                dest.parent.mkdir(parents=True,exist_ok=True)
                with dest.open("xb") as f:f.write(z.read(entry))
                count+=1
    require(count>0,"Empty archive")
    return count


def source_proof(build,run,checkout):
    for name in ("source_commit.txt","main-source.sha256","apk.sha256",
                 "pending-reference.sha256","pending-reference.json"):
        require((build/name).read_bytes()==(run/name).read_bytes(),"Shared receipt mismatch: "+name)
    require(read(build/"source_commit.txt")==read(run/"harness_commit.txt")==COMMIT,
            "Wrong source or harness commit")
    require(sha((build/APK).read_bytes())==APK_SHA and
            read(build/"apk.sha256").split()==[APK_SHA,APK],"Wrong APK")
    require(read(build/"pending-reference.sha256").split()==
            [sha((build/"pending-reference.json").read_bytes()),"pending-reference.json"],"Wrong reference")
    checked=set()
    for line in read(run/"harness.sha256").splitlines():
        m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
        require(m is not None,"Malformed harness receipt")
        value,path=m.groups()
        require(path in HARNESS and path not in checked,"Wrong harness inventory")
        original=subprocess.check_output(["git","show",COMMIT+":"+path],cwd=checkout)
        require(sha(original)==sha((checkout/path).read_bytes())==value,"Harness hash mismatch")
        checked.add(path)
    require(checked==HARNESS,"Missing harness files")
    entries=set()
    for line in read(build/"main-source.sha256").splitlines():
        m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
        require(m is not None,"Malformed source receipt")
        value,path=m.groups()
        safe(path)
        require(path not in entries,"Duplicate source path")
        require(sha(subprocess.check_output(["git","show",COMMIT+":"+path],cwd=checkout))==value,
                "Source digest mismatch: "+path)
        entries.add(path)
    require(len(entries)==103,"Wrong exact declared source inventory")
    return len(entries)


def margins(root,report):
    result={}
    for name,phases in report["actions"].items():
        a=obj(root/(name+"-tap.json"))
        coords=([a["swipe"][:2],a["swipe"][2:4]] if a.get("method")=="SYSTEM_EDGE_SWIPE"
                else [a["physical"]])
        require(name in nav.POINTS,"Unexpected action")
        rows={}
        for phase,data in phases.items():
            bar=data["bars"]["navigationBars"]["rect"]
            rows[phase]=min(bar[1]-y for x,y in coords)
            require(rows[phase]>=nav.MARGIN,"Action margin insufficient")
        result[name]=rows
    require(set(result)==set(nav.POINTS),"Incomplete action margins")
    return {"minimum_distance_to_navigation_bar_px":min(v for x in result.values() for v in x.values()),
            "per_action_phase_px":result,"control_rectangles_certified":False}


def raster(path):
    with Image.open(path) as image:
        require(image.format=="PNG" and image.size==(2280,1080),"Invalid raster")
        image.load()
        return image.convert("RGB")


def pixel_change(before,after,top):
    a,b=raster(before),raster(after)
    require(0<top<=1080,"Invalid visible viewport")
    d=ImageChops.difference(a.crop((0,0,2280,top)),b.crop((0,0,2280,top)))
    # Count actual decoded changes within the game region; a system-only change
    # or different PNG encoding does not satisfy this additional diagnostic.
    mask=d.getchannel("R").point(lambda v:255 if v else 0)
    for c in ("G","B"):
        mask=ImageChops.lighter(mask,d.getchannel(c).point(lambda v:255 if v else 0))
    changed=mask.histogram()[255]
    return {"changed_pixels":changed,"compared_pixels":2280*top,
            "changed_fraction":changed/(2280*top),"bounding_box":d.getbbox()}


def system_terminal(root):
    sample=obj(root/"focus-tap-cancel_a-dispatch.json")
    window=re.findall(r"(?m)^\s*mCurrentFocus=(.*)$",sample["windows"])
    require(len(window)==1,"Ambiguous gesture window")
    lines=[l for l in read(root/"final-logcat.txt").splitlines()
           if re.search(r"^[VDIWEAF]/CoreBackPreview\s*\(\s*\d+\):",l)]
    registrations=[l for l in lines if window[0]+": Setting back callback " in l]
    dispatch=[l for l in lines if "startBackNavigation " in l and "currentFocus="+window[0] in l]
    return {"matching_window_registrations":len(registrations),"matching_window_dispatches":len(dispatch),
            "separate_preswipe_system_log_available":False,"causal_attribution_certified":False}


def terminal_history(root,phases):
    final=read(root/"final-logcat.txt").splitlines()
    by_pid={}
    for line in final:
        m=phase_proof.NATIVE.fullmatch(line) or phase_proof.GODOT.fullmatch(line)
        if m:by_pid.setdefault(m.group(1),[]).append(line)
    require(set(by_pid)=={v["pid"] for v in phases["records"].values()},"Unexpected terminal geometry PID")
    counts={}
    for name,row in phases["records"].items():
        log=read(root/"safe-action-phases"/(name+".log"))
        pid=row["pid"]
        lines=phase_proof.relevant(log,pid)
        require(lines and lines==by_pid[pid][:len(lines)],"Phase log not a prefix of actual terminal history: "+name)
        counts[name]=len(lines)
    return {"per_phase_prefix_lengths":counts,"per_pid_terminal_records":{k:len(v) for k,v in by_pid.items()}}


def negative_phase_cases(root,phases):
    """Alter copies of real phase records; retain original raw archive intact."""
    import copy
    name="preview_a"
    phase="after"
    key=name+"-"+phase
    actual=phases["records"][key]
    pid=actual["pid"]
    log=read(root/"safe-action-phases"/(key+".log"))
    focus=obj(root/f"focus-tap-{name}-{phase}.json")
    action=obj(root/f"{name}-tap.json")
    lines=phase_proof.relevant(log,pid)
    tail=max(i for i,l in enumerate(lines) if phase_proof.GODOT.fullmatch(l))
    row=json.loads(phase_proof.GODOT.fullmatch(lines[tail]).group(2))
    require("order_cancel" in row["controls"],"Missing real pending cancel fixture")
    passed=[]
    def reject(label,candidate,reason):
        try:phase_proof.verify(candidate,name,phase,pid,focus,action)
        except ValueError as exc:require(reason in str(exc),"Wrong rejection: "+label+" "+str(exc));passed.append(label)
        else:raise ValueError("Accepted actual geometry mutation: "+label)
    def rewrite(changed):
        return "\n".join(lines[:tail]+[f"I/godot( {pid}): TARVOKA_SAFE_HUD "+json.dumps(changed)]+lines[tail+1:])
    changed=copy.deepcopy(row)
    del changed["controls"]["order_cancel"]
    reject("missing_pending_cancel",rewrite(changed),"Unexpected cancel visibility")
    changed=copy.deepcopy(row)
    changed["controls"]["order_cancel"][1]=row["safe"][1]+row["safe"][3]-10
    reject("overlapping_cancel_rectangle",rewrite(changed),"Control outside actual safe HUD")
    changed=copy.deepcopy(row)
    changed["controls"]["order_cancel"][2]=10
    reject("undersized_cancel_rectangle",rewrite(changed),"Undersized control")
    changed=copy.deepcopy(row)
    changed["safe"][3]-=20
    reject("double_inset",rewrite(changed),"Projected safe area mismatch")
    reject("foreign_pid","\n".join(lines+[f"I/TARVOKA_SAFE_INSETS( 999999): {row['snapshot']}"]),"Foreign PID")
    reject("stale_native_snapshot","\n".join(lines+[f"I/TARVOKA_SAFE_INSETS( {pid}): {row['snapshot'].replace('1014','1000')}"]),"No current same-PID")
    return passed


def examine(build,runtime,checkout):
    run=runtime/"pending_orders"
    root=run/"android"
    source_count=source_proof(build,run,checkout)
    device=runtime/"api36-device"
    require(read(device/"sdk.txt")=="36" and read(device/"navigation-mode.txt")=="2" and
            "x86_64" in read(device/"abi.txt").split(",") and
            read(device/"page-size.txt") in ("4096","16384"),"Wrong device")
    actual=audit(build/APK,build/"pending-reference.json",root,cancel_with_back=True,
                 require_trace=True,expected_sdk="36",edge=True)
    require(actual==obj(run/"archive-replay.json"),"Original replay receipt mismatch")
    bar=nav.replay(root)
    require(bar==obj(run/"nav-visible-replay.json"),"Original navigation receipt mismatch")
    require(actual["checkpoints"]==15 and actual["focus_samples"]==119 and actual["taps"]==13 and
            actual["edge_callback_count"]==1 and bar["verified_phases"]==42,"Wrong pinned trial counts")
    native=audit_hud(root,bar)
    phases=phase_proof.audit(root)
    require(native==obj(run/"safe-hud-runtime.json"),"Native HUD replay receipt mismatch")
    require(phases==obj(run/"safe-hud-phase-replay.json"),"Tactical phase replay receipt mismatch")
    require(native["native_layout_receipts"]==9 and phases["phases"]==18,"Wrong pinned geometry counts")
    require(all(abs(v["minimum_margin_px"]-26)<.01 for v in phases["records"].values()),"Unexpected phase margin")
    require(obj(root/"pending-order-receipt.json")["states"]=={
        "baseline":"1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471",
        "after_a":"ed18a37a534b4ff9361436a57b188097b4ee0d250f5e2e1b4f299537a8f63b04",
        "after_b":"6d37ff4fa5efb9ec71f62a171636672a34a8af9cb1cec9d7c04f57be25245091"},"Changed canonical state")
    history=terminal_history(root,phases)
    mutations=negative_phase_cases(root,phases)
    # Extra diagnostic across every recorded focus sample; do not turn samples
    # during startup transitions into a full continuous UI certification.
    tally={"status_hidden_navigation_visible":0,"other_or_ambiguous":0}
    for path in sorted(root.glob("focus-*.json")):
        try:nav.bars(obj(path)["windows"])
        except ValueError:tally["other_or_ambiguous"]+=1
        else:tally["status_hidden_navigation_visible"]+=1
    require(sum(tally.values())==actual["focus_samples"],"Focus sample count mismatch")
    top=bar["actions"]["cancel_a"]["dispatch"]["bars"]["navigationBars"]["rect"][1]
    diff=pixel_change(root/"cancel_a-before.png",root/"cancel_a-after.png",top)
    require(diff["changed_pixels"]>0,"No decoded in-game visual change during cancellation")
    for phase in ("battle-restaged-a","battle-resumed-pending"):
        require(actual["frames"][phase]["sha256"]==sha((root/(phase+".png")).read_bytes()),
                "Resume capture hash mismatch")
    require(actual["frames"]["battle-restaged-a"]["sha256"]==
            actual["frames"]["battle-resumed-pending"]["sha256"],"Restored frame not byte-identical")
    return {"status":"PASS","scope":"pinned historical actual-game emulator archive replay",
            "source_commit":COMMIT,"archive_pins":PINS,"apk_sha256":APK_SHA,
            "declared_sources":source_count,"harness_hashes":len(HARNESS),
            "runtime":actual,"bar_phases":bar["verified_phases"],"all_focus_bar_observations":tally,
            "action_margins":margins(root,bar),"decoded_game_cancel_change":diff,
            "native_layout":native,"tactical_phases":phases,"terminal_history":history,"negative_phase_cases":mutations,
            "terminal_system":system_terminal(root),"same_pid_resume_frame_identical":True,
            "full_ui_safe_area_certified":False,"physical_arm64_certified":False,
            "predictive_progress_certified":False,"production_approved":False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--build",type=Path,required=True);p.add_argument("--runtime",type=Path,required=True)
    p.add_argument("--checkout",type=Path,default=Path("."))
    a=p.parse_args()
    with tempfile.TemporaryDirectory() as tmp:
        b,r=Path(tmp)/"build",Path(tmp)/"runtime"
        counts={"build":unpack(a.build,"build",b),"runtime":unpack(a.runtime,"runtime",r)}
        report=examine(b,r,a.checkout)
        report["archive_file_counts"]=counts
        print(json.dumps(report,indent=2))


if __name__=="__main__":main()
