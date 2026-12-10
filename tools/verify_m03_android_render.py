"""Verify actual Android QA package receipts and decoded render evidence."""
import argparse
import hashlib
import json
from pathlib import Path
from review_m03_cross_proof import action_delta, need
from review_m03_material_delta import native_frame_rgb

NAMES={"healthy","navigate","stopped","attack","attack-restored","bullet",
       "bullet-restored","explosive","explosive-restored","critical","sinking",
       "sunk","repaired","tactical6","tactical8"}
RESTORES=("stopped","attack-restored","bullet-restored","explosive-restored","repaired")

INVENTORY={6:(42,1332,28,996),8:(53,1532,39,1168),13:(345,6496,297,5900)}
COUNT_KEYS=("allocated_meshes","allocated_triangles","visible_meshes","visible_triangles")
INPUT_SCOPE="programmatic Godot button signals; no physical or adb touch claim"

def validate_receipt(r):
    need(r["schema"]==1 and r["revision"]=="1.39" and r["runtime_os"]=="Android"
         and r["android_feature"] is True and r["physical_phone"] is False
         and r["failures"]==[],"Android runtime receipt")
    need(r["input"]==INPUT_SCOPE,"input scope must not claim physical touch")
    need(r["engine"]["major"]==4 and r["engine"]["minor"]==3,"Godot 4.3")
    need(r["configured_mobile_renderer"]=="gl_compatibility" and r["frame_size"]==[900,650],
         "renderer configuration")
    rows=r["workloads"]
    need(len(rows)==27 and all(type(x["faction"]) is int and type(x["lod"]) is int for x in rows)
         and {(x["faction"],x["lod"]) for x in rows}==
         {(f,l) for f in range(-1,8) for l in (6,8,13)},"Android variant inventory")
    for row in rows:
        values=tuple(row[k] for k in COUNT_KEYS)
        need(all(type(v) is int for v in values) and values==INVENTORY[row["lod"]],
             "Android exact four-field native budget")
    need(set(r["frames"])=={name+".png" for name in NAMES},"frame inventory")


def validate_pixels(frames):
    need(set(frames)==NAMES and len({len(f) for f in frames.values()})==1,"decoded frame inventory")
    baseline=frames["healthy"]
    for name in RESTORES:
        need(frames[name]==baseline,"nonexact Android restoration "+name)
    differences={name:action_delta(baseline,frames[name]) for name in
                 ("navigate","attack","bullet","explosive","critical","sinking","sunk","tactical6","tactical8")}
    need(all(v>0 for v in differences.values()),"missing actual render changes")
    need(action_delta(frames["bullet"],frames["explosive"])>0,"indistinct impacts")
    need(action_delta(frames["tactical6"],frames["tactical8"])>0,"indistinct tactical LODs")
    return differences


def audit(folder):
    r=json.loads((folder/"receipt.json").read_text())
    validate_receipt(r)
    files={name+".png" for name in NAMES}
    need(set(r["frames"])==files=={p.name for p in folder.glob("*.png")},"frame inventory")
    frames={}
    for name in files:
        data=(folder/name).read_bytes()
        need(hashlib.sha256(data).hexdigest()==r["frames"][name],"PNG SHA "+name)
        frames[name.removesuffix(".png")]=native_frame_rgb(name,data)
    differences=validate_pixels(frames)
    return dict(revision="1.39",runtime="Android API33 x86_64 emulator",
                physical_phone=False,frames=15,variants=27,exact_restores=5,
                input=r["input"],pixel_deltas=differences)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path)
    args=p.parse_args()
    print(json.dumps(audit(args.folder),sort_keys=True))
    print("PASS M03 Android emulator: 27 exact variant budgets, 15 actual PNGs, five exact restores")
