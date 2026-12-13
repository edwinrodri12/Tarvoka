#!/usr/bin/env python3
"""Replay archived pending-order evidence; no device or production file writes."""
import argparse
import json
import re
from pathlib import Path
from PIL import Image

import android_active_battle_lifecycle as qa
import android_pending_order_trial as trial
import android_battle_focus as focus_proof
import android_battle_startup as startup_proof
import android_pending_back_action as back_action
from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction

CHECKPOINTS={
    "baseline-stable":"baseline", "selected-a":"baseline", "preview-a":"baseline",
    "cancel-a":"baseline", "restaged-a":"baseline", "resumed-a":"baseline",
    "committed-a":"after_a", "selected-b":"after_a", "preview-b":"after_a",
    "stopped-pending-b":"after_a", "cold-home-stable":"after_a",
    "cold-unselected-destination":"after_a", "cold-selected-b":"after_a",
    "cold-restaged-b":"after_a", "committed-b":"after_b",
}
STAGES={
    "launch":(None,False), "battle-initial":("launch",True),
    "battle-baseline":(None,False), "battle-preview-a":(None,False),
    "battle-restaged-a":(None,False), "battle-resumed-pending":("battle-restaged-a",False),
    "battle-committed-a":(None,False), "battle-preview-b":(None,False),
    "cold-home":("launch",False), "battle-cold":("cold-home",True),
    "battle-restaged-b":(None,False), "battle-committed-b":(None,False),
}
COLD_STAGES=set(list(STAGES)[8:])
COLD_TAPS=set(trial.POINTS[9:])


def require(ok,message):
    if not ok:
        raise ValueError(message)


def read(path):
    return path.read_text(encoding="utf-8").strip()


def load(path):
    return json.loads(read(path))


def digest(path):
    return trial.sha(path.read_bytes())


def verify_trace(root,stage,pid,ref,changed):
    rows=load(root/(stage+"-trace.json"))
    require(isinstance(rows,list) and 2<=len(rows)<=25,"Invalid trace length: "+stage)
    for i,row in enumerate(rows,1):
        require(row["file"]==f"{stage}-attempt-{i:02d}.png" and row["pid"]==pid,
                "Trace file/PID mismatch: "+stage)
        require(row["status"] in ("READY","REJECT"),"Invalid frame status: "+stage)
    require(all(row["status"]=="READY" for row in rows[-2:]),"Missing consecutive frames: "+stage)
    for row in rows[-2:]:
        path=root/row["file"]
        ev=inspect(path)
        require((ev["width"],ev["height"])==(2280,1080) and ev==row["evidence"],
                "Frame evidence mismatch: "+stage)
        marks=qa.surface_evidence(path)
        qa.require_surface(stage,marks)
        require(marks==row["surface"],"Surface evidence mismatch: "+stage)
        delta=difference_fraction(ref,path) if ref else None
        require(delta==row["delta"],"Frame delta mismatch: "+stage)
        if ref:
            require(delta>=.15 if changed else delta<=.15,"Wrong transition: "+stage)
    path=root/(stage+".png")
    require(digest(path)==rows[-1]["evidence"]["sha256"],"Final frame mismatch: "+stage)
    return {"sha256":digest(path),"samples":len(rows),"delta":rows[-1]["delta"]}


def audit(apk,reference,root,*,cancel_with_back=False):
    reference=Path(reference); root=Path(root)
    ref=trial.load_reference(reference)
    receipt=load(root/"pending-order-receipt.json")
    action_contract=back_action.validate_contract(receipt,len(trial.POINTS),cancel_with_back)
    require(receipt["status"]=="PASS"
            and receipt["physical_phone"] is False and receipt["manual_slot_absent"] is True,
            "Invalid pending-order receipt")
    require(receipt["apk_sha256"]==digest(apk),"APK digest mismatch")
    require(receipt["reference_sha256"]==digest(reference),"Reference digest mismatch")
    original,cold=receipt["original_pid"],receipt["cold_pid"]
    require(all(isinstance(p,str) and re.fullmatch(r"[1-9][0-9]*",p) for p in (original,cold))
            and original!=cold,"Invalid process transition")
    device=load(root/"device.json")
    require("1" in device["qemu"] and "x86_64" in device["abis"].split(",") and device["sdk"]=="33"
            and "package:"+qa.PKG not in device["initial_packages"].splitlines(),
            "Invalid emulator isolation")
    require("Success" in read(root/"install.txt").splitlines(),"Install evidence missing")
    startup=root/"startup-preflight.json"
    require(digest(startup)==receipt["startup_sha256"],"Startup evidence hash mismatch")
    trial.validate_startup(load(startup))
    startup_proof.validate_launches(root,original,cold)
    states={}
    for name in trial.STATES:
        raw=(root/(name+".json")).read_bytes()
        require(0<len(raw)<=262144 and json.loads(raw)==ref[name],"Saved state mismatch: "+name)
        states[name]=trial.sha(raw)
    require(states==receipt["states"] and len(set(states.values()))==3,"State digest/advancement mismatch")
    require(set(receipt["checkpoints"])==set(CHECKPOINTS),"Checkpoint inventory mismatch")
    for name,state in CHECKPOINTS.items():
        require(digest(root/(name+".json"))==states[state]==receipt["checkpoints"][name],
                "Uncommitted order changed autosave: "+name)
        trial.validate_listing(read(root/(name+"-files.txt")))
    require({p.name for p in root.glob("*-files.txt")}==
            {name+"-files.txt" for name in CHECKPOINTS},"File listing inventory mismatch")
    require({p.name for p in root.glob("*-trace.json")}==
            {s+"-trace.json" for s in STAGES},"Frame trace inventory mismatch")
    frames={}
    expected_focus={}
    for stage,(previous,changed) in STAGES.items():
        pid=cold if stage in COLD_STAGES else original
        frames[stage]=verify_trace(root,stage,pid,root/(previous+".png") if previous else None,changed)
        for i in range(1,frames[stage]["samples"]+1):
            expected_focus[f"focus-{stage}-attempt-{i:02d}.json"]=pid
        expected_focus[f"focus-{stage}-accepted.json"]=pid
    require({p.name for p in root.glob("*-tap.json")}==
            {name+"-tap.json" for name in trial.POINTS},"Tap inventory mismatch")
    for name,point in ref["points"].items():
        expected=back_action.action_record(name,point,cold if name in COLD_TAPS else original,cancel_with_back)
        if cancel_with_back:
            expected["captures"]=back_action.capture_receipt(root,name)
        require(load(root/(name+"-tap.json"))==expected,"Tap evidence mismatch: "+name)
        if cancel_with_back:
            expected_focus[f"focus-tap-{name}-dispatch.json"]=expected["pid"]
        for suffix in ("before","after"):
            expected_focus[f"focus-tap-{name}-{suffix}.json"]=expected["pid"]
            with Image.open(root/(name+"-"+suffix+".png")) as image:
                require(image.format=="PNG" and image.size==(2280,1080),"Invalid tap capture: "+name)
                image.verify()
    focus_count=focus_proof.audit(root,receipt["focus"],expected_focus,qa.PKG)
    back_action.background_component(read(root/"background-activities.txt"))
    if cancel_with_back:
        require(receipt["terminal_evidence"]==back_action.terminal_receipt(root),"Terminal evidence digest mismatch")
        require(read(root/"background-pid.txt")==original,"Background PID mismatch")
        require(not read(root/"stopped-pid.txt"),"Force-stop evidence mismatch")
        component=read(root/"launcher.txt")
        for name in trial.POINTS:
            for suffix in ("before","dispatch","after"):
                back_action.require_foreground(load(root/f"focus-tap-{name}-{suffix}.json"),component)
    require(not any(qa.PKG in l and re.search(r"am_crash|am_anr",l)
                    for l in read(root/"events.txt").splitlines()),"Game crash/ANR recorded")
    require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",
                          read(root/"final-logcat.txt")),"Runtime error recorded")
    report=dict(schema=1,status="PASS",apk_sha256=receipt["apk_sha256"],
                reference_sha256=receipt["reference_sha256"],original_pid=original,cold_pid=cold,
                states=states,checkpoints=len(CHECKPOINTS),taps=action_contract["taps"],frames=frames,focus_samples=focus_count,
                scope="Archived pending-order consistency; emulator only")
    if cancel_with_back:
        report.update(back_events=1,cancel_method=back_action.BACK)
    return report


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk",type=Path);p.add_argument("reference",type=Path);p.add_argument("root",type=Path)
    p.add_argument("--cancel-with-back",action="store_true",help="Require native Back cancellation evidence, not legacy touch evidence")
    args=p.parse_args()
    try:
        print(json.dumps(audit(args.apk,args.reference,args.root,cancel_with_back=args.cancel_with_back),indent=2))
    except (OSError,ValueError,KeyError,TypeError,IndexError) as exc:
        p.exit(1,"Pending-order evidence audit failed: "+str(exc)+"\n")


if __name__=="__main__":
    main()
