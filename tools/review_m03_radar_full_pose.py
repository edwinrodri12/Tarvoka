"""Verify full-ship radar causality without relaxing the global raster contracts.

The causal comparisons use both equivalent finishes on each actor instance.
A moving radar occupies different projected rectangles in the two action poses.
Only their union is excluded from the strict external contrast comparison.
"""
import argparse
import json
from pathlib import Path
from review_m03_causal_locality import MODES, WIDTH, HEIGHT, verify_case, rectangle
from review_m03_cross_proof import need, sha, commit
from review_m03_material_delta import native_frame_rgb, receipts

CASES = {(f, 0) for f in range(-1, 8)} | {(0, i) for i in (1, 2, 3)}
POSES = ("idle", "move", "attack", "sink_half")
ART = "scripts/ui/M03CorvetteV1.gd"
TEST = "tests/test_m03_radar_full_pose.gd"
PREFIX = "build/qa/m03-radar-full-pose/"

def support_comparison(old0, old1, new0, new1, region0, region1):
    length = WIDTH*HEIGHT*3
    need(all(len(frame)==length for frame in (old0,old1,new0,new1)), "full frame RGB size")
    boxes = (rectangle(region0,WIDTH,HEIGHT), rectangle(region1,WIDTH,HEIGHT))
    result = dict(old_support=0,new_support=0,mask_xor=0,outside_xor=0,
                  outside_signed_delta_over_3=0,outside_old_support=0,
                  outside_new_support=0,inside_xor=0)
    stride = WIDTH*3
    for y in range(HEIGHT):
        offset=y*stride
        a,b,c,d=(frame[offset:offset+stride] for frame in (old0,old1,new0,new1))
        if a==b and c==d:
            continue
        for i in range(0,stride,3):
            old=(b[i]-a[i],b[i+1]-a[i+1],b[i+2]-a[i+2])
            new=(d[i]-c[i],d[i+1]-c[i+1],d[i+2]-c[i+2])
            om=max(map(abs,old))>3
            nm=max(map(abs,new))>3
            result["old_support"]+=int(om)
            result["new_support"]+=int(nm)
            result["mask_xor"]+=int(om!=nm)
            x=i//3
            inside=any(x0<=x<x1 and y0<=y<y1 for x0,y0,x1,y1 in boxes)
            if inside:
                result["inside_xor"]+=int(om!=nm)
            else:
                result["outside_xor"]+=int(om!=nm)
                result["outside_old_support"]+=int(om)
                result["outside_new_support"]+=int(nm)
                result["outside_signed_delta_over_3"]+=int(max(abs(old[j]-new[j]) for j in range(3))>3)
    need(result["outside_old_support"]>0 and result["outside_new_support"]>0,"missing contrast or action outside radar")
    need(result["outside_xor"]==0 and result["outside_signed_delta_over_3"]==0,
         "unexplained contrast or action change outside both radar projections: "+str(result))
    return result

def audit(folder, baseline, expected_checkout):
    need(commit(expected_checkout) and (folder/"checkout.txt").read_text().strip()==expected_checkout,"checkout mismatch")
    source=receipts((folder/"source-sha256.txt").read_bytes())
    need(source=={str(baseline):sha(baseline.read_bytes()),ART:sha(Path(ART).read_bytes()),TEST:sha(Path(TEST).read_bytes())},"source mismatch")
    need(source[str(baseline)]!=source[ART],"identical art sources")
    report=json.loads((folder/"stability.json").read_text())
    rows=report["records"]
    need(report["threshold_rgb"]==3 and len(rows)==len(CASES),"wrong pose inventory")
    need(all(type(r["faction"]) is int and type(r["angle"]) is int for r in rows),"invalid case keys")
    need({(r["faction"],r["angle"]) for r in rows}==CASES,"wrong pose cases")
    names={f"{f}_{i}_{m}.png" for f,i in CASES for m in MODES}
    hashes=receipts((folder/"raster-sha256.txt").read_bytes())
    need(set(hashes)=={PREFIX+n for n in names|{"stability.json"}},"wrong receipt inventory")
    need({p.name for p in folder.glob("*.png")}==names,"wrong PNG inventory")
    need(all(sha((folder/n).read_bytes())==hashes[PREFIX+n] for n in names|{"stability.json"}),"PNG/report hash mismatch")
    frames={}
    regions={}
    locality=[]
    for row in rows:
        f,i=row["faction"],row["angle"]
        stem=f"{f}_{i}_"
        need(row["prefix"]==stem and row["pose"]==POSES[i],"wrong pose identity")
        frame={m:native_frame_rgb(stem+m+".png",(folder/(stem+m+".png")).read_bytes()) for m in MODES}
        locality.append(verify_case(row,frame))
        frames[f,i]=frame
        regions[f,i]=row["region"]
    comparisons=[]
    for target in [(f,0) for f in range(1,8)]+[(0,i) for i in (1,2,3)]:
        anchor=(0,0)
        a,b=frames[anchor],frames[target]
        for side,old,new in (("baseline_instance","baseline","baseline_uv"),("candidate_instance","candidate_original","candidate")):
            try:
                stats=support_comparison(a[old],b[old],a[new],b[new],regions[anchor],regions[target])
            except ValueError as error:
                raise ValueError(f"{target} {side}: {error}") from error
            comparisons.append(dict(faction=target[0],pose=POSES[target[1]],side=side,**stats))
    return dict(checkout=expected_checkout,frames=len(names),same_instance_checks=24,
                exact_restorations=24,locality=locality,comparisons=comparisons,
                scope="strict external support and signed contrast outside projected radar union")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path)
    p.add_argument("baseline",type=Path)
    p.add_argument("checkout")
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    result=audit(a.folder,a.baseline,a.checkout)
    a.output.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
    print("PASS independent full-pose radar: 72 decoded PNGs, 24 exact restorations and 20 strict external support comparisons")

if __name__=="__main__":
    main()
