"""Independent A08 rear nose transition receipt and framebuffer audit."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path

from review_a08_forward_profile import open_rgb, pixel_proof, sheet, self_test

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("top", "front_oblique", "rear_oblique")
DEFAULT = Path("build/qa/a08-dorsal-spine-finish")


def geometry(proof):
    assert proof["path"]=="Airframe/DorsalSpine"
    assert proof["triangles"]==128 and proof["uv_count"]==384
    assert proof["mesh_delta"]==proof["triangle_delta"]==0
    assert proof["material_delta"]==1 and proof["texture_delta"]==2
    assert proof["opaque"] is True and proof["shared_original"]>0
    assert proof["size"]==[64,256] and proof["decoded_texture_bytes"]==174776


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
    assert before["triangles"] == after["triangles"] == 6500
    changes = {"distinct_override_materials":1,"unique_texture_count":2,"image_payload_bytes":174776}
    assert set(before)==set(after)
    for key in before:
        assert after[key]==before[key]+changes.get(key,0),(key,before[key],after[key])
    report = {"source_commit": source, "frames": {}, "views": {}, "macros": {}}
    for rects in receipt["rects"].values():
        assert len(rects)==4 and all(rect==rects[0] for rect in rects)
    for angle in ANGLES + tuple("macro_" + m for m in MACROS):
        names = [f"{tag}_{angle}.png" for tag in ("before", "candidate", "restored")]
        for name in names:
            report["frames"][name] = hashlib.sha256((folder / name).read_bytes()).hexdigest()
        a, b, c = [open_rgb(folder / name) for name in names]
        bucket = "macros" if angle.startswith("macro_") else "views"
        proof = pixel_proof(a, b, receipt["rects"][angle][0]) if bucket == "views" else pixel_proof(a, b)
        report[bucket][angle] = {"change": proof, "restore": pixel_proof(a, c)}
        sheet(folder, "comparison_" + angle, names, ["Integral predecessor", "Machined dorsal spine", "Exact restored"])
    assert len(report["frames"]) == 30
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0 and row["restore"]["changed"] == 0, (angle, row)
    for angle in ("top", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["restore"]["changed"] == 0, (angle, row)
    for angle in ("macro_top", "macro_front_oblique", "macro_rear_oblique"):
        assert report["macros"][angle]["change"]["changed"] > 0, angle
    print("PASS A08 DORSAL SPINE FINISH REAL RASTERS: 30 native frames, 10 exact restorations")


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
