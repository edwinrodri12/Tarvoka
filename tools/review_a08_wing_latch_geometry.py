"""Independent A08 rear nose transition receipt and framebuffer audit."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

from review_a08_forward_profile import open_rgb, pixel_proof, sheet, self_test

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("left_front", "left_rear", "right_front", "right_rear")
DEFAULT = Path("build/qa/a08-wing-latch-geometry")


def geometry(proof):
    assert proof["triangles_added"]==256 and proof["mesh_delta"]==proof["material_delta"]==proof["texture_delta"]==0
    paths=[f"Airframe/Wing_{side}/V110_AccessCatch{pos}" for side in (-1,1) for pos in ("Front","Rear")]
    assert [row["path"] for row in proof["latches"]]==paths
    for p in proof["latches"]:
        assert p["closed"] is True and (p["triangles"],p["vertices"],p["edges"])==(76,40,114)
        assert p["support_samples"]==532 and math.isfinite(p["support_error"]) and 0<=p["support_error"]<=0.001
        assert math.isfinite(p["signed_volume"]) and p["signed_volume"]< -0.000001
        assert p["minimum_seat"]>=0.002 and p["minimum_floor"]>=0.005 and abs(p["recess_depth"]-0.012)<0.000001
        assert abs(p["width"]-0.054)<0.00001 and abs(p["length"]-0.0324)<0.00001


def localized(a,b,rects):
    from PIL import ImageChops
    delta=ImageChops.difference(a,b)
    assert len(rects)==4
    w,h=a.size
    for r in rects:
        x0,y0,x1,y1=r
        assert 0<=x0<x1<=w and 0<=y0<y1<=h
        delta.paste((0,0,0),tuple(r))
    proof=pixel_proof(a,b)
    proof["outside"]=sum(any(x) for x in delta.getdata())
    return proof


def audit(folder, source):
    receipt = json.loads((folder / "receipt.json").read_text())
    assert receipt["source_commit"] == source and receipt["failures"] == 0
    assert [(r["lod"], r["faction"]) for r in receipt["variants"]] == [
        (lod, faction) for lod in (6, 8, 13) for faction in range(-1, 8)]
    for row in receipt["variants"]:
        assert row["active"] is (row["lod"] == 13)
        if row["active"]:
            geometry(row["proof"])
    geometry(receipt["proof"])
    assert receipt["before"] == receipt["restored"]
    assert receipt["before"]["frames"] == receipt["candidate"]["frames"]
    assert set(receipt["rects"]) == set(ANGLES) and set(receipt["macros"]) == set(MACROS)
    before, after = receipt["before"]["metrics"], receipt["candidate"]["metrics"]
    assert before["triangles"]==6500 and after["triangles"]==6756
    changes = {"triangles":256}
    assert set(before)==set(after)
    for key in before:
        assert after[key]==before[key]+changes.get(key,0),(key,before[key],after[key])
    report = {"source_commit": source, "frames": {}, "views": {}, "macros": {}}
    for angle in ANGLES + tuple("macro_" + m for m in MACROS):
        names = [f"{tag}_{angle}.png" for tag in ("before", "candidate", "restored")]
        for name in names:
            report["frames"][name] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
        a, b, c = [open_rgb(folder / name) for name in names]
        bucket = "macros" if angle.startswith("macro_") else "views"
        proof = localized(a,b,receipt["rects"][angle]) if bucket == "views" else pixel_proof(a, b)
        report[bucket][angle] = {"change": proof, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Original flat catch", "Recessed physical latch", "Exact restored"])
    assert len(report["frames"]) == 33
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0 and row["restore"]["changed"] == 0, (angle, row)
    for angle in ("top", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["restore"]["changed"] == 0, (angle, row)
    for angle in tuple("macro_"+m for m in MACROS):
        assert report["macros"][angle]["change"]["changed"] > 0, angle
    print("PASS A08 WING LATCH REAL RASTERS: 33 native frames, 11 exact restorations")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--folder", type=Path, default=DEFAULT)
    parser.add_argument("--source", default=os.environ.get("TARVOKA_QA_SOURCE", ""))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    else:
        if not args.source:
            parser.error("exact source commit required")
        audit(args.folder, args.source)
