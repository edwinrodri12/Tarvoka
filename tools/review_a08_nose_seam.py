"""Independent A08 rear nose transition receipt and framebuffer audit."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

from review_a08_forward_profile import open_rgb, pixel_proof, sheet, self_test

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("oblique", "side", "front")
DEFAULT = Path("build/qa/a08-nose-seam")


def geometry(proof):
    assert 0 < proof["triangles_added"] <= 256
    assert proof["preserved_triangles"] >= 400
    assert proof["preserved_vertices"] == 3 * proof["preserved_triangles"]
    assert proof["preserved_normal_error"] == 0 and proof["preserved_normals_changed"] == 0
    assert proof["mesh_delta"] == proof["material_delta"] == 0
    r, s = proof["radial"], proof["support"]
    assert r["samples"] == 1728
    assert all(math.isfinite(r[k]) for k in ("min_outer", "min_inner", "crossing_min", "crossing_max", "crossing_spread"))
    assert r["min_outer"] >= 0.002 and r["min_inner"] >= 0.002
    assert -1.426 < r["crossing_min"] <= r["crossing_max"] < -1.386
    assert 0 <= r["crossing_spread"] <= 0.006
    assert abs(r["crossing_max"] - r["crossing_min"] - r["crossing_spread"]) <= 1e-6
    assert s["support_samples"] == 168
    assert all(math.isfinite(s[k]) for k in ("support_error", "query_error", "minimum_seat", "minimum_raise"))
    assert 0 <= s["support_error"] <= 0.00001 and 0 <= s["query_error"] <= 0.0002
    assert s["minimum_seat"] >= 0.003 and s["minimum_raise"] >= 0.015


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
    assert before["triangles"] == 6172
    assert after["triangles"] - before["triangles"] == receipt["proof"]["triangles_added"]
    assert {k: v for k, v in before.items() if k != "triangles"} == {k: v for k, v in after.items() if k != "triangles"}
    report = {"source_commit": source, "frames": {}, "views": {}, "macros": {}}
    for angle in ANGLES + tuple("macro_" + m for m in MACROS):
        names = [f"{tag}_{angle}.png" for tag in ("before", "candidate", "restored")]
        for name in names:
            report["frames"][name] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
        a, b, c = [open_rgb(folder / name) for name in names]
        bucket = "macros" if angle.startswith("macro_") else "views"
        proof = pixel_proof(a, b, receipt["rects"][angle]) if bucket == "views" else pixel_proof(a, b)
        report[bucket][angle] = {"change": proof, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Certified rounded cap", "Tapered rear seam", "Exact restored"])
    assert len(report["frames"]) == 30
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0 and row["restore"]["changed"] == 0, (angle, row)
    for angle in ("left", "right", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["restore"]["changed"] == 0, (angle, row)
    for angle in ("macro_oblique", "macro_side"):
        assert report["macros"][angle]["change"]["changed"] > 0, angle
    print("PASS A08 NOSE SEAM REAL RASTERS: 30 native frames, 10 exact restorations")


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
