"""Verify actual final/approved pixels and common-lighting Bastion review."""
import hashlib,json,os
from pathlib import Path
from PIL import Image
p=Path("build/qa/a08-production")
r=json.loads((p/"receipt.json").read_text())
assert r["source_commit"]==os.environ["TARVOKA_QA_SOURCE"] and r["failures"]==0
assert r["final"]==r["approved"]
assert [(v["lod"],v["faction"]) for v in r["variants"]]==[(l,f) for l in (6,8,13) for f in range(-1,8)]
assert all(v["production"]["version"]=="1.11.0" and v["production"]["coating_active"]==(v["lod"]==13) for v in r["variants"])
assert r["final"]["metrics"]["triangles"]==6756 and r["final"]["metrics"]["visible_meshes"]==128 and r["final"]["metrics"]["transparent_meshes"]==0
pairs={}
for angle in r["final"]["frames"]:
    a,b,c=[Image.open(p/f"{tag}_{angle}.png").convert("RGBA") for tag in ("final","approved","bastion")]
    assert a.size==b.size==c.size and a.tobytes()==b.tobytes()
    assert len(a.getcolors(a.width*a.height))>32 and len(c.getcolors(c.width*c.height))>32
    pairs[angle]={"exact_rgba":hashlib.sha256(a.tobytes()).hexdigest(),"bastion_sha256":hashlib.sha256((p/f"bastion_{angle}.png").read_bytes()).hexdigest()}
assert len(pairs)==7
(p/"raster.json").write_text(json.dumps(pairs,indent=2)+"\n")
print("PASS A08 PRODUCTION: seven exact accepted renders and seven common-lighting Bastion references")
