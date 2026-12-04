"""Offline color-separation audit of authentic A08 faction-readability PNGs.
Usage: python review_a08_faction_contrast.py artifact.zip output.json
Dependencies: Pillow, numpy. Does not change approved faction colors or
substitute for player/accessibility testing.
"""
import argparse
import hashlib
import io
import itertools
import json
from pathlib import Path
import zipfile

import numpy as np
from PIL import Image

ANGLES=("rear_right","front_right","front_left","rear_left","top","underside")
FACTIONS=tuple(range(-1,8))
LUMA=np.array([.2126,.7152,.0722])

def audit(archive):
    expected={f"f{f}_{a}_D{s}.png" for f in FACTIONS for a in ANGLES for s in (2,3)}
    with zipfile.ZipFile(archive) as z:
        names=z.namelist()
        assert len(set(names))==len(names),"duplicate archive entry"
        assert {n for n in names if n.endswith(".png")}==expected,"frame inventory mismatch"
        receipt=json.loads(z.read("faction-readability.json"))
        assert set(receipt["sha256"])==expected,"hash inventory mismatch"
        rows=[]
        for angle in ANGLES:
            for stage in (2,3):
                frames={}
                for f in FACTIONS:
                    name=f"f{f}_{angle}_D{stage}.png"
                    raw=z.read(name)
                    assert hashlib.sha256(raw).hexdigest()==receipt["sha256"][name],name
                    with Image.open(io.BytesIO(raw)) as im:
                        assert im.format=="PNG" and im.size==(900,650),name
                        frames[f]=np.asarray(im.convert("RGB"),dtype=np.int16)
                for a,b in itertools.combinations(FACTIONS,2):
                    x,y=frames[a],frames[b]
                    mask=(np.max(np.abs(x-x[0,0]),axis=2)>12)&(np.max(np.abs(y-y[0,0]),axis=2)>12)
                    n=int(mask.sum())
                    assert n>1200,(a,b,angle,stage)
                    difference=x[mask]-y[mask]
                    rgb=np.max(np.abs(difference),axis=1)>20
                    luma=np.abs(difference@LUMA)>20
                    rows.append({"a":a,"b":b,"view":angle,"stage":stage,
                        "foreground":n,"rgb_diff_pixels":int(rgb.sum()),
                        "rgb_fraction":float(rgb.mean()),"luma_fraction":float(luma.mean())})
    assert len(rows)==432
    return rows

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("archive",type=Path)
    ap.add_argument("out",type=Path)
    args=ap.parse_args()
    rows=audit(args.archive)
    result={"archive_sha256":hashlib.sha256(args.archive.read_bytes()).hexdigest(),
        "method":"Shared foreground, max RGB channel difference >20; weighted RGB luma difference >20. Not a perceptual simulation.",
        "comparisons":rows,
        "min_rgb_fraction":min(r["rgb_fraction"] for r in rows),
        "zero_luma_faction_pairs":sorted({(r["a"],r["b"]) for r in rows if r["a"]>=0 and r["luma_fraction"]==0})}
    args.out.write_text(json.dumps(result,indent=2),encoding="utf-8")
    print("PASS A08 OFFLINE FACTION CONTRAST:",len(rows),"comparisons; minimum RGB fraction",result["min_rgb_fraction"])
    print("Zero luma separation cases:",result["zero_luma_faction_pairs"])

if __name__=="__main__":
    main()
