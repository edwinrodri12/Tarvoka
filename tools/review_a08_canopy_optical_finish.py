"""Independent A08 rear nose transition receipt and framebuffer audit."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

from review_a08_forward_profile import open_rgb, pixel_proof, sheet, self_test

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("oblique", "side", "top")
DEFAULT = Path("build/qa/a08-canopy-optical-finish")


def geometry(proof):
    assert proof["path"] == "Airframe/OpaqueCanopy"
    assert proof["triangles"] == 224 and proof["uv_count"] == 672
    assert proof["mesh_delta"] == proof["triangle_delta"] == proof["material_delta"] == 0
    assert proof["texture_delta"] == 2 and proof["opaque"] is True
    assert proof["size"] == [128,128] and proof["decoded_texture_bytes"] == 174760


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
    assert before["triangles"] == after["triangles"] == 5756
    changes = {"textured_meshes":1,"unique_texture_count":2,"image_payload_bytes":174760}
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
        proof = pixel_proof(a, b, receipt["rects"][angle]) if bucket == "views" else pixel_proof(a, b)
        report[bucket][angle] = {"change": proof, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Original opaque canopy", "Optical coating", "Exact restored"])
    assert len(report["frames"]) == 30
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0 and row["restore"]["changed"] == 0, (angle, row)
    for angle in ("left", "right", "top", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["restore"]["changed"] == 0, (angle, row)
    for angle in ("macro_oblique", "macro_side", "macro_top"):
        assert report["macros"][angle]["change"]["changed"] > 0, angle
    print("PASS A08 CANOPY OPTICAL FINISH REAL RASTERS: 30 native frames, 10 exact restorations")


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
