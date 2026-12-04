"""Quantify critical-stage contrast in all nine actual paint variants."""
import hashlib
import json
from pathlib import Path
from PIL import Image, ImageChops
root=Path("build/qa/a08-faction-readability")
angles=("rear_right","front_right","front_left","rear_left","top","underside")
expected={f"f{f}_{a}_D{s}.png" for f in range(-1,8) for a in angles for s in (2,3)}
assert {p.name for p in root.glob("*.png")}==expected, "incomplete frame inventory"
metrics={}
hashes={}
for f in range(-1,8):
    metrics[str(f)]={}
    for a in angles:
        frames=[]
        for s in (2,3):
            p=root/f"f{f}_{a}_D{s}.png"
            hashes[p.name]=hashlib.sha256(p.read_bytes()).hexdigest()
            with Image.open(p) as im:
                assert im.format=="PNG" and im.size==(900,650),p
                frames.append(im.convert("RGB"))
        d2,d3=frames
        bg=d2.getpixel((0,0))
        body=ImageChops.difference(d2,Image.new("RGB",d2.size,bg)).convert("L")
        foreground=sum(body.histogram()[9:])
        assert foreground>1200,(f,a,"blank frame")
        diff=ImageChops.difference(d2,d3).convert("L")
        changed=sum(diff.histogram()[9:])
        # Existing multiview criterion, plus a normalized contrast threshold.
        # Measure actual luminance differences; not color perception testing.
        metrics[str(f)][a]={"changed_pixels":changed,"foreground_pixels":foreground,"fraction":changed/foreground}
(root/"faction-readability.json").write_text(json.dumps({"metrics":metrics,"sha256":hashes},indent=2))
failures=[]
for f,row in metrics.items():
    for a,m in row.items():
        threshold=600 if a=="rear_right" else 250
        if m["changed_pixels"]<threshold or m["fraction"]<0.003:
            failures.append((f,a,m))
print(json.dumps(metrics,indent=2))
assert not failures, failures
print("PASS A08 ALL FACTION DAMAGE: 54 view/color pairs, 108 verified PNG hashes")
