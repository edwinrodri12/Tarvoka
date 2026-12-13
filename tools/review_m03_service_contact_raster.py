"""Independently compare actual captured exterior PNG bytes and RGB."""
import argparse
import hashlib
import json
from pathlib import Path
from review_m03_cross_proof import action_rgb, action_delta, need
from review_m01_evidence import png_size

def audit(root):
    r=json.loads((root/"receipt.json").read_text())
    need(r["revision"]=="1.39" and len(r["views"])==8 and len(r["frames"])==24,"exact raster inventory")
    expected={f"view-{i:02d}-{tag}.png" for i in range(8) for tag in ("before","contact","positive")}
    need(set(r["frames"])==expected=={p.name for p in root.glob("*.png")},"frame set")
    decoded={}
    for n in expected:
        data=(root/n).read_bytes()
        need(hashlib.sha256(data).hexdigest()==r["frames"][n] and png_size(data)==(900,650),"actual PNG SHA and size")
        decoded[n]=action_rgb(data)
    positives=[]
    for i,row in enumerate(r["views"]):
        prefix=f"view-{i:02d}-"
        need(row["view"]==i and row["contact_equal"] is True,"native exact comparison")
        before,contact,positive=[decoded[prefix+x+".png"] for x in ("before","contact","positive")]
        need(before==contact,"no visible pixel changed at original contact")
        delta=action_delta(before,positive)
        need((delta>0)==row["positive_changed"],"positive control identity")
        positives.append(delta)
    need(sum(n>0 for n in positives)>=2,"visible positive marker controls")
    need(r["positive_count"]==sum(n>0 for n in positives),"positive count")
    return dict(revision="1.39",frames=24,exact_pairs=8,positive_pixel_deltas=positives,scope=r["scope"])
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("root",type=Path);a=p.parse_args()
    print(json.dumps(audit(a.root),sort_keys=True))
    print("PASS independent M03 service contact depth raster audit")
