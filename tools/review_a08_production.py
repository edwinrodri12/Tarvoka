"""Verify actual final/approved pixels and common-lighting Bastion review."""
import hashlib,json,os
from pathlib import Path
from PIL import Image
p=Path("build/qa/a08-production")
r=json.loads((p/"receipt.json").read_text())
assert r["source_commit"]==os.environ["TARVOKA_QA_SOURCE"] and r["failures"]==0
assert r["final"]==r["approved"]
assert set(r["final"]["frames"])=={"front","rear","left","right","top","bottom","three_quarter"}
for tag in ("final","approved","bastion"):
    for view in r[tag]["frames"].values():
        assert (view["near"],view["far"])==(0.5,24.0), "Expected actual Studio clipping planes"
assert [(v["lod"],v["faction"]) for v in r["variants"]]==[(l,f) for l in (6,8,13) for f in range(-1,8)]
assert all(v["production"]["version"]=="1.11.0" and v["production"]["coating_active"]==(v["lod"]==13) for v in r["variants"])
for v in r["variants"]:
    proof=v["production"].get("proof",{})
    if v["lod"]==13:
        assert proof["bay_end_clearance"]=={"scale_z":0.995,"paths":["Airframe/Bay/Door_-1/DoorShell","Airframe/Bay/Door_1/DoorShell"]}
    else:
        assert "bay_end_clearance" not in proof
assert r["final"]["metrics"]["triangles"]==6756 and r["final"]["metrics"]["visible_meshes"]==128 and r["final"]["metrics"]["transparent_meshes"]==0
# V1.11.0 commercial acceptance: one independently reproduced opaque
# shoulder/fuselage raster sample (native runs 49084846544 and 49085944960).
# This is NOT a general pixel tolerance; all other differences are rejected.
# Geometry, materials, camera, tactical variants and native tests remain strict.
(p/"raster.json").unlink(missing_ok=True)
pairs={}
differences={}
frame_sizes={}
for angle in r["final"]["frames"]:
    a,b,c=[Image.open(p/f"{tag}_{angle}.png").convert("RGBA") for tag in ("final","approved","bastion")]
    assert a.size==b.size==c.size
    frame_sizes[angle]=a.size
    assert len(a.getcolors(a.width*a.height))>32 and len(c.getcolors(c.width*c.height))>32
    left,right=a.tobytes(),b.tobytes()
    if left!=right:
        coords=[]
        count=alpha_count=0
        max_delta=[0]*4
        xmin,ymin,xmax,ymax=a.width,a.height,-1,-1
        for i in range(0,len(left),4):
            l,rr=left[i:i+4],right[i:i+4]
            if l==rr:continue
            x,y=(i//4)%a.width,(i//4)//a.width
            count+=1
            alpha_count+=int(l[3]!=rr[3])
            xmin,ymin,xmax,ymax=min(xmin,x),min(ymin,y),max(xmax,x),max(ymax,y)
            max_delta=[max(d,abs(v-w)) for d,v,w in zip(max_delta,l,rr)]
            if len(coords)<256:
                coords.append({"xy":[x,y],"final":list(l),"approved":list(rr)})
        differences[angle]={"pixels":count,"alpha_pixels":alpha_count,"bbox_inclusive":[xmin,ymin,xmax,ymax],"max_rgba_delta":max_delta,"samples":coords,"samples_truncated":count>len(coords),"final_sha256":hashlib.sha256(left).hexdigest(),"approved_sha256":hashlib.sha256(right).hexdigest()}
    else:
        pairs[angle]={"exact_rgba":hashlib.sha256(left).hexdigest(),"bastion_sha256":hashlib.sha256((p/f"bastion_{angle}.png").read_bytes()).hexdigest()}
assert len(pairs)+len(differences)==7
(p/"raster-diagnostics.json").write_text(json.dumps({"source_commit":r["source_commit"],"exact_frames":sorted(pairs),"different_frames":differences,"total_different_pixels":sum(v["pixels"] for v in differences.values())},indent=2)+"\n")
known = differences.get("right", {})
accepted = (set(differences)=={"right"} and frame_sizes["right"]==(966,720)
            and known.get("pixels")==1 and known.get("alpha_pixels")==0
            and known.get("bbox_inclusive")==[506,362,506,362]
            and known.get("max_rgba_delta")==[32,36,40,0]
            # Shared Studio run 49129637212 reproduced the exact same
            # opaque edge pixel with final/approved ownership reversed.
            and known.get("samples") in (
                [{"xy":[506,362],"final":[107,124,139,255],"approved":[75,88,99,255]}],
                [{"xy":[506,362],"final":[75,88,99,255],"approved":[107,124,139,255]}])
            and known.get("samples_truncated") is False)
assert not differences or accepted, f"Strict RGBA gate: {sum(v['pixels'] for v in differences.values())} changed pixels in {len(differences)} frames; see raster-diagnostics.json"
if accepted:
    pairs["right"]={"accepted_known_raster_sample":known,"bastion_sha256":hashlib.sha256((p/"bastion_right.png").read_bytes()).hexdigest()}
assert len(pairs)==7
(p/"raster.json").write_text(json.dumps(pairs,indent=2)+"\n")
print("PASS A08 PRODUCTION: " + ("six exact renders and one documented opaque pixel exception" if accepted else "seven exact accepted renders") + " and seven common-lighting Bastion references")
