"""Independently bind real Android emulator taps to Godot events and rendered frames."""
import argparse
import hashlib
import json
from pathlib import Path
from review_m03_cross_proof import action_delta, need
from review_m03_material_delta import native_frame_rgb
from review_m01_evidence import png_size

STEPS=["NAVEGAR","DETENER","ATACAR","DETENER","IMPACTO","DETENER","EXPLOSIÓN","DETENER","HUNDIMIENTO","REPARAR","REINICIAR"]
RESTORES={"stopped","attack-restored","bullet-restored","explosive-restored","repaired","reset","attack-auto","bullet-auto","explosive-auto"}
CHANGED={"navigate","attack","bullet","explosive","sinking","sunk"}
NAMES={"healthy"}|RESTORES|CHANGED

from verify_m03_android_touch import (finite, validate_tap, validate_physical_mapping,
                                      validate_receipt)
INPUT_SCOPE="ADB emulator taps through Android and Godot input; natural Godot process clock; no manual phase stepping"

CLOCK_NAMES=("navigate","attack","attack-auto","bullet","bullet-auto","explosive","explosive-auto","sinking","sunk")
CLOCK_STEPS=(0,2,2,4,4,6,6,8,8)

def validate_clock(rows):
    need(isinstance(rows,list) and tuple(x["label"] for x in rows)==CLOCK_NAMES
         and tuple(x["step"] for x in rows)==CLOCK_STEPS,"natural clock inventory")
    need(all(type(x["frame"]) is int and type(x["tick_ms"]) is int and finite(x["phase"]) and 0<=x["phase"]<=1 for x in rows),
         "natural clock fields")
    need(all(a["frame"]<b["frame"] and a["tick_ms"]<=b["tick_ms"] for a,b in zip(rows,rows[1:])),
         "natural clock frame order")
    q={x["label"]:x for x in rows}
    need(q["navigate"]["action"]=="move" and q["navigate"]["phase"]>0.02,"natural navigation")
    need(q["attack"]["action"]=="attack" and 0.12<q["attack"]["phase"]<0.42,"natural flash")
    need(q["bullet"]["impact"]=="bullet" and 0.08<=q["bullet"]["phase"]<0.35,"natural bullet phase")
    need(q["explosive"]["impact"]=="explosive" and 0.05<q["explosive"]["phase"]<1,"natural wave phase")
    need(q["attack-auto"]["action"]=="idle" and q["attack-auto"]["playing"] is False
         and q["bullet-auto"]["impact"]==q["explosive-auto"]["impact"]=="","automatic completion")
    need(q["sinking"]["action"]=="sink" and 0.15<=q["sinking"]["phase"]<1
         and q["sunk"]["phase"]==1 and q["sunk"]["playing"] is False,"natural sinking completion")
    return {k:{"frames":q[b]["frame"]-q[a]["frame"],"elapsed_ms":q[b]["tick_ms"]-q[a]["tick_ms"]}
            for k,a,b in (("attack","attack","attack-auto"),("bullet","bullet","bullet-auto"),
                          ("explosive","explosive","explosive-auto"),("sink","sinking","sunk"))}

def audit(root):
    r=json.loads((root/"runtime/receipt.json").read_text())
    validate_receipt(r,input_scope=INPUT_SCOPE,names=NAMES)
    clock=validate_clock(r['clock'])
    taps=[tuple(map(int,l.split())) for l in (root/"adb-taps.txt").read_text().splitlines()]
    need(len(taps)==11,"ADB taps")
    need({p.name for p in (root/"runtime").glob("*.png")}==set(r["frames"]),"PNG inventory")
    for i,row in enumerate(r["touches"]):
        request=json.loads((root/"requests"/f"step_{i:02d}.json").read_text())
        screenshot=(root/"requests"/f"step-{i}-screen.png").read_bytes()
        validate_tap(row,request,taps[i],png_size(screenshot),i)
        validate_physical_mapping(row)
    frames={}
    for name in NAMES:
        data=(root/"runtime"/(name+".png")).read_bytes()
        need(hashlib.sha256(data).hexdigest()==r["frames"][name+".png"],"PNG SHA")
        frames[name]=native_frame_rgb(name+".png",data)
    for name in RESTORES:
        need(frames[name]==frames["healthy"],"exact restoration "+name)
    differences={n:action_delta(frames["healthy"],frames[n]) for n in sorted(CHANGED)}
    need(all(v>0 for v in differences.values()),"actual changes")
    need(action_delta(frames["bullet"],frames["explosive"])>0,"distinct impacts")
    return dict(runtime="Android API33 x86_64 emulator",revision="1.39",physical_phone=False,
                adb_taps=11,screen_touch_events=22,buttons=8,frames=16,exact_restores=9,
                phase_stepping="natural",clock_observation=clock,pixel_deltas=differences)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    a=p.parse_args()
    print(json.dumps(audit(a.root),sort_keys=True))
    print("PASS M03 Android natural clock: 11 ADB taps, 22 native touch events, 16 actual renders, nine exact restores and automatic animation completion")
