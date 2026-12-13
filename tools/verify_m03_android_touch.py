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
RESTORES={"stopped","attack-restored","bullet-restored","explosive-restored","repaired","reset"}
CHANGED={"navigate","attack","bullet","explosive","sinking","sunk"}
NAMES={"healthy"}|RESTORES|CHANGED

COUNTS={6:(42,1332,28,996),8:(53,1532,39,1168),13:(345,6496,297,5900)}
COUNT_KEYS=("allocated_meshes","allocated_triangles","visible_meshes","visible_triangles")
INPUT_SCOPE="ADB emulator taps through Android and Godot input; deterministic preview phase stepping"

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

def validate_receipt(r, *, input_scope=INPUT_SCOPE, names=NAMES):
    need(r["schema"]==1 and r["revision"]=="1.39" and r["runtime_os"]=="Android"
         and r["android_feature"] is True and r["physical_phone"] is False and r["failures"]==[],
         "actual Android runtime receipt")
    need(r["input"]==input_scope and r["frame_size"]==[900,650],"input scope or framebuffer dimensions")
    need(r["pressed_labels"]==STEPS and len(r["touches"])==11,"native button inventory")
    rows=r["workloads"]
    need(len(rows)==27 and all(type(x["faction"]) is int and type(x["lod"]) is int for x in rows)
         and {(x["faction"],x["lod"]) for x in rows}=={(f,l) for f in range(-1,8) for l in (6,8,13)},"variant inventory")
    for row in rows:
        counts=tuple(row[k] for k in COUNT_KEYS)
        need(all(type(v) is int for v in counts) and counts==COUNTS[row["lod"]],"exact four-field native budget")
    need(set(r["frames"])=={n+".png" for n in names},"frame inventory")

def audit(root):
    r=json.loads((root/"runtime/receipt.json").read_text())
    validate_receipt(r)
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
                adb_taps=11,screen_touch_events=22,buttons=8,frames=13,exact_restores=6,
                phase_stepping="deterministic",pixel_deltas=differences)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    a=p.parse_args()
    print(json.dumps(audit(a.root),sort_keys=True))
    print("PASS M03 Android emulator ADB touch: eleven taps, 22 native touch events, eight buttons, 13 renders and six exact restores")
