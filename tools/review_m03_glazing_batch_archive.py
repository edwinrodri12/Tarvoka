"""Verify exact tactical glazing archive evidence without rendering or deploying."""
import argparse
import hashlib
import json
from pathlib import Path
from review_m03_cross_proof import read_zip, receipt, success_log, need
from review_m07_cross_proof import opaque_rgb_sha
from review_m01_evidence import _png_scanlines

KEYS={(a,p) for a in range(2) for p in range(3)}
KINDS=("baseline","repeat","batched")
FRAMES={f"{k}-{a}-{p}.png" for k in KINDS for a,p in KEYS}
ART="scripts/ui/M03CorvetteV1.gd"
DIAG="tests/diagnose_m03_tactical_glazing_batch.gd"
HOST="scripts/ui/BattleTerrain3D.gd"
TACTICAL="tests/test_m03_tactical_v1.gd"
BOARD={"tactical-board/fleet.png","tactical-board/combat.png"}

def sha(data):
    return hashlib.sha256(data).hexdigest()

def audit_receipt(doc):
    expected={"models":36,"lod8":8,"lod6":28,"glazing_source_meshes":180,"glazing_batches":36,"mesh_instances_removed":144}
    need(doc["revision"]=="1.39" and all(type(doc.get(k)) is int and doc[k]==v for k,v in expected.items()),"exact fleet identity")
    need(all(doc.get(k) is True for k in ("candidate_pass","control_stable","exact_raster_parity","draw_calls_reduced_all_cases")),"candidate not approved")
    need(type(doc["batch_us_including_inventory_checks"]) is int and doc["batch_us_including_inventory_checks"]>0,"invalid construction timing")
    need(isinstance(doc["cases"],list),"invalid cases")
    rows={}
    for row in doc["cases"]:
        key=(row["angle"],row["phase"])
        need(all(type(x) is int for x in key) and key in KEYS and key not in rows,"duplicate or invalid case")
        before,repeat,after=(row[k] for k in ("before_draw_calls","repeat_draw_calls","batched_draw_calls"))
        need(all(type(x) is int and x>0 for x in (before,repeat,after)) and before==repeat and before-after==144,"actual draw-call contract")
        need(row["repeat_exact"] is True and row["batched_exact"] is True,"reported raster mismatch")
        rows[key]=(before,after)
    need(set(rows)==KEYS,"incomplete camera and phase matrix")
    need(isinstance(doc["frames"],dict) and set(doc["frames"])==FRAMES,"invalid frame manifest")
    return rows

def verify_archive(path, checkout, candidate, source_root=None, rgb_cache=None):
    raw=read_zip(path)
    need(raw["checkout.txt"].decode().strip()==checkout,"source checkout mismatch")
    sources=receipt(raw["source-sha256.txt"])
    need(set(sources)==({ART,DIAG,HOST,TACTICAL} if candidate else {ART,DIAG}),"exact source inventory")
    if source_root is not None:
        for name,h in sources.items():
            need(sha((source_root/name).read_bytes())==h,"source hash mismatch "+name)
    success_log(raw["native.log"],"PASS M03 tactical glazing diagnostic: 36 models, 18 frames")
    doc=json.loads(raw["receipt.json"])
    rows=audit_receipt(doc)
    need({n for n in raw if n.endswith(".png")}==FRAMES|(BOARD if candidate else set()),"unexpected PNG inventory")
    cache={} if rgb_cache is None else rgb_cache
    frames={}
    for name in sorted(FRAMES):
        data=raw[name]
        h=sha(data)
        need(h==doc["frames"][name],"PNG hash mismatch "+name)
        if h not in cache:
            w,hgt,channels,_=_png_scanlines(data)
            need((w,hgt,channels)==(1200,800,3),"unexpected fleet frame dimensions or channels")
            cache[h]=opaque_rgb_sha(data)
        frames[name]={"png_sha256":h,"rgb_sha256":cache[h]}
    for a,p in KEYS:
        values=[frames[f"{k}-{a}-{p}.png"] for k in KINDS]
        need(values[0]==values[1]==values[2],"exact PNG or RGB parity failed")
    board={}
    if candidate:
        success_log(raw["tactical.log"],"PASS M03 tactical: existing role, fleet LOD, two fog viewers, actual water move and combat, two captures")
        for n in sorted(BOARD):
            w,h,_,_=_png_scanlines(raw[n])
            need((w,h)==(900,650),"unexpected tactical board dimensions")
            board[n]={"png_sha256":sha(raw[n]),"rgb_sha256":opaque_rgb_sha(raw[n])}
        need(len({x["rgb_sha256"] for x in board.values()})==2,"identical fleet and combat board images")
    return {"checkout":checkout,"archive_sha256":sha(Path(path).read_bytes()),"source_sha256":sources,"frames":frames,
            "draw_calls":[{"angle":a,"phase":p,"before":rows[a,p][0],"after":rows[a,p][1]} for a,p in sorted(KEYS)],"board_frames":board}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("diagnostic",type=Path)
    parser.add_argument("candidate",type=Path)
    parser.add_argument("--diagnostic-checkout",required=True)
    parser.add_argument("--candidate-checkout",required=True)
    parser.add_argument("--source-root",type=Path,required=True)
    parser.add_argument("--out",type=Path,required=True)
    a=parser.parse_args()
    cache={}
    first=verify_archive(a.diagnostic,a.diagnostic_checkout,False,rgb_cache=cache)
    second=verify_archive(a.candidate,a.candidate_checkout,True,source_root=a.source_root,rgb_cache=cache)
    need(first["frames"]==second["frames"] and first["draw_calls"]==second["draw_calls"],"independent candidate runs diverge")
    report={"scope":"software renderer and actual native board only, not Android device FPS","revision":"1.39",
            "exact_frames_per_run":18,"exact_cross_run_frames":18,"verified_unique_fleet_rgb_frames":len(cache),
            "draw_calls_saved_each_case":144,"diagnostic":first,"candidate":second}
    a.out.write_text(json.dumps(report,sort_keys=True,indent=2)+"\n")
    print("PASS M03 glazing exact cross archive: 36 fleet PNGs, two board PNGs, six cases, 144 fewer calls")

if __name__=="__main__":
    main()
