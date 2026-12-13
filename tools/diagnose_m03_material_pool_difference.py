"""Diagnose a failed material-pool raster experiment; never certify it."""
import argparse
import hashlib
import json
from pathlib import Path
from collections import Counter
from review_m03_cross_proof import read_zip,action_rgb,need

def compare(a,b,width,height):
    need(len(a)==len(b)==width*height*3,"raster shape")
    hist=Counter()
    tiles=Counter()
    minx,miny,maxx,maxy=width,height,-1,-1
    for i in range(0,len(a),3):
        d=max(abs(a[i+j]-b[i+j]) for j in range(3))
        if d:
            hist[d]+=1
            x,y=(i//3)%width,(i//3)//width
            minx,miny,maxx,maxy=min(minx,x),min(miny,y),max(maxx,x),max(maxy,y)
            if d>3:tiles[f"{x//100},{y//100}"]+=1
    return dict(pixels=width*height,changed=sum(hist.values()),above_3=sum(v for k,v in hist.items() if k>3),
                above_16=sum(v for k,v in hist.items() if k>16),max_channel_delta=max(hist,default=0),
                bbox=[minx,miny,maxx,maxy] if hist else None,histogram=dict(sorted(hist.items())),tiles=tiles.most_common(12))

def audit(path,sha):
    need(hashlib.sha256(path.read_bytes()).hexdigest()==sha,"exact failed archive SHA")
    z=read_zip(path)
    r=json.loads(z["receipt.json"])
    need(r["models"]==36 and len(r["phases"])==3 and all(p["exact_rgb"] is False for p in r["phases"]),"expected failed raster parity experiment")
    out=[]
    for i in range(3):
        files=[f"phase-{i}-{tag}.png" for tag in ("before","pooled")]
        for name in files:
            need(hashlib.sha256(z[name]).hexdigest()==r["frames"][name],"original raster SHA")
        row=compare(*(action_rgb(z[n]) for n in files),1200,800)
        need(row["changed"]>0,"expected actual differing pixels")
        out.append(dict(phase=i,**row))
    return dict(scope="diagnosis only, not parity or production approval",archive_sha256=sha,phases=out,
                before=r["before"],after=r["after"],sharing_us=r["sharing_us"],draw_calls=r["phases"])
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("archive",type=Path);p.add_argument("--sha",required=True);a=p.parse_args()
    print(json.dumps(audit(a.archive,a.sha),sort_keys=True))
