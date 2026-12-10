"""Independent audit of actual fin-panel renders; fail closed, no art score."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

from PIL import ImageChops
from review_a08_forward_profile import open_rgb, pixel_proof, sheet, self_test

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("-1_outer", "-1_inner", "1_outer", "1_inner")
DEFAULT = Path("build/qa/a08-conformal-fin-panels")


def localized(before, after, rectangles):
    proof = pixel_proof(before, after)
    delta = ImageChops.difference(before, after)
    width, height = before.size
    if len(rectangles) != 2:
        raise ValueError("both stabilizer regions required")
    for rect in rectangles:
        x0, y0, x1, y1 = rect
        if not 0 <= x0 < x1 <= width or not 0 <= y0 < y1 <= height:
            raise ValueError(f"invalid fin projection: {rect}")
        delta.paste((0, 0, 0), tuple(rect))
    proof["outside"] = sum(any(p) for p in delta.getdata())
    return proof


def panel_proof(proof):
    assert 0 < proof["triangles_added"] <= 256
    assert proof["mesh_delta"] == proof["material_delta"] == 0
    assert proof["inset"] == 0.004 and proof["raise"] == 0.008
    assert [p["path"] for p in proof["panels"]] == [
        "Airframe/Fin_-1/FinStripe", "Airframe/Fin_1/FinStripe"]
    assert sum(p["triangles"] - 12 for p in proof["panels"]) == proof["triangles_added"]
    for panel in proof["panels"]:
        assert len(panel["sides"]) == 2
        assert sum(s["triangles"] for s in panel["sides"]) == panel["triangles"]
        for side in panel["sides"]:
            assert math.isfinite(side["coverage"]) and abs(side["coverage"] - 0.023075) <= 0.000002
            assert math.isfinite(side["support_error"]) and 0 <= side["support_error"] <= 0.00001
            assert side["samples"] > 0 and side["boundary"] >= 6


def audit(folder, source):
    r = json.loads((folder / "receipt.json").read_text())
    assert r["source_commit"] == source and r["failures"] == 0
    assert [(v["lod"], v["faction"]) for v in r["variants"]] == [
        (lod, faction) for lod in (6, 8, 13) for faction in range(-1, 8)]
    for v in r["variants"]:
        assert v["active"] is (v["lod"] == 13)
        if v["active"]:
            panel_proof(v["proof"])
    panel_proof(r["proof"])
    assert r["before"] == r["restored"]
    assert r["before"]["frames"] == r["candidate"]["frames"]
    assert set(r["rects"]) == set(ANGLES) and set(r["macros"]) == set(MACROS)
    bm, cm = r["before"]["metrics"], r["candidate"]["metrics"]
    assert bm["triangles"] == 5756
    assert cm["triangles"] - bm["triangles"] == r["proof"]["triangles_added"]
    assert {k: v for k, v in bm.items() if k != "triangles"} == {
        k: v for k, v in cm.items() if k != "triangles"}
    report = {"source_commit": source, "frames": {}, "views": {}, "macros": {}}
    tags = ("before", "candidate", "restored")
    for angle in ANGLES + tuple("macro_" + m for m in MACROS):
        names = [f"{tag}_{angle}.png" for tag in tags]
        for name in names:
            report["frames"][name] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
        a, b, c = [open_rgb(folder / name) for name in names]
        bucket = "macros" if angle.startswith("macro_") else "views"
        change = pixel_proof(a, b) if bucket == "macros" else localized(a, b, r["rects"][angle])
        report[bucket][angle] = {"change": change, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Satin predecessor", "Conformal fin panel", "Exact restored"])
    assert len(report["frames"]) == 33
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0 and row["restore"]["changed"] == 0, (angle, row)
    for angle in ("left", "right", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["change"]["changed"] > 0 and row["restore"]["changed"] == 0, (angle, row)
    print("PASS A08 CONFORMAL FIN REAL RASTERS: 33 native frames, 11 exact restorations")


def fixtures():
    from PIL import Image
    self_test()
    a = Image.new("RGB", (12, 10))
    b = a.copy()
    b.putpixel((2, 2), (1, 0, 0))
    b.putpixel((9, 7), (0, 1, 0))
    bounds = [[1, 1, 4, 4], [8, 6, 11, 9]]
    assert localized(a, b, bounds)["outside"] == 0
    b.putpixel((5, 5), (0, 0, 1))
    assert localized(a, b, bounds)["outside"] == 1
    print("PASS A08 CONFORMAL FIN RASTER FIXTURES")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--folder", type=Path, default=DEFAULT)
    parser.add_argument("--source", default=os.environ.get("TARVOKA_QA_SOURCE", ""))
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        fixtures()
    else:
        if not args.source:
            parser.error("exact source commit required")
        audit(args.folder, args.source)
