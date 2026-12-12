"""Independently bind real Android emulator taps to Godot events and rendered frames."""
import argparse
import hashlib
import json
import math
from pathlib import Path
from review_m03_cross_proof import action_delta, need
from review_m03_material_delta import native_frame_rgb

STEPS=["NAVEGAR","DETENER","ATACAR","DETENER","IMPACTO","DETENER","EXPLOSIÓN","DETENER","HUNDIMIENTO","REPARAR","REINICIAR"]
RESTORES={"stopped","attack-restored","bullet-restored","explosive-restored","repaired","reset"}
CHANGED={"navigate","attack","bullet","explosive","sinking","sunk"}
NAMES={"healthy"}|RESTORES|CHANGED

def audit(root):
    r=json.loads((root/"runtime/receipt.json").read_text())
    need(r["schema"]==1 and r["revision"]=="1.39" and r["runtime_os"]=="Android"
         and r["android_feature"] is True and r["physical_phone"] is False and r["failures"]==[],
         "actual Android runtime receipt")
    need(r["pressed_labels"]==STEPS and len(r["touches"])==11,"native button inventory")
    taps=[tuple(map(int,l.split())) for l in (root/"adb-taps.txt").read_text().splitlines()]
    need(len(taps)==11,"ADB taps")
    for i,(row,label) in enumerate(zip(r["touches"],STEPS)):
        request=json.loads((root/"requests"/f"step_{i:02d}.json").read_text())
        need({k:v for k,v in row.items() if k!="events"}==request,"request identity")
        need(row["index"]==i and row["label"]==label and taps[i]==(i,row["x"],row["y"]),"ADB coordinate identity")
        down,up=row["events"]
        need(down["pressed"] is True and up["pressed"] is False and down["index"]==up["index"],"actual touch down/up")
        x,y,w,h=row["bounds"]
        need(w>0 and h>=44 and all(x<=e["x"]<x+w and y<=e["y"]<y+h for e in (down,up)),"actual touch inside native button")
        vx,vy,vw,vh=row["viewport"]
        sx,sy=row["scale"]
        width,height=row["screen"]
        need(all(type(n) in (int,float) and math.isfinite(n) for n in (vx,vy,vw,vh,sx,sy))
             and vw>0 and vh>0 and sx>0 and sy>0 and abs(sx-sy)<0.01,
             "logical viewport and uniform physical scale")
        need(abs(vw*sx-width)<1 and abs(vh*sy-height)<1,"physical viewport dimensions")
        need(abs((x+w/2-vx)*sx-row["x"])<=1 and abs((y+h/2-vy)*sy-row["y"])<=1,
             "ADB coordinate maps to actual logical button center")
        need(all(abs((e["x"]-vx)*sx-row["x"])<=2 and abs((e["y"]-vy)*sy-row["y"])<=2
                 for e in (down,up)),"native touch maps to actual ADB position")
        screenshot=(root/"requests"/f"step-{i}-screen.png").read_bytes()
        need(screenshot[:8]==b'\x89PNG\r\n\x1a\n' and [int.from_bytes(screenshot[16:20],"big"),int.from_bytes(screenshot[20:24],"big")]==row["screen"],"device screenshot dimensions")
    need(len(r["workloads"])==27 and {(x["faction"],x["lod"]) for x in r["workloads"]}=={(f,l) for f in range(-1,8) for l in (6,8,13)},"variant inventory")
    for row in r["workloads"]:
        need(row["allocated_triangles"]=={6:1332,8:1532,13:6496}[row["lod"]],"triangle budget")
    need(set(r["frames"])=={n+".png" for n in NAMES},"frame inventory")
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
