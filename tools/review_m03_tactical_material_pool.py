"""Independently verify exact tactical fleet raster and resource-count receipt."""
import hashlib
import json
from pathlib import Path
import argparse
from review_m03_cross_proof import action_rgb,need
from review_m01_evidence import png_size

def audit(root):
    r=json.loads((root/"receipt.json").read_text())
    need(r["models"]==36 and r["lod8"]==8 and r["lod6"]==28 and r["revision"]=="1.39","fleet identity")
    need(r["after"]["physical"]<r["before"]["physical"] and r["after"]["all"]<r["before"]["all"] and r["after"]["fx"]==r["before"]["fx"],"resource reduction and FX isolation")
    need(0<r["reused_instances"]<=r["eligible_instances"],"actual reused mesh instances")
    expected={f"phase-{i}-{tag}.png" for i in range(3) for tag in ("before","pooled")}
    need(set(r["frames"])==expected=={p.name for p in root.glob("*.png")},"six actual fleet rasters")
    pixels={}
    for name in expected:
        b=(root/name).read_bytes()
        need(png_size(b)==(1200,800) and hashlib.sha256(b).hexdigest()==r["frames"][name],"actual PNG dimensions and SHA")
        pixels[name]=action_rgb(b)
    need(len(r["phases"])==3,"three observed phases")
    for i,row in enumerate(r["phases"]):
        need(row["phase"]==i and row["exact_rgb"] is True and pixels[f"phase-{i}-before.png"]==pixels[f"phase-{i}-pooled.png"],"exact decoded fleet pixels")
        need(all(type(row[k]) is int and row[k]>0 for k in ("before_draw_calls","after_draw_calls")),"actual renderer call receipt")
    need(len({hashlib.sha256(pixels[f"phase-{i}-before.png"]).hexdigest() for i in range(3)})==3,"distinct actual animation/damage frames")
    return dict(revision=r["revision"],models=r["models"],physical_before=r["before"]["physical"],physical_after=r["after"]["physical"],all_before=r["before"]["all"],all_after=r["after"]["all"],fx=r["after"]["fx"],exact_pairs=3,draw_calls=[(p["before_draw_calls"],p["after_draw_calls"]) for p in r["phases"]],reused_instances=r["reused_instances"],sharing_us=r["sharing_us"],scope=r["scope"])
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("root",type=Path);a=p.parse_args()
    print(json.dumps(audit(a.root),sort_keys=True))
    print("PASS independent M03 tactical material pool raster audit")
