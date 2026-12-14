#!/usr/bin/env python3
"""Replay actual failed menu transition evidence, not a successful runtime."""
import argparse
import hashlib
import io
import json
import re
import subprocess
import zipfile
from pathlib import Path,PurePosixPath
from unittest.mock import patch
from PIL import Image,ImageChops
import android_safe_menu_runtime as menu

PIN="ef1b4731514474d9a78fd6c076c93717b1f388ad122ec557115358a476f8e7cd"
SOURCE="3a9e47bac8aec1e591817ea6f87860874d9163e7"
HARNESS="f927ffaf9a8fea61e2a6d2f1c3cca0b5a41ba5dd"
APK="e5a19149facb836300e2bfd8f6b6324da51ab44a9958cdd7b7ccf28a21fbecf6"
REF="bb30e04e0f3e6fef0e516b712611f80a79af57e72bda3dbd1cf8e792ba367cc2"
ROOT="pending_orders/android/"
require=menu.require
sha=lambda data:hashlib.sha256(data).hexdigest()


class Clock:
    def __init__(self):self.now=0
    def monotonic(self):return self.now
    def sleep(self,n):self.now+=n


def audit(archive,checkout):
    require(archive.stat().st_size<16*1024*1024,"Unexpected archive size")
    raw=archive.read_bytes()
    require(sha(raw)==PIN,"Wrong failed archive digest")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=set();total=0
        for entry in z.infolist():
            p=PurePosixPath(entry.filename)
            require(not p.is_absolute() and ".." not in p.parts and "\\" not in entry.filename and p.as_posix()==entry.filename and entry.filename not in names and not entry.is_dir(),"Unsafe archive")
            names.add(entry.filename);total+=entry.file_size
            require(total<128*1024*1024,"Archive expansion")
        require(len(names)==74,"Wrong archive inventory")
        data={n:z.read(n) for n in names}
    def read(path):return data[path].decode().strip()
    def obj(path):return menu.unique_json(data[path])
    require(read("pending_orders/source_commit.txt")==SOURCE and read("pending_orders/harness_commit.txt")==HARNESS,"Wrong source identities")
    require(read("pending_orders/apk.sha256").split()==[APK,"TARVOKA-playable-emulator-qa.apk"],"Wrong APK")
    require(sha(data["pending_orders/pending-reference.json"])==REF and read("pending_orders/pending-reference.sha256").split()==[REF,"pending-reference.json"],"Wrong reference")
    expected_harness={"tools/qa/android_safe_menu_runtime.py","tools/qa/android_pending_order_trial.py","tools/qa/android_pending_back_action.py","tools/qa/audit_android_pending_order.py","tools/qa/android_nav_visible_guard.py","tools/qa/android_safe_hud_phase_proof.py","tools/qa/audit_android_safe_hud_runtime.py"}
    def sources(filename,commit,expected=None):
        seen=set()
        for line in read("pending_orders/"+filename).splitlines():
            m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
            require(m is not None,"Malformed source receipt")
            digest,path=m.groups()
            require(path not in seen and ".." not in PurePosixPath(path).parts,"Unexpected source path")
            if expected is not None:require(path in expected,"Wrong harness source")
            raw=subprocess.check_output(["git","show",commit+":"+path],cwd=checkout)
            require(sha(raw)==digest,"Source digest mismatch "+path)
            seen.add(path)
        if expected is not None:require(seen==expected,"Missing harness source")
        return len(seen)
    require(sources("harness.sha256",HARNESS,expected_harness)==7 and sources("main-source.sha256",SOURCE)==103,"Wrong source counts")
    pid=read(ROOT+"initial-pid.txt");component=read(ROOT+"launcher.txt")
    require(pid=="4147","Wrong initial PID")
    require(read("api36-device/sdk.txt")=="36" and read("api36-device/navigation-mode.txt")=="2","Wrong device")
    trace=obj(ROOT+"launch-trace.json")
    require([v["status"] for v in trace]==["REJECT"]*6+["READY"]*2,"Unexpected startup trace")
    for i,row in enumerate(trace,1):
        require(row["pid"]==pid and sha(data[ROOT+row["file"]])==row["capture_sha256"],"Startup frame receipt mismatch")
        for suffix in ("","-after"):
            f=obj(ROOT+f"focus-launch-attempt-{i:02d}{suffix}.json")
            menu.focus_proof.validate(f,pid,menu.qa.PKG)
    require(data[ROOT+"launch.png"]==data[ROOT+"launch-attempt-08.png"],"Wrong accepted frame")
    terminal=read(ROOT+"final-logcat.txt")
    def history(log):return [l for l in log.splitlines() if menu.NATIVE.fullmatch(l) or menu.MENU.fullmatch(l)]
    final=[l for l in history(terminal) if (menu.NATIVE.fullmatch(l) or menu.MENU.fullmatch(l)).group(1)==pid]
    def prefix(log):
        lines=history(log)
        require(lines and lines==final[:len(lines)],"Nonterminal log")
        return lines
    ready=read(ROOT+"safe-menu/ready.log");prefix(ready)
    previous=prefix(ready)
    actions=[];diffs=[]
    for i,(screen,target,dest) in enumerate(menu.ROUTES[:4]):
        root=ROOT+f"safe-menu/{i:02d}/"
        before=read(root+"before.log");lines=prefix(before)
        require(lines[:len(previous)]==previous,"Nonmonotonic route history")
        row=menu.latest(before,pid)
        f=obj(root+"before-focus.json")
        menu.focus_proof.validate(f,pid,menu.qa.PKG);menu.back.require_foreground(f,component)
        require(row["screen"]==screen,"Wrong actual route")
        action=menu.next_action(row,f["windows"],target)
        require(obj(root+"action.json")=={"screen":screen,"target":target,"destination":dest,**action},"Incorrect actual tap")
        actions.append(action["points"])
        after_focus=obj(root+"after-focus.json")
        menu.focus_proof.validate(after_focus,pid,menu.qa.PKG);menu.back.require_foreground(after_focus,component)
        if i==3:
            require(root+"after.log" not in data and root+"after.png" not in data,"Failed action unexpectedly completed")
            previous=lines
            break
        after=read(root+"after.log");previous=prefix(after)
        require(previous[:len(lines)]==lines and menu.latest(after,pid)["screen"]==dest,"Wrong after route")
        menu.geometry(menu.latest(after,pid),after_focus["windows"])
        with Image.open(io.BytesIO(data[root+"before.png"])) as a,Image.open(io.BytesIO(data[root+"after.png"])) as b:
            require(a.size==b.size==(2280,1080),"Wrong raster size")
            difference=ImageChops.difference(a.convert("RGB").crop((0,0,2280,1014)),b.convert("RGB").crop((0,0,2280,1014)))
            diffs.append(sum(1 for v in difference.getdata() if v!=(0,0,0)))
    require(actions==[[490,225],[105,64],[490,330],[388,952]] and diffs==[2298547,2298547,2208903],"Pinned route evidence changed")
    # Actual raw successive records, not invented synthetic rectangles.
    faction_indices=[i for i,l in enumerate(final) if menu.MENU.fullmatch(l) and menu.unique_json(menu.MENU.fullmatch(l).group(2))["screen"]=="factions"]
    rows=[menu.unique_json(menu.MENU.fullmatch(final[i]).group(2)) for i in faction_indices]
    require([v["root"][3] for v in rows]==[2035,1624,1213,802,720],"Wrong actual transient sequence")
    rejected=[]
    for row in rows[:-1]:
        try:menu.geometry(row,after_focus["windows"])
        except ValueError as exc:
            require("Opaque menu root not full" in str(exc),"Unexpected rejection")
            rejected.append(row["root"][3])
        else:raise ValueError("Accepted actual oversized root")
    menu.geometry(rows[-1],after_focus["windows"])
    clock=Clock()
    def log(_):
        j=min(int(clock.now*2),len(rows)-1)
        return "\n".join(final[:faction_indices[j]+1])
    with patch.object(menu,"time",clock),patch.object(menu.qa,"pid",return_value=pid),patch.object(menu.qa,"focus",return_value=after_focus),patch.object(menu,"read_log",side_effect=log):
        _,settled,_=menu.await_stable(pid,component,"factions")
    require(settled==rows[-1] and clock.now==2.5,"Stable gate did not wait through recorded sequence")
    require(ROOT+"pending-order-receipt.json" not in data and ROOT+"safe-menu/routes.json" not in data,"Unexpected canonical completion")
    return {"status":"PASS","scope":"historical failed route archive and replayed readiness gate","runtime_status":"FAILED","archive_files":len(data),"source_hashes":103,"harness_hashes":7,"initial_pid":pid,"startup_rejected_frames":6,"startup_ready_frames":2,"completed_route_taps":3,"attempted_route_taps":4,"actual_touch_points":actions,"decoded_changed_pixels":diffs,"rejected_actual_root_heights":rejected,"final_recorded_root_height":720,"replay_wait_seconds":clock.now,"new_apk_runtime_verified":False,"root_cause_proven":False,"production_approved":False}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("archive",type=Path);p.add_argument("--checkout",type=Path,default=Path("."))
    args=p.parse_args();print(json.dumps(audit(args.archive,args.checkout),indent=2))
