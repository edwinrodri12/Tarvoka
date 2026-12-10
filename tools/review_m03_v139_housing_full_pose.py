"""Independent full-ship two-housing causal and geometry raster contract.

The original global mask contract remains unchanged.  Signed external
residuals may only be attributed to rebuild variation if both
equivalent-finish controls reproduce exactly the same signed pixels.
"""
import argparse
import json
from pathlib import Path
from review_m03_cross_proof import need, commit, sha
from review_m03_material_delta import native_frame_rgb, receipts
from review_m03_service_housing_diagnosis import metrics, rectangle

WIDTH, HEIGHT = 900, 650
MODES = ("baseline", "baseline_uv", "baseline_restored", "candidate",
         "candidate_original", "candidate_restored")
SHAPES = ("shape_baseline", "shape_candidate", "shape_restored")
POSES = ("idle", "move", "attack", "sink_half", "orbit_0", "orbit_1",
         "orbit_2", "orbit_3", "inspection_aft")
CASES = {(f, 0) for f in range(-1, 8)} | {(0, i) for i in range(1, 9)}
ART = "scripts/ui/M03CorvetteV1.gd"
TEST = "tests/test_m03_v139_housing_full_pose.gd"
PREFIX = "build/qa/m03-v139-housing-full-pose/"


def external_residual(a, b, regions, width=WIDTH, height=HEIGHT):
    need(len(a) == len(b) == width*height*3, "RGB size")
    boxes = [rectangle(r, width, height) for r in regions]
    residual = {}
    stride = width*3
    for y in range(height):
        start = y*stride
        old, new = a[start:start+stride], b[start:start+stride]
        if old == new:
            continue
        for i in range(0, stride, 3):
            d = tuple(new[i+j]-old[i+j] for j in range(3))
            if max(map(abs, d)) <= 3:
                continue
            x = i//3
            if not any(x0 <= x < x1 and y0 <= y < y1 for x0,y0,x1,y1 in boxes):
                residual[x,y] = d
    return residual


def contrast(a,b,c,d,regions,width=WIDTH,height=HEIGHT):
    need(all(len(f)==width*height*3 for f in (a,b,c,d)), "RGB size")
    boxes = [rectangle(r,width,height) for r in regions]
    result = dict(outside_old=0,outside_new=0,outside_xor=0,
                  outside_signed_delta_over_3=0,inside_xor=0)
    stride = width*3
    for y in range(height):
        off=y*stride
        p,q,r,s=(f[off:off+stride] for f in (a,b,c,d))
        if p==q and r==s:
            continue
        for i in range(0,stride,3):
            old=tuple(q[i+j]-p[i+j] for j in range(3))
            new=tuple(s[i+j]-r[i+j] for j in range(3))
            om=max(map(abs,old))>3
            nm=max(map(abs,new))>3
            x=i//3
            if any(x0<=x<x1 and y0<=y<y1 for x0,y0,x1,y1 in boxes):
                result["inside_xor"]+=int(om!=nm)
                continue
            result["outside_old"]+=int(om)
            result["outside_new"]+=int(nm)
            result["outside_xor"]+=int(om!=nm)
            result["outside_signed_delta_over_3"]+=int(max(abs(old[j]-new[j]) for j in range(3))>3)
    need(result["outside_old"]>0 and result["outside_new"]>0,
         "missing external contrast")
    need(result["outside_xor"]==0 and result["outside_signed_delta_over_3"]==0,
         "external contrast changed: "+str(result))
    return result


def physical_mask_inventory(frame,width=WIDTH,height=HEIGHT):
    """Require the exact opaque unshaded foreground and actual background."""
    need(len(frame)==width*height*3,"physical RGB size")
    background=bytes((38,58,72))
    white=bytes((255,255,255))
    need(frame[:3]==background,"physical background")
    foreground=0
    for i in range(0,len(frame),3):
        pixel=frame[i:i+3]
        need(pixel==background or pixel==white,"unexpected physical mask color")
        foreground+=int(pixel==white)
    need(0<foreground<width*height,"empty or full physical mask")
    return foreground


def verify_case(row, frames, width=WIDTH,height=HEIGHT):
    expected=set(MODES)|(set(SHAPES) if row["angle"]>=4 else set())
    need(set(frames)==expected, "frame modes")
    need(row["triangles_per_body"]==60 and row["protected_parts"]==18,
         "geometry inventory")
    regions=[row["left_region"],row["right_region"]]
    a,b,r,c,d,s=(frames[m] for m in MODES)
    for key,first,second in (("forward",a,b),("reverse",c,d)):
        value,outside=metrics(first,second,regions,width,height)
        need(value==row[key] and value["over_3"]>0 and outside==0,
             "same-instance intervention escaped or invisible")
    for key,first,second in (("restored",a,r),("candidate_restored",c,s)):
        value,_=metrics(first,second,regions,width,height)
        need(value==row[key] and value["exact"],"exact restore failed")
    cross,outside=metrics(a,c,regions,width,height)
    need(cross==row["cross"] and outside==row["outside_cross"],"cross receipt")
    x=external_residual(a,c,regions,width,height)
    y=external_residual(a,d,regions,width,height)
    z=external_residual(b,c,regions,width,height)
    need(len(y)==row["old_control_outside"] and len(z)==row["new_control_outside"],
         "equivalent-finish counts")
    need(x==y==z,"unexplained external signed residual")
    if row["angle"]>=4:
        need(physical_mask_inventory(frames["shape_baseline"],width,height)==physical_mask_inventory(frames["shape_candidate"],width,height),"physical foreground count")
        value,_=metrics(frames["shape_baseline"],frames["shape_candidate"],regions,width,height)
        need(value==row["geometry_mask"] and value["exact"],"physical mask differs")
        need(frames["shape_restored"]==c,"physical mask material restore failed")
    else:
        need(row["geometry_mask"]=={},"unexpected mask receipt")
    return dict(faction=row["faction"],pose=row["pose"],outside_residuals=len(x),
                forward=row["forward"],reverse=row["reverse"],physical_mask=row["angle"]>=4)


def audit(folder,baseline,checkout):
    need(commit(checkout) and (folder/"checkout.txt").read_text().strip()==checkout,"checkout")
    source=receipts((folder/"source-sha256.txt").read_bytes())
    need(source=={str(baseline):sha(baseline.read_bytes()),
                  ART:sha(Path(ART).read_bytes()),TEST:sha(Path(TEST).read_bytes())},"source")
    need(source[str(baseline)]!=source[ART],"identical sources")
    report=json.loads((folder/"stability.json").read_text())
    rows=report["records"]
    need(report["threshold_rgb"]==3 and len(rows)==len(CASES),"case count")
    need(all(type(r["faction"]) is int and type(r["angle"]) is int for r in rows),"case type")
    need({(r["faction"],r["angle"]) for r in rows}==CASES,"case inventory")
    names={f"{f}_{i}_{m}.png" for f,i in CASES for m in
           (MODES+SHAPES if i>=4 else MODES)}
    hashes=receipts((folder/"raster-sha256.txt").read_bytes())
    need(len(names)==117 and set(hashes)=={PREFIX+n for n in names|{"stability.json"}},"hash inventory")
    need({p.name for p in folder.glob("*.png")}==names,"PNG inventory")
    need(all(sha((folder/n).read_bytes())==hashes[PREFIX+n] for n in names|{"stability.json"}),"hash")
    frames,regions,results={},{},[]
    for row in rows:
        f,i=row["faction"],row["angle"]
        stem=f"{f}_{i}_"
        need(row["prefix"]==stem and row["pose"]==POSES[i],"pose identity")
        frame={m:native_frame_rgb(stem+m+".png",(folder/(stem+m+".png")).read_bytes())
               for m in (MODES+SHAPES if i>=4 else MODES)}
        results.append(verify_case(row,frame))
        if i<4:
            frames[f,i]={m:frame[m] for m in MODES}
            regions[f,i]=[row["left_region"],row["right_region"]]
    comparisons=[]
    for target in [(f,0) for f in range(1,8)]+[(0,i) for i in (1,2,3)]:
        a,b=frames[0,0],frames[target]
        for side,old,new in (("baseline","baseline","baseline_uv"),
                             ("candidate","candidate_original","candidate")):
            value=contrast(a[old],b[old],a[new],b[new],
                           regions[0,0]+regions[target])
            comparisons.append(dict(faction=target[0],pose=POSES[target[1]],side=side,**value))
    return dict(checkout=checkout,frames=117,interventions=34,exact_restores=34,
                physical_masks=5,locality=results,comparisons=comparisons)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("folder",type=Path)
    p.add_argument("baseline",type=Path)
    p.add_argument("checkout")
    p.add_argument("--output",type=Path,required=True)
    a=p.parse_args()
    result=audit(a.folder,a.baseline,a.checkout)
    a.output.write_text(json.dumps(result,indent=2,sort_keys=True)+"\n")
    print("PASS independent M03 V1.39 full pose: 117 rasters, 34 exact restores, five physical masks and 20 strict external contrast comparisons")

if __name__=="__main__":
    main()
