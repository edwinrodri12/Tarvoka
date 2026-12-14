"""Opt-in visual home input gate for the API36 unified candidate.

Pinned external audit helpers are staged outside the export tree by CI.
Do not change coordinates, accept a cropped menu, or certify all screens.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
from PIL import Image

import audit_api36_home_faction_row as factions
import audit_api36_home_footer_outline as footer
import audit_api36_safe_content_home_anchor as anchor

NAMES=("home","home_cold")
MARGIN=8


def require(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def reference(path):
    return factions.archived_frame(path,factions.ORIGINAL_SHA,factions.ORIGINAL_FRAME)


def inspect(ref,raw,bar_top,point):
    require(type(bar_top) is int and bar_top==1014,"Wrong measured navigation geometry")
    require(isinstance(point,list) and len(point)==2 and all(type(v) is int for v in point),"Wrong home point")
    frame=factions.decode(raw)
    row=factions.inspect(ref,frame,bar_top)
    require(row["faction_row_pass"],"Incomplete home faction row; no input")
    with Image.open(io.BytesIO(raw)) as im:
        foot=footer.inspect(im,bar_top)
        cont=anchor.inspect(im)
    l,t,r,b=cont["bbox"];x,y=point
    require(l+MARGIN<=x<=r-MARGIN and t+MARGIN<=y<=b-MARGIN,"Continue point outside complete visible outline")
    return dict(scope="sampled home visual controls only",frame_sha256=sha(raw),physical=point,
                faction_row=row,footer=foot,continue_outline=cont,
                point_visual_margin_px=min(x-l,r-x,y-t,b-y),
                full_ui_certified=False,hardware_certified=False,production_approved=False)


def capture(root,name,ref,raw,bar_top,point):
    require(name in NAMES,"Unknown home action")
    result=inspect(ref,raw,bar_top,point)
    with (Path(root)/(name+"-visual-gate.json")).open("x") as f:
        json.dump(result,f,indent=2)
    return result


def replay(root,reference_path):
    root=Path(root);ref=reference(reference_path)
    r=json.loads((root/"pending-order-receipt.json").read_text())
    require(r["schema"]==7 and r["status"]=="PASS" and r["edge_callback_count"]==1,"Canonical trial not approved")
    records={}
    for name,stage,pid in (("home","launch",r["original_pid"]),("home_cold","cold-home",r["cold_pid"])):
        action=json.loads((root/(name+"-tap.json")).read_text())
        require(action["name"]==name and action["pid"]==pid,"Wrong home action")
        raw=(root/(name+"-before.png")).read_bytes()
        require(action["captures"]["before"]==sha(raw),"Home action frame digest mismatch")
        archived=json.loads((root/(name+"-visual-gate.json")).read_text())
        actual=inspect(ref,raw,1014,action["physical"])
        require(archived==actual,"Archived home gate mismatch")
        for phase in ("before","dispatch","after"):
            f=root/f"focus-tap-{name}-{phase}.json"
            require(r["focus"][f.name]==sha(f.read_bytes()),"Home focus receipt mismatch")
        accepted=(root/(stage+".png")).read_bytes()
        accepted_result=inspect(ref,accepted,1014,action["physical"])
        records[name]={"before":actual,"accepted":accepted_result,"pid":pid}
    return dict(scope="initial and cold home visual controls on canonical tactical trial",apk_sha256=r["apk_sha256"],
                home_actions=2,home_frames_checked=4,records=records,home_visual_pass=True,
                full_ui_certified=False,hardware_certified=False,production_approved=False)


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,required=True);p.add_argument("--reference",type=Path,required=True)
    a=p.parse_args();print(json.dumps(replay(a.root,a.reference),indent=2))
