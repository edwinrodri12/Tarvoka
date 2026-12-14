#!/usr/bin/env python3
"""Bind actual safe HUD visibility and bounds to sampled action phases.

This is additional evidence, not continuous UI attestation or a substitute
for the canonical pending-order and navigation-bar audits.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
import android_nav_visible_guard as nav
from audit_android_safe_hud_runtime import require, contains, parse_snapshot, logical_to_physical, valid_rect

# Whether the actual cancel control must be visible at dispatch and after.
ACTIONS = {
    "end_initial": (False,False),
    "preview_a": (False,True),
    "cancel_a": (True,False),
    "restage_a": (False,True),
    "confirm_a": (True,False),
    "preview_b": (False,True),
    "unselected_b_dest": (False,False),
    "restage_b": (False,True),
    "confirm_b": (True,False),
}
PHASES=("dispatch","after")
NATIVE=re.compile(r"I/TARVOKA_SAFE_INSETS\s*\(\s*(\d+)\): (1(?:,-?\d+){8})")
GODOT=re.compile(r"[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_HUD (.+)",re.I)


def sha(data):return hashlib.sha256(data).hexdigest()


def unique_json(raw):
    def pairs(items):
        d={}
        for key,value in items:
            require(key not in d,"Duplicate JSON key")
            d[key]=value
        return d
    return json.loads(raw,object_pairs_hook=pairs)


def relevant(log,pid):
    out=[]
    for line in log.splitlines():
        m=NATIVE.fullmatch(line)
        g=GODOT.fullmatch(line)
        if m or g:
            match=m or g
            require(match.group(1)==pid,"Foreign PID in filtered geometry log")
            out.append(line)
    return out


def latest(log,pid):
    native=None
    current=None
    for line in relevant(log,pid):
        m=NATIVE.fullmatch(line)
        if m:
            native=m.group(2)
        else:
            row=unique_json(GODOT.fullmatch(line).group(2))
            require(native is not None and row["snapshot"]==native,"Geometry not bound to preceding same-PID native snapshot")
            current=row
    require(current is not None and current["snapshot"]==native,"No current same-PID layout receipt")
    return current


def verify(log,name,phase,pid,focus,action):
    require(name in ACTIONS and phase in PHASES,"Unknown phase")
    require(focus["pid"]==pid and action["pid"]==pid and action["name"]==name,"Phase identity mismatch")
    bars=nav.check(focus["windows"],action)
    bar=bars["navigationBars"]["rect"]
    row=latest(log,pid)
    require(set(row)=={"snapshot","viewport","safe","hud","controls"},"Unexpected geometry schema")
    surface,safe=parse_snapshot(row["snapshot"])
    require(0<=surface[0]<surface[2]<=2280 and 0<=surface[1]<surface[3]<=1080,
            "Render surface outside measured display")
    require(0<=safe[0]<safe[2]<=2280 and 0<=safe[1]<safe[3]<=bar[1],"Native safe area overlaps system area")
    c=[max(surface[0],safe[0]),max(surface[1],safe[1]),min(surface[2],safe[2]),min(surface[3],safe[3])]
    expected=[c[i]+(8 if i<2 else -8) if c[i]!=surface[i] else c[i] for i in range(4)]
    require(expected[0]<expected[2] and expected[1]<expected[3],"Empty projected safe area")
    viewport=valid_rect(row["viewport"])
    projected=logical_to_physical(row["safe"],viewport,surface)
    require(contains(expected,projected) and contains(projected,expected),"Projected safe area mismatch")
    hud=logical_to_physical(row["hud"],viewport,surface)
    require(contains(expected,hud),"HUD outside safe area")
    controls=row["controls"]
    require(isinstance(controls,dict) and {"end_turn_button","menu_button","objective_button"}<=set(controls),"Missing essential geometry")
    physical={}
    for key,rect in controls.items():
        valid_rect(rect)
        require(rect[2]>=44 and rect[3]>=44,"Undersized control: "+key)
        mapped=logical_to_physical(rect,viewport,surface)
        require(contains(hud,mapped) and contains(expected,mapped),"Control outside actual safe HUD: "+key)
        physical[key]=mapped
    pending=ACTIONS[name][PHASES.index(phase)]
    require(("order_cancel" in physical)==pending,"Unexpected cancel visibility at "+name+" "+phase)
    if name=="end_initial" and phase=="dispatch":
        x,y=action["physical"]
        require(contains(physical["end_turn_button"],[x,y,x,y]),"End-turn touch outside actual control")
    return {"pid":pid,"name":name,"phase":phase,"cancel_visible":pending,
            "native_snapshot":row["snapshot"],"controls":physical,
            "minimum_margin_px":min(bar[1]-b[3] for b in physical.values())}


def capture(root,name,phase,pid,focus,action,log):
    folder=Path(root)/"safe-action-phases"
    folder.mkdir(exist_ok=True)
    path=folder/f"{name}-{phase}.log"
    # Preserve evidence even on failure, never overwrite an existing phase.
    with path.open("x") as f:f.write(log+"\n")
    return verify(log,name,phase,pid,focus,action)


def audit(root):
    root=Path(root)
    receipt=unique_json((root/"pending-order-receipt.json").read_bytes())
    require(receipt["schema"]==7 and receipt["status"]=="PASS","Canonical pending trial not approved")
    folder=root/"safe-action-phases"
    expected={f"{n}-{p}.log" for n in ACTIONS for p in PHASES}
    require({p.name for p in folder.iterdir()}==expected,"Wrong safe-action archive inventory")
    prior={}
    reports={}
    for name in ACTIONS:
        action=unique_json((root/f"{name}-tap.json").read_bytes())
        pid=receipt["cold_pid"] if name in ("unselected_b_dest","restage_b","confirm_b") else receipt["original_pid"]
        for phase in PHASES:
            focus_path=root/f"focus-tap-{name}-{phase}.json"
            path=folder/f"{name}-{phase}.log"
            raw=path.read_bytes()
            log=raw.decode("utf-8")
            lines=relevant(log,pid)
            # Logs are cumulative for that PID, and visibility alternates.
            # Do not accept an earlier snapshot copied into a later phase.
            previous=prior.get(pid,[])
            require(lines[:len(previous)]==previous,"Nonmonotonic same-PID layout history")
            report=verify(log,name,phase,pid,unique_json(focus_path.read_bytes()),action)
            prior[pid]=lines
            reports[f"{name}-{phase}"]={**report,"log_sha256":sha(raw),"focus_sha256":sha(focus_path.read_bytes())}
    return {"status":"PASS","scope":"sampled tactical action geometry, emulator only",
            "phases":len(reports),"records":reports,"continuous_ui_certified":False,
            "all_menus_certified":False,"physical_arm64_certified":False,"production_approved":False}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,required=True)
    print(json.dumps(audit(p.parse_args().root),indent=2))
