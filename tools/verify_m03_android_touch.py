"""Independently bind real Android emulator taps to Godot events and rendered frames."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from review_m03_cross_proof import action_delta, need
from review_m03_material_delta import native_frame_rgb
from review_m01_evidence import png_size

STEPS=["NAVEGAR","DETENER","ATACAR","DETENER","IMPACTO","DETENER","EXPLOSIÓN","DETENER","HUNDIMIENTO","REPARAR","REINICIAR"]
RESTORES={"stopped","attack-restored","bullet-restored","explosive-restored","repaired","reset","attack-auto","bullet-auto","explosive-auto"}
CHANGED={"navigate","attack","bullet","explosive","sinking","sunk"}
NAMES={"healthy"}|RESTORES|CHANGED

COUNTS={6:(42,1332,28,996),8:(53,1532,39,1168),13:(345,6496,297,5900)}
COUNT_KEYS=("allocated_meshes","allocated_triangles","visible_meshes","visible_triangles")
INPUT_SCOPE="ADB emulator taps through Android and Godot input; natural Godot process clock; no manual phase stepping"

def finite(v):
    return type(v) in (int,float) and math.isfinite(v)

def validate_tap(row,request,tap,screen,i):
    need(type(i) is int and 0<=i<len(STEPS),"step index")
    need({k:v for k,v in row.items() if k!="events"}==request,"request identity")
    need(row["index"]==i and row["label"]==STEPS[i] and tap==(i,row["x"],row["y"]),"ADB coordinate identity")
    width,height=screen
    need(row["screen"]==[width,height] and width>height and
         type(row["x"]) is int and type(row["y"]) is int and 0<=row["x"]<width and 0<=row["y"]<height,
         "device screenshot dimensions or tap outside display")
    events=row["events"]
    need(isinstance(events,list) and len(events)==2,"exact two native touch events")
    down,up=events
    need(down["pressed"] is True and up["pressed"] is False and
         type(down["index"]) is int and down["index"]>=0 and down["index"]==up["index"],
         "actual touch down/up")
    x,y,w,h=row["bounds"]
    need(all(finite(v) for v in (x,y,w,h)) and w>0 and h>=44 and
         all(finite(e["x"]) and finite(e["y"]) and x<=e["x"]<x+w and y<=e["y"]<y+h for e in events),
         "actual touch inside native button")

def validate_physical_mapping(row):
    x,y,w,h=row["bounds"]
    vx,vy,vw,vh=row["viewport"]
    sx,sy=row["scale"]
    width,height=row["screen"]
    need(all(finite(n) for n in (vx,vy,vw,vh,sx,sy,x,y,w,h))
         and vw>0 and vh>0 and sx>0 and sy>0 and abs(sx-sy)<0.01,
         "logical viewport and uniform physical scale")
    need(abs(vw*sx-width)<1 and abs(vh*sy-height)<1,
         "physical viewport dimensions")
    need(vx<=x+w/2<vx+vw and vy<=y+h/2<vy+vh,
         "logical center outside viewport")
    need(abs((x+w/2-vx)*sx-row["x"])<=1 and abs((y+h/2-vy)*sy-row["y"])<=1,
         "ADB coordinate maps to actual logical button center")
    need(all(abs((e["x"]-vx)*sx-row["x"])<=2 and abs((e["y"]-vy)*sy-row["y"])<=2
             for e in row["events"]),"native touch maps to actual ADB position")

def validate_receipt(r):
    need(r["schema"]==1 and r["revision"]=="1.39" and r["runtime_os"]=="Android"
         and r["android_feature"] is True and r["physical_phone"] is False and r["failures"]==[],
         "actual Android runtime receipt")
    need(r["input"]==INPUT_SCOPE and r["frame_size"]==[900,650],"input scope or framebuffer dimensions")
    need(r["pressed_labels"]==STEPS and len(r["touches"])==11,"native button inventory")
    rows=r["workloads"]
    need(len(rows)==27 and all(type(x["faction"]) is int and type(x["lod"]) is int for x in rows)
         and {(x["faction"],x["lod"]) for x in rows}=={(f,l) for f in range(-1,8) for l in (6,8,13)},"variant inventory")
    for row in rows:
        counts=tuple(row[k] for k in COUNT_KEYS)
        need(all(type(v) is int for v in counts) and counts==COUNTS[row["lod"]],"exact four-field native budget")
    need(set(r["frames"])=={n+".png" for n in NAMES},"frame inventory")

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
    validate_receipt(r)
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
