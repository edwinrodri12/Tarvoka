"""Independent native four-phase integral art proof, with Bastion reference."""
import argparse
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops
from review_a08_forward_profile import pixel_proof, sheet, self_test

ANGLES=("front","rear","left","right","top","bottom","three_quarter")
MACROS=("nose","canopy","left_fin","right_fin")
TAGS=("before","cold","warm","restored")
DEFAULT=Path("build/qa/a08-integral-bastion-matrix")


def localized(a,b,rects):
    assert len(rects)==4
    delta=ImageChops.difference(a.convert("RGB"),b.convert("RGB"))
    w,h=a.size
    for rect in rects:
        x0,y0,x1,y1=rect
        assert 0<=x0<x1<=w and 0<=y0<y1<=h
        delta.paste((0,0,0),tuple(rect))
    proof=pixel_proof(a.convert("RGB"),b.convert("RGB"))
    proof["outside"]=sum(any(p) for p in delta.getdata())
    return proof


def audit(folder,source):
    r=json.loads((folder/"receipt.json").read_text())
    assert r["source_commit"]==source and r["failures"]==0
    assert set(r["records"])==set(r["macros"])==set(TAGS)
    a,b,c,d=[r["records"][t] for t in TAGS]
    assert a==d and b==c and a["frames"]==b["frames"]
    assert all(r["macros"][t]==r["macros"]["before"] for t in TAGS)
    assert set(r["rects"])==set(ANGLES) and set(r["macros"]["before"])==set(MACROS)
    assert r["cold"]["radial_builds"]==r["warm"]["radial_builds"]==1
    assert r["cold"]["hits"]==0 and r["warm"]["hits"]==1
    p=r["proof"]
    assert p["triangles_added"]==744 and p["mesh_delta"]==0 and p["material_delta"]==1
    assert p["texture_delta"]==4 and p["decoded_texture_bytes_added"]==349520
    am,bm=a["metrics"],b["metrics"]
    assert am["triangles"]==5756 and bm["triangles"]==6500
    changes={"triangles":744,"distinct_override_materials":1,"unique_texture_count":4,"image_payload_bytes":349520,"textured_meshes":3}
    assert set(am)==set(bm)
    for k in am:assert bm[k]==am[k]+changes.get(k,0),(k,am[k],bm[k])
    assert bm["transparent_meshes"]==0
    report={"source_commit":source,"bastion_metrics":r["bastion"]["metrics"],"satin_metrics":am,"integral_metrics":bm,"frames":{},"views":{},"macros":{}}
    for angle in ANGLES+tuple("macro_"+m for m in MACROS):
        names=[f"{tag}_{angle}.png" for tag in TAGS]
        images=[]
        for name in names:
            path=folder/name
            report["frames"][name]=hashlib.sha256(path.read_bytes()).hexdigest()
            with Image.open(path) as im:images.append(im.convert("RGBA"))
        before,cold,warm,restored=images
        assert before.size==cold.size==warm.size==restored.size
        assert cold.tobytes()==warm.tobytes(),(angle,"warm mismatch")
        assert before.tobytes()==restored.tobytes(),(angle,"restore mismatch")
        macro=angle.startswith("macro_")
        change=pixel_proof(before.convert("RGB"),cold.convert("RGB")) if macro else localized(before,cold,r["rects"][angle])
        report["macros" if macro else "views"][angle]={"change":change,"cache_equal":True,"restore_equal":True}
        if macro:
            sheet(folder,"comparison_"+angle,[names[0],names[1]],["A08 satin predecessor","A08 integral"])
        else:
            ref=f"bastion_{angle}.png"
            report["frames"][ref]=hashlib.sha256((folder/ref).read_bytes()).hexdigest()
            sheet(folder,"comparison_"+angle,[ref,names[0],names[1]],["Bastion reference","A08 satin predecessor","A08 integral"])
    assert len(report["frames"])==51
    (folder/"raster.json").write_text(json.dumps(report,indent=2)+"\n")
    for angle,row in report["views"].items():
        assert row["change"]["outside"]==0,(angle,row)
    for angle in ("front","left","right","top","three_quarter"):
        assert report["views"][angle]["change"]["changed"]>0,angle
    for angle,row in report["macros"].items():assert row["change"]["changed"]>0,angle
    print("PASS A08 INTEGRAL REAL MATRIX: 51 source frames, 11 warm equals cold, 11 exact restores, strict four-region locality")


def fixtures():
    self_test()
    a=Image.new("RGBA",(16,16),(0,0,0,255))
    b=a.copy()
    bounds=[[1,1,5,5],[11,1,15,5],[1,11,5,15],[11,11,15,15]]
    for x,y in [(2,2),(12,2),(2,12),(12,12)]:b.putpixel((x,y),(1,1,1,255))
    assert localized(a,b,bounds)["outside"]==0
    b.putpixel((8,8),(1,1,1,255))
    assert localized(a,b,bounds)["outside"]==1
    print("PASS A08 INTEGRAL MATRIX FIXTURES")


if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--folder",type=Path,default=DEFAULT)
    p.add_argument("--source",default=os.environ.get("TARVOKA_QA_SOURCE",""))
    p.add_argument("--self-test",action="store_true")
    a=p.parse_args()
    if a.self_test:fixtures()
    else:
        if not a.source:p.error("exact source required")
        audit(a.folder,a.source)
