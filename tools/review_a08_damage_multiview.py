"""Measure damage-stage readability using only the native captured frames."""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageChops

root=Path("build/qa/a08-multiview")
angles=("rear_right","front_right","front_left","rear_left","top","underside")
versions=("published","candidate")
expected={f"{v}_{a}_D{s}.png" for v in versions for a in angles for s in (2,3)}
assert {p.name for p in root.glob("*.png")}==expected
hashes={}
metrics={}
for v in versions:
    metrics[v]={}
    for a in angles:
        images=[]
        for s in (2,3):
            p=root/f"{v}_{a}_D{s}.png"
            hashes[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
            with Image.open(p) as im:
                assert im.size==(900,650) and im.format=="PNG",p
                img=im.convert("RGB")
                background=img.getpixel((0,0))
                assert sum(max(abs(x-y) for x,y in zip(px,background))>12 for px in img.getdata())>1200,p
                images.append(img)
        d2,d3=images
        changed=sum(ImageChops.difference(d2,d3).convert("L").histogram()[9:])
        def warm(px):
            r,g,b=px
            return r>=90 and r>g+24 and g>b+12
        flame_pixels=sum(warm(q) and not warm(p) for p,q in zip(d2.getdata(),d3.getdata()))
        metrics[v][a]={"changed_pixels":changed,"new_warm_pixels":flame_pixels}
comparisons={a:{"published":metrics["published"][a],"candidate":metrics["candidate"][a]} for a in angles}
(root/"multiview-report.json").write_text(json.dumps({"comparisons":comparisons,"sha256":hashes},indent=2))
print(json.dumps(comparisons,indent=2))
# Rear-right is the already accepted reference view. Require a readable
# change in every perspective. Underside readability may come from char,
# not an unrealistic flame visible through opaque geometry.
assert metrics["candidate"]["rear_right"]["changed_pixels"]>=600
assert all(metrics["candidate"][a]["changed_pixels"]>=250 for a in angles[1:])
# Do not regress any of the four clearly readable V1.8 views by more than 10%.
v18={"rear_right":2174,"front_right":3058,"front_left":2457,"top":3208}
assert all(metrics["candidate"][a]["changed_pixels"]>=0.9*n for a,n in v18.items())
print("PASS A08 MULTIVIEW READABILITY: 24 hashed frames; all six views meet threshold")
