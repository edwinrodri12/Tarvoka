"""Exact failed root-padding raster regression; no claim of executed movement."""
import hashlib,io,json,sys,zipfile
from pathlib import Path
from PIL import Image,ImageDraw
import audit_api36_unit_card_outline as a

PIN="7fd66240f21d2f1d48f5d79d4a56384204b8a2f89a46a744722d16a81d44553e"
ROOT="trial/android/"
ADAPTER="7185caa237d03b6a59f839055cf14f36541d832e82690a761d233dda5e9913e2"
FRAMES=("cancel_a-before","confirm_a-before","confirm_b-before","preview_a-before","preview_b-before","restage_b-before",
        "battle-resumed-pending","battle-preview-a","battle-preview-b","battle-restaged-b")


def checked(path,pin,count):
    raw=Path(path).read_bytes()
    a.need(hashlib.sha256(raw).hexdigest()==pin,"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    a.need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z


def run(old,bad,root,adapter):
    legacy=a.fixtures(old,bad)
    with checked(root,PIN,95) as z,checked(adapter,ADAPTER,281) as ad:
        raw=z.read(ROOT+"preview_a-before.png")
        a.need(ROOT+"preview_a-tap.json" not in z.namelist(),"Unexpected completed preview action")
        with Image.open(io.BytesIO(raw)) as im:base=im.convert("RGB")
        actual=a.inspect(base,1014)
        a.need(actual["visible_outline_bbox"]==[26,858,479,985] and actual["outline_clearance_px"]==29,"Actual scaled outline mismatch")
        negatives=[]
        for mode in ("remove adjacent support","clip bottom","remove side"):
            altered=base.copy();d=ImageDraw.Draw(altered)
            if mode=="remove adjacent support":
                for y in (983,985):d.rectangle((40,y,460,y),fill=(13,29,44))
            elif mode=="clip bottom":d.rectangle((0,980,699,1079),fill=(0,0,0))
            else:d.rectangle((0,875,50,969),fill=(13,29,44))
            try:a.inspect(altered,1014)
            except ValueError as exc:
                a.need("complete unit-card outline" in str(exc),"Unexpected rejection");negatives.append(mode)
            else:raise ValueError("Altered outline accepted: "+mode)
        for name in FRAMES:
            with Image.open(io.BytesIO(ad.read(a.P+name+".png"))) as im:
                r=a.inspect(im,1014)
            a.need(r["visible_outline_bbox"]==[27,852,510,988] and r["outline_clearance_px"]==26,"Adapter regression: "+name)
        return dict(scope="actual scaled raster regression, movement not executed",legacy=legacy,
                    actual_scaled_outline=actual,adapter_frames=len(FRAMES),negative_rejections=negatives,
                    frame_sha256=hashlib.sha256(raw).hexdigest(),preview_action_completed=False,
                    runtime_certified=False,production_approved=False)


if __name__=="__main__":
    if len(sys.argv)!=5:raise SystemExit("Usage: test_api36_scaled_unit_card_outline.py OLD CLIPPED ROOT ADAPTER")
    print(json.dumps(run(*sys.argv[1:]),indent=2))
