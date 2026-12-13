"""Independent receipt audit: real ADB touches on M03 immersive battle board."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from review_m03_cross_proof import action_rgb, action_delta, need
from review_m01_evidence import png_size

LABELS=["select","preview-move","cancel","preview-move-again","confirm-move","preview-attack","confirm-attack"]
CELLS=[[2,2],[3,2],[-1,-1],[3,2],[3,2],[4,2],[4,2]]
FRAMES={"initial","preview","canceled","moved","defeated"}
SCOPE="ADB taps on actual immersive battle map and cancel HUD; natural animation clock; independent Session references only"

def audit(root, revision="1.39"):
    need(isinstance(revision,str) and re.fullmatch(r"[0-9]+\.[0-9]+",revision) is not None,"expected authored revision")
    r=json.loads((root/"runtime/receipt.json").read_text())
    need(r["schema"]==1 and r["revision"]==revision and r["runtime_os"]=="Android" and r["android_feature"] is True and r["physical_phone"] is False and r["failures"]==[] and r["scope"]==SCOPE,"actual Android live input scope")
    rows=r["touches"]
    taps=[tuple(map(int,x.split())) for x in (root/"adb-taps.txt").read_text().splitlines()]
    need(len(rows)==len(taps)==7,"seven actual taps")
    for i,(row,tap) in enumerate(zip(rows,taps)):
        req=json.loads((root/"requests"/f"step_{i:02d}.json").read_text())
        need({k:v for k,v in row.items() if k not in ("events","gui","cancel_signals","after")}==req,"request identity")
        need(row["index"]==i and row["label"]==LABELS[i] and row["cell"]==CELLS[i] and tap==(i,row["x"],row["y"]),"requested cell and physical tap identity")
        width,height=png_size((root/"requests"/f"step-{i}-screen.png").read_bytes())
        need(row["screen"]==[width,height] and width>height,"device screenshot")
        vx,vy,vw,vh=row["viewport"]
        sx,sy=row["scale"]
        lx,ly=row["logical"]
        bx,by,bw,bh=row["bounds"]
        need(sx>0 and sy>0 and abs(sx-sy)<.01 and abs(vw*sx-width)<1 and abs(vh*sy-height)<1,"fullscreen mapping")
        need(bx<=lx<bx+bw and by<=ly<by+bh and 0<=row["x"]<width and 0<=row["y"]<height and abs((lx-vx)*sx-row["x"])<=1 and abs((ly-vy)*sy-row["y"])<=1,"logical target inside actual bounds")
        events=row["events"]
        need(len(events)==2 and events[0]["pressed"] is True and events[1]["pressed"] is False and events[0]["index"]==events[1]["index"],"native touch pair")
        for e in events:
            need(e["canceled"] is False and abs((e["x"]-vx)*sx-row["x"])<=2 and abs((e["y"]-vy)*sy-row["y"])<=2,"native event physical mapping")
        gui=row["gui"]
        if i==2:
            need(gui==[] and row["cancel_signals"]==1,"one actual HUD cancellation")
        else:
            need(len(gui)==2 and row["cancel_signals"]==0 and row["after"]==gui[1]["snapshot"],"actual map GUI input and post-release state")
            for e,g in zip(events,gui):
                need(g["pressed"] is e["pressed"] and g["index"]==e["index"] and g["canceled"] is False and g["cell"]==CELLS[i],"actual GUI picked expected cell")
                need(abs((g["x"]-vx)*sx-row["x"])<=2 and abs((g["y"]-vy)*sy-row["y"])<=2,"GUI event physical mapping")
        state=row["after"]
        need(state["hidden_omitted"] is True and state["revision"]==revision,"actual public M03 identity")
        if i==0:
            need(state["baseline"] is True and state["selected"]=="a" and state["pending"]=="","selection only")
        elif i in (1,3):
            need(state["baseline"] is True and state["pending"]=="move" and state["pending_cell"]==[3,2] and state["moves"]==0,"read-only move preview")
        elif i==2:
            need(state["baseline"] is True and state["pending"]=="" and state["moves"]==0,"cancel read-only")
        elif i==4:
            need(state["moved"] is True and state["pending"]=="" and state["moves"]==1,"exact movement commit")
        elif i==5:
            need(state["moved"] is True and state["pending"]=="attack" and state["pending_cell"]==[4,2] and state["pending_target"]=="b" and state["attacks"]==0,"read-only attack preview")
        else:
            need(state["combat"] is True and state["pending"]=="" and state["attacks"]==1 and state["wrecks"]==1 and state["wreck_node"] is True and state["target_visible"] is False,"exact combat commit and separate wreck")
    obs=r["observations"]
    final=obs["final"]
    need(obs["move_completed"] is True and obs["combat_completed"] is True and obs["disconnected"] is True and final["combat"] is True and final["target_visible"] is False and final["wreck_node"] is False and final["wrecks"]==0 and final["moves"]==0 and final["attacks"]==0 and final["pending"]=="" and final["hidden_omitted"] is True and final["revision"]==revision,"natural completion and disconnect")
    expected={n+".png" for n in FRAMES}
    need(set(r["frames"])==expected=={p.name for p in (root/"runtime").glob("*.png")},"raster inventory")
    rgb={}
    sizes=[]
    for n in sorted(FRAMES):
        data=(root/"runtime"/(n+".png")).read_bytes()
        record=r["frames"][n+".png"]
        size=png_size(data)
        need(list(size)==record["size"] and hashlib.sha256(data).hexdigest()==record["sha256"],"actual raster size and SHA")
        sizes.append(size)
        rgb[n]=action_rgb(data)
    need(len(set(sizes))==1,"unchanged actual viewport dimensions")
    changes={n:action_delta(rgb[a],rgb[b]) for n,a,b in (("preview","initial","preview"),("move","canceled","moved"),("defeat","moved","defeated"))}
    need(all(n>0 for n in changes.values()),"distinct actual map rasters")
    return dict(revision=revision,physical_phone=False,scope=SCOPE,taps=7,native_events=14,gui_events=12,cancel_signals=1,frames=5,pixel_deltas=changes,observations=obs)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("--revision",default="1.39",help="expected revision independently derived from source")
    a=p.parse_args()
    print(json.dumps(audit(a.root,a.revision),sort_keys=True))
    print("PASS M03 actual Android immersive board: seven ADB taps, preview/cancel, exact move/combat and natural wreck completion")
