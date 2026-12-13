"""Independent proof of the painted wing finish and exact native restoration."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image, ImageChops

ROOT = Path("build/qa/a08-wing-panel-coating")
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def protected(authored, x, y):
    inside = any(a <= x < a+w and b <= y < b+h for a,b,w,h in ((116,102,34,105),(166,133,34,68),(216,160,34,31)))
    if not inside:
        return True
    return any((v := authored.getpixel((xx,yy))[0]/255) < .89 or .905 < v < .94
               for yy in range(max(y-1,0),min(y+2,256))
               for xx in range(max(x-1,0),min(x+2,256)))

def run():
    receipt=json.loads((ROOT/"receipt.json").read_text())
    assert receipt["source_commit"]==os.environ["TARVOKA_QA_SOURCE"] and receipt["failures"]==0
    assert receipt["before"]==receipt["candidate"]==receipt["restored"]
    rows=receipt["variants"]
    assert [(r["lod"],r["faction"]) for r in rows]==[(l,f) for l in (6,8,13) for f in range(-1,8)]
    for row in rows:
        assert row["active"] is (row["lod"]==13)
        if row["active"]:
            assert row["proof"]==receipt["proof"]
    p=receipt["proof"]
    assert all(p[k]==0 for k in ("triangles_added","mesh_delta","material_delta","active_texture_delta","active_decoded_bytes_delta"))
    assert p["additional_shared_cache_bytes"]==699048 and p["size"]==[256,256]
    assert len(p["paths"])==4 and p["normal_unchanged"] and p["faction_repaint_preserved"]
    authored=Image.open(ROOT/"authored.png").convert("RGBA")
    mask={(x,y) for y in range(256) for x in range(256) if protected(authored,x,y)}
    assert len(mask)==receipt["atlas"]["protected"]
    for c in (0,1):
        a,b=(Image.open(ROOT/f"{tag}_{c}.png").convert("RGBA") for tag in ("before","candidate"))
        assert a.size==b.size==(256,256)
        changed=0
        for y in range(256):
            for x in range(256):
                old,new=a.getpixel((x,y)),b.getpixel((x,y))
                assert new[0]==new[1]==new[2] and new[3]==255
                if (x,y) in mask:assert old==new,(c,x,y)
                changed+=old!=new
        assert changed==receipt["atlas"]["changed"][c] and changed>1000
    report={}
    for angle,rects in receipt["rects"].items():
        paths=[ROOT/f"{tag}_{angle}.png" for tag in ("before","candidate","restored")]
        a,b,c=[Image.open(p).convert("RGBA") for p in paths]
        assert a.size==b.size==c.size and a.tobytes()==c.tobytes()
        diff=ImageChops.difference(a,b).convert("RGB")
        changed=0
        for y in range(a.height):
            for x in range(a.width):
                if diff.getpixel((x,y))!=(0,0,0):
                    assert any(x0<=x<x1 and y0<=y<y1 for x0,y0,x1,y1 in rects),(angle,x,y)
                    changed+=1
        report[angle]={"changed":changed,"rgba_restore":hashlib.sha256(a.tobytes()).hexdigest(),"frames":[digest(p) for p in paths]}
    assert len(report)==7 and report["top"]["changed"]>=100 and report["three_quarter"]["changed"]>=100
    (ROOT/"raster.json").write_text(json.dumps(report,indent=2)+"\n")
    print("PASS A08 WING PANEL COATING: exact protected atlas pixels, 21 native frames, 7 RGBA restores")
if __name__=="__main__":
    run()
