"""Measure the Continue Operation control on exact real home frames.
Visual anchor only, never assume a measured center is a tested hitbox.
"""
import argparse
import hashlib
import io
import json
import zipfile
from pathlib import Path
from PIL import Image,ImageDraw
from audit_api36_home_footer_outline import candidate as footer_candidate

PIN="1e0d807ec2217356810719ab1c90c7a6da4f5f9288439762f89d08f16b1f92f1"
OLD="57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053"
APK="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3"
FRAME="b4e3676b24d15214acce4c7cb14e7b355f01b5b719fb7fa455bae2c815913539"


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(b):return hashlib.sha256(b).hexdigest()


def image(b):
    with Image.open(io.BytesIO(b)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong frame geometry")
        return im.convert("RGB")


def gold(p):
    r,g,b=p
    return r>=220 and 140<=g<=235 and b<=150 and r-g>=10 and g-b>=60


def inspect(im):
    need(im.size==(2280,1080),"Wrong frame geometry")
    x0=1700;w=580;h=180
    mask=[gold(p) for p in im.convert("RGB").crop((x0,0,2280,h)).getdata()]
    runs=[]
    for y in range(h):
        start=None
        for i in range(w+1):
            yes=i<w and mask[y*w+i]
            if yes and start is None:start=i
            elif not yes and start is not None:
                if i-start>=150:runs.append((y,start+x0,i+x0))
                start=None
    groups=[]
    for y,l,r in runs:
        if groups and y==groups[-1][-1][0]+1 and abs(l-groups[-1][-1][1])<=10 and abs(r-groups[-1][-1][2])<=10:groups[-1].append((y,l,r))
        else:groups.append([(y,l,r)])
    candidates=[]
    for u in groups:
        for d in groups:
            if min(len(u),len(d))<2:continue
            a,b=u[0][0],d[-1][0]+1
            if not 70<=b-a<=150:continue
            ul,ur=min(t[1] for t in u),max(t[2] for t in u)
            dl,dr=min(t[1] for t in d),max(t[2] for t in d)
            if abs(ul-dl)>10 or abs(ur-dr)>10:continue
            l,r=min(ul,dl),max(ur,dr)
            ys=range(a+12,b-12)
            cov=[sum(any(mask[y*w+xx-x0] for xx in range(max(x0,x-15),min(2280,x+16))) for y in ys)/len(ys) for x in (l,r-1)]
            if min(cov)>=.90:candidates.append((l,a,r,b,cov))
    need(len(candidates)==1,"Missing or ambiguous complete continue outline")
    l,a,r,b,cov=candidates[0]
    xs=[x for x in range(max(x0,l-18),min(2280,r+18)) if sum(mask[y*w+x-x0] for y in range(a,b))>=max(10,(b-a)//3)]
    need(xs,"Missing vertical extent")
    l,r=min(xs),max(xs)+1
    return dict(bbox=[l,a,r,b],center=[(l+r)//2,(a+b)//2],side_coverage=cov)


def checked(path,pin,count):
    raw=Path(path).read_bytes();need(sha(raw)==pin,"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw));need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,"Archive CRC/inventory mismatch")
    return z


def audit(runtime,old,root):
    # Reuse the existing footer gate and bind extracted candidate files to archive.
    root=Path(root)
    with checked(runtime,PIN,20) as z,checked(old,OLD,277) as prev:
        for n in ("geometry-receipt.json","initial.png","resume.png","initial-focus.json","initial-focus-after.json","resume-focus.json","resume-focus-after.json"):
            need((root/n).read_bytes()==z.read("android/"+n),"Extracted probe file mismatch")
        r=json.loads(z.read("android/geometry-receipt.json"))
        need(r["apk_sha256"]==APK and r["game_taps"]==0 and not r["gesture_sent"],"Probe scope mismatch")
        need(r["initial"]["pid"]==r["resume"]["pid"]=="3888","Probe PID mismatch")
        foot=footer_candidate(root)
        raw=prev.read("pending_orders/android/launch.png")
        act=json.loads(prev.read("pending_orders/android/home-tap.json"))
        need(sha(raw)==act["captures"]["before"],"Old action/frame mismatch")
        prior=inspect(image(raw));need(prior["center"]==act["physical"]==[2096,76],"Historical input not centered in reference")
        results={}
        for phase in ("initial","resume"):
            raw=z.read("android/"+phase+".png");need(sha(raw)==FRAME==r[phase]["png_sha256"],"Probe frame hash mismatch")
            row=inspect(image(raw));need(row["bbox"]==[1954,19,2261,125] and row["center"]==[2107,72],"Unexpected exact visible button extent")
            l,t,rr,b=row["bbox"];x,y=act["physical"]
            need(l+8<=x<=rr-8 and t+8<=y<=b-8,"Old point no longer visually inside control")
            results[phase]=dict(row,old_point_visual_margin_px=min(x-l,rr-x,y-t,b-y),
                                footer_clearance_px=foot["frames"][phase]["outline_clearance_px"],
                                frame_sha256=sha(raw))
        # Negative fixtures deliberately change only screenshots, not game.
        base=image(z.read("android/initial.png"));tests=0
        for box in ((1900,100,2279,179),(1900,0,2279,179)):
            bad=base.copy();ImageDraw.Draw(bad).rectangle(box,fill=(0,0,0))
            try:inspect(bad)
            except ValueError:tests+=1
            else:raise ValueError("Incomplete outline unexpectedly accepted")
        return dict(scope="exact visual home anchor, no touch executed",apk_sha256=APK,
                    historical=prior,candidate=results,negative_fixtures=tests,
                    proposed_visual_center=[2107,72],hitbox_certified=False,
                    game_taps_executed=0,battle_anchors_certified=False,
                    hardware_certified=False,production_approved=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("runtime","old","root"):p.add_argument(key,type=Path)
    a=p.parse_args()
    print(json.dumps(audit(a.runtime,a.old,a.root),indent=2))
