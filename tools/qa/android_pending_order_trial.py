#!/usr/bin/env python3
"""Real Android trial on the exact certified APK; no writes to app storage."""
import argparse
import hashlib
import json
import math
import re
import subprocess
import time
from pathlib import Path

from PIL import Image
import android_active_battle_lifecycle as qa

POINTS = ("home","end_initial","select_a","preview_a","cancel_a","restage_a",
          "confirm_a","select_b","preview_b","home_cold","unselected_b_dest",
          "select_b_cold","restage_b","confirm_b")
# Independent measurements from actual battle-first.png, artifact 16654577823.
ANCHORS = {"select_a": (924.5,270.5), "select_b": (600.5,432),
           "preview_a": (1032.5,324.5), "preview_b": (708.5,486)}
STATES = ("baseline","after_a","after_b")


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_reference(path):
    ref=json.loads(path.read_text())
    qa.require(ref["schema"]==1 and ref["canvas"]==[1520,720] and ref["physical"]==[2280,1080],
               "Reference geometry mismatch")
    qa.require(set(ref["points"])==set(POINTS),"Missing touch controls")
    for name,p in ref["points"].items():
        qa.require(isinstance(p,list) and len(p)==2 and
                   all(type(v) in (float,int) and 0<v<1 for v in p),"Invalid point "+name)
    for name,anchor in ANCHORS.items():
        p=ref["points"][name]
        qa.require(math.dist((2280*p[0],1080*p[1]),anchor)<70,
                   "Reference differs from real Android map anchor: "+name)
    before,a,b=(ref[k] for k in STATES)
    def units(s): return {u["id"]:u for u in s["units"]}
    u0,u1,u2=map(units,(before,a,b))
    qa.require(all(s["version"]==1 and s["faction"]==0 and s["winner"]==-1 for s in (before,a,b)),
               "Not active human-turn states")
    qa.require(set(u0)==set(u1)==set(u2)=={"A","B","X","Y"},"Unexpected training roster")
    qa.require(all(len(s["units"])==4 and set(s)=={"version","faction","winner","units","terrain"}
                   for s in (before,a,b)), "Unexpected classic training state shape")
    qa.require(before["terrain"]==a["terrain"]==b["terrain"], "Unexpected terrain change")
    qa.require(u0["A"]["pos"]==[1,2] and u1["A"]["pos"]==[2,2] and u1["A"]["moved"] is True
               and u0["B"]["pos"]==[1,5] and u2["B"]["pos"]==[2,5] and u2["B"]["moved"] is True,
               "Reference lacks both legal moves")
    qa.require(all(u0[k]==u1[k] for k in ("B","X","Y")) and
               all(u1[k]==u2[k] for k in ("A","X","Y")),"Unexpected extra unit action")
    def without_move(unit):
        return {k:v for k,v in unit.items() if k not in ("pos","moved")}
    qa.require(not u0["A"].get("moved",False) and not u0["B"].get("moved",False)
               and without_move(u0["A"])==without_move(u1["A"])
               and without_move(u1["B"])==without_move(u2["B"]),
               "Movement modified other unit attributes")
    return ref


def validate_listing(raw):
    names=raw.splitlines()
    qa.require(qa.AUTO in names,"Missing autosave in app file listing")
    qa.require(not any(name in names for name in (qa.MANUAL,qa.MANUAL+".bak",qa.MANUAL+".tmp")),
               "Unexpected manual save created")


def manual_absent(out,name):
    raw=qa.string("shell","run-as",qa.PKG,"ls","-1","files")
    (out/(name+"-files.txt")).write_text(raw+"\n")
    validate_listing(raw)


def unchanged(out,name,expected):
    raw=qa.snapshot(qa.AUTO)
    (out/(name+".json")).write_bytes(raw)
    qa.require(raw==expected,"Uncommitted order changed autosave: "+name)
    manual_absent(out,name)
    return sha(raw)


def install_sample_valid(sample):
    focus=[l.strip() for l in sample["windows"].splitlines() if l.strip().startswith("mCurrentFocus=")]
    return (sample["boot_completed"]=="1" and sample["bootanim"]=="stopped"
            and sample["game_pid"]=="" and len(focus)==1
            and focus[0].startswith("mCurrentFocus=Window{")
            and qa.PKG not in focus[0]
            and not re.search(r"Application Not Responding:|Application Error:",focus[0]))


def validate_startup(evidence):
    qa.require(evidence["broadcast_idle"].splitlines()[-1:]==["All broadcast queues are idle!"],
               "Install broadcasts did not settle")
    rows=evidence["samples"]
    qa.require(isinstance(rows,list) and 3<=len(rows)<=12,"Invalid startup sample count")
    qa.require(all(install_sample_valid(s) for s in rows[-3:]),
               "Emulator startup did not stabilize")
    last=[next(l.strip() for l in s["windows"].splitlines() if l.strip().startswith("mCurrentFocus="))
          for s in rows[-3:]]
    qa.require(last[0]==last[1]==last[2],"Emulator startup focus changed")


def settle_install(out):
    # API 33 exposes this read-only synchronization command. No app start,
    # force-stop, retry or dismissal is permitted before the first launch.
    # The earlier startup crash had a CONFIG_ASSETS_PATHS recreation shortly
    # after install. This gate isolates that background installation race.
    evidence={"broadcast_idle":"","samples":[]}
    path=out/"startup-preflight.json"
    def save(): path.write_text(json.dumps(evidence,indent=2))
    save()
    evidence["broadcast_idle"]=qa.adb("shell","am","wait-for-broadcast-idle",timeout=60).decode("utf-8",errors="replace").strip()
    save()
    qa.require(evidence["broadcast_idle"].splitlines()[-1:]==["All broadcast queues are idle!"],
               "Install broadcasts did not settle")
    for _ in range(12):
        try:
            pid=qa.string("shell","pidof",qa.PKG)
        except subprocess.CalledProcessError as exc:
            if exc.returncode!=1: raise
            pid=""
        evidence["samples"].append(dict(boot_completed=qa.string("shell","getprop","sys.boot_completed"),
            bootanim=qa.string("shell","getprop","init.svc.bootanim"),game_pid=pid,
            windows=qa.string("shell","dumpsys","window","displays")))
        save()
        try:
            validate_startup(evidence)
            return sha(path.read_bytes())
        except ValueError:
            time.sleep(2)
    raise ValueError("Emulator startup did not stabilize")


def run(apk,reference,out):
    ref=load_reference(reference)
    out.mkdir(parents=True,exist_ok=False)
    qemu=[qa.string("shell","getprop",p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    abis=qa.string("shell","getprop","ro.product.cpu.abilist")
    sdk=qa.string("shell","getprop","ro.build.version.sdk")
    qa.require("1" in qemu and "x86_64" in abis.split(",") and sdk=="33","Refusing non-QA emulator")
    packages=qa.string("shell","pm","list","packages",qa.PKG)
    qa.require("package:"+qa.PKG not in packages.splitlines(),"Refusing existing package")
    (out/"device.json").write_text(json.dumps(dict(qemu=qemu,abis=abis,sdk=sdk,initial_packages=packages)))
    try:
        installed=qa.string("install","--no-incremental","--no-streaming",str(apk))
        qa.require("Success" in installed.splitlines(),"Install failed")
        (out/"install.txt").write_text(installed)
        component=qa.string("shell","cmd","package","resolve-activity","--brief","-a",
                            "android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",qa.PKG).splitlines()[-1]
        qa.require(component.startswith(qa.PKG+"/"),"Launcher mismatch")
        qa.adb("shell","settings","put","secure","immersive_mode_confirmations","confirmed")
        qa.adb("logcat","-c")
        startup=settle_install(out)
        def launch(stage):
            raw=qa.string("shell","am","start","-W","-n",component)
            (out/(stage+"-launch.txt")).write_text(raw+"\n")
            qa.require("Status: ok" in raw.splitlines(),"Launch failed")
            time.sleep(3)
            result=qa.pid()
            (out/(stage+"-pid.txt")).write_text(result+"\n")
            return result
        def tap(name,pid):
            qa.focus(pid)
            point=ref["points"][name]
            xy=round(2280*point[0]),round(1080*point[1])
            (out/(name+"-before.png")).write_bytes(qa.adb("exec-out","screencap","-p"))
            with Image.open(out/(name+"-before.png")) as im:
                qa.require(im.size==(2280,1080),"Unexpected tap viewport")
            (out/(name+"-tap.json")).write_text(json.dumps(dict(name=name,physical=xy,pid=pid)))
            qa.adb("shell","input","tap",*map(str,xy))
            time.sleep(2)
            (out/(name+"-after.png")).write_bytes(qa.adb("exec-out","screencap","-p"))
            qa.focus(pid)
        def frame(stage,pid,reference=None,changed=False):
            return qa.await_frame(out,stage,pid,reference,changed)
        checkpoints={}
        def guard(name,expected):
            checkpoints[name]=unchanged(out,name,expected)
        original=launch("initial")
        home=frame("launch",original)
        tap("home",original)
        frame("battle-initial",original,home,True)
        tap("end_initial",original)
        baseline=qa.wait_save(qa.AUTO,ref["baseline"],out,"baseline")
        frame("battle-baseline",original)
        guard("baseline-stable",baseline)
        tap("select_a",original)
        guard("selected-a",baseline)
        tap("preview_a",original)
        frame("battle-preview-a",original)
        guard("preview-a",baseline)
        tap("cancel_a",original)
        guard("cancel-a",baseline)
        tap("restage_a",original)
        pending=frame("battle-restaged-a",original)
        guard("restaged-a",baseline)
        qa.adb("shell","input","keyevent","KEYCODE_HOME")
        time.sleep(3)
        activity=qa.string("shell","dumpsys","activity","activities")
        (out/"background-activities.txt").write_text(activity)
        qa.require(not any(qa.PKG+"/" in line and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:",line)
                           for line in activity.splitlines()),"Game never backgrounded")
        qa.require(qa.pid()==original and launch("resume")==original,"Resume restarted game")
        frame("battle-resumed-pending",original,pending)
        guard("resumed-a",baseline)
        # Single tap must commit the already staged move. If the preview
        # disappeared during resume, the on-device autosave cannot match.
        tap("confirm_a",original)
        a=qa.wait_save(qa.AUTO,ref["after_a"],out,"after_a")
        frame("battle-committed-a",original)
        guard("committed-a",a)
        tap("select_b",original)
        guard("selected-b",a)
        tap("preview_b",original)
        frame("battle-preview-b",original)
        guard("preview-b",a)
        qa.adb("shell","am","force-stop",qa.PKG)
        try:
            stopped=qa.string("shell","pidof",qa.PKG)
        except subprocess.CalledProcessError:
            stopped=""
        qa.require(not stopped,"Force-stop did not stop process")
        guard("stopped-pending-b",a)
        cold=launch("cold")
        qa.require(cold!=original,"Cold PID reused")
        cold_home=frame("cold-home",cold,home)
        guard("cold-home-stable",a)
        tap("home_cold",cold)
        frame("battle-cold",cold,cold_home,True)
        # This tap must NOT confirm the old pending B order.
        tap("unselected_b_dest",cold)
        guard("cold-unselected-destination",a)
        tap("select_b_cold",cold)
        guard("cold-selected-b",a)
        tap("restage_b",cold)
        frame("battle-restaged-b",cold)
        guard("cold-restaged-b",a)
        tap("confirm_b",cold)
        b=qa.wait_save(qa.AUTO,ref["after_b"],out,"after_b")
        frame("battle-committed-b",cold)
        guard("committed-b",b)
        events=qa.string("logcat","-d","-b","events","-v","brief")
        (out/"events.txt").write_text(events)
        qa.require(not any(qa.PKG in l and re.search(r"am_crash|am_anr",l) for l in events.splitlines()),"Crash/ANR")
        log=qa.string("logcat","-d","-v","brief")
        qa.require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",log),"Runtime error")
        receipt=dict(schema=3,status="PASS",physical_phone=False,original_pid=original,cold_pid=cold,
                     startup_sha256=startup,
                     apk_sha256=sha(apk.read_bytes()),reference_sha256=sha(reference.read_bytes()),
                     states={k:sha(v) for k,v in zip(STATES,(baseline,a,b))},checkpoints=checkpoints,
                     taps=len(POINTS),manual_slot_absent=True)
        (out/"pending-order-receipt.json").write_text(json.dumps(receipt,indent=2))
        print("PASS Android pending orders: cancel, same-PID confirmation, cold discard, two moves")
    finally:
        try:
            (out/"final-logcat.txt").write_text(qa.string("logcat","-d","-v","brief"))
        except subprocess.SubprocessError:
            pass


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk",type=Path); p.add_argument("reference",type=Path); p.add_argument("out",type=Path)
    args=p.parse_args()
    try:
        run(args.apk,args.reference,args.out)
    except (OSError,ValueError,RuntimeError,subprocess.SubprocessError,KeyError,TypeError) as exc:
        p.exit(1,"Pending-order trial failed: "+str(exc)+"\n")


if __name__=="__main__":
    main()
