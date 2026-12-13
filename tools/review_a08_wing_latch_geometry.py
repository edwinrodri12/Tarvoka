"""Independent A08 recessed wing latch geometry and framebuffer audit."""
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
        assert p["render_faces_exact"] is True and p["triangle_proxy_exact"] is True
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


def rgba_restore(before, restored):
    from PIL import Image
    with Image.open(before) as a, Image.open(restored) as b:
        aa, bb = a.convert("RGBA"), b.convert("RGBA")
        assert aa.size == bb.size, "RGBA dimensions changed"
        assert aa.tobytes() == bb.tobytes(), "RGBA restoration mismatch"
        return hashlib.sha256(aa.tobytes()).hexdigest()


def latch_self_test():
    from PIL import Image
    import tempfile
    self_test()
    with tempfile.TemporaryDirectory() as directory:
        folder = Path(directory)
        a = Image.new("RGBA", (2, 2), (10, 20, 30, 255))
        a.save(folder / "before.png")
        a.save(folder / "restored.png")
        assert rgba_restore(folder / "before.png", folder / "restored.png")
        a.putpixel((0, 0), (10, 20, 30, 254))
        a.save(folder / "restored.png")
        try:
            rgba_restore(folder / "before.png", folder / "restored.png")
        except AssertionError:
            pass
        else:
            raise AssertionError("alpha-only corruption accepted")
    print("PASS A08 LATCH RGBA RESTORE FIXTURES")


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
    report = {"source_commit": source, "frames": {}, "rgba_restores": {}, "views": {}, "macros": {}}
    for angle in ANGLES + tuple("macro_" + m for m in MACROS):
        names = [f"{tag}_{angle}.png" for tag in ("before", "candidate", "restored")]
        for name in names:
            report["frames"][name] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
        report["rgba_restores"][angle] = rgba_restore(folder / names[0], folder / names[2])
        a, b, c = [open_rgb(folder / name) for name in names]
        bucket = "macros" if angle.startswith("macro_") else "views"
        proof = localized(a,b,receipt["rects"][angle]) if bucket == "views" else pixel_proof(a, b)
        report[bucket][angle] = {"change": proof, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Original flat catch", "Recessed physical latch", "Exact restored"])
    assert len(report["frames"]) == 33 and len(report["rgba_restores"]) == 11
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
        latch_self_test()
    else:
        if not args.source:
            parser.error("exact source commit required")
        audit(args.folder, args.source)
