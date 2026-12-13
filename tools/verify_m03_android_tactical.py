"""Independently verify actual Android BattleTerrain3D frame and tactical receipts."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from review_m03_cross_proof import need, action_delta
from review_m03_material_delta import native_frame_rgb

SCOPE="canonical tactical assertions; programmatic Session orders, actual Android BattleTerrain3D renderer; no UI touch claim"
FRAMES={"fleet.png","combat.png"}

def canonical_revision(canonical):
    """Bind evidence to the one authored-model assertion in the canonical source."""
    matches=re.findall(r'get_meta\("m03_art_revision",""\)=="([0-9]+\.[0-9]+)"',canonical.read_text())
    need(len(matches)==1,"canonical model revision assertion")
    return matches[0]

def verify_receipt(r,canonical_sha,expected_revision="1.39"):
    need(r["schema"]==1 and r["revision"]==expected_revision and r["runtime_os"]=="Android"
         and r["android_feature"] is True and r["physical_phone"] is False and r["failures"]==0,
         "actual Android tactical runtime receipt")
    need(r["scope"]==SCOPE and r["canonical_test_sha256"]==canonical_sha,"canonical tactical scope/source")
    need(set(r["frames"])==FRAMES,"actual battle frame inventory")
    o=r["observations"]
    need(o["fleet_m03_visible"]==11 and o["fleet_m03_lod8"]==8 and o["shared_hull_count"]==1,
         "fleet LOD and shared hull contract")
    need(all(o[k] is True for k in ("dead_omitted","fleet_read_only","water_move_valid","combat_valid","combat_read_only")),
         "actual game rule/read-only contract")
    need(o["fog"]==[dict(viewer=i,visible=1,lod8=1,hidden_omitted=True,read_only=True) for i in (0,1)],
         "both fog viewers exclude hidden enemy")
    units=o["combat_units"]
    need(len(units)==2 and {u["id"] for u in units}=={"attack","target"},"combat unit inventory")
    indexed={u["id"]:u for u in units}
    need(indexed["attack"]["cell"]==[3,2] and indexed["target"]["cell"]==[4,2]
         and all(type(u["hp"]) is int and 0<=u["hp"]<=12 for u in units)
         and indexed["target"]["hp"]<12,"accepted water move and combat damage")
    need(all(type(o[n+"_sampled_colors"]) is int and o[n+"_sampled_colors"]>16 for n in ("fleet","combat")),
         "actual color variety")

def audit(root,canonical):
    canonical_sha=hashlib.sha256(canonical.read_bytes()).hexdigest()
    r=json.loads((root/"runtime/receipt.json").read_text())
    revision=canonical_revision(canonical)
    verify_receipt(r,canonical_sha,revision)
    need({p.name for p in (root/"runtime").glob("*.png")}==FRAMES,"PNG inventory")
    decoded={}
    for name in FRAMES:
        data=(root/"runtime"/name).read_bytes()
        need(hashlib.sha256(data).hexdigest()==r["frames"][name],"PNG SHA")
        decoded[name]=native_frame_rgb(name,data)
    delta=action_delta(decoded["fleet.png"],decoded["combat.png"])
    need(delta>0,"actual fleet and combat rasters differ")
    return dict(runtime="Android API33 x86_64 emulator",physical_phone=False,
                revision=revision,canonical_test_sha256=canonical_sha,frames=2,
                distinct_pixels=delta,observations=r["observations"],scope=SCOPE)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("root",type=Path)
    p.add_argument("canonical",type=Path)
    a=p.parse_args()
    print(json.dumps(audit(a.root,a.canonical),sort_keys=True))
    print("PASS M03 Android tactical: actual fleet, fog, LOD, water movement and combat render evidence")
