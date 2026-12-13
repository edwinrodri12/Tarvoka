"""Independent seven-layer native Studio receipt and exact RGBA return audit."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image
from review_a08_wing_latch_geometry import geometry

def combined(p):
    assert (p["triangles_added"], p["mesh_delta"], p["material_delta"], p["texture_delta"], p["decoded_texture_bytes_added"]) == (1000, 0, 2, 6, 524296)
    d = p["dorsal"]
    assert (d["triangles_added"], d["mesh_delta"], d["material_delta"], d["texture_delta"], d["decoded_texture_bytes_added"]) == (744, 0, 2, 6, 524296)
    assert d["dorsal"]["path"] == "Airframe/DorsalSpine"
    assert d["integral"]["machined"]["sculpt"]["seam"]["preserved_normals_changed"] == 0
    geometry(p["latches"])

def audit(folder, source):
    r = json.loads((folder / "receipt.json").read_text())
    assert r["source_commit"] == source and r["failures"] == 0
    assert (r["retired"], r["retained"]) == (32, 0)
    assert [(v["lod"], v["faction"]) for v in r["variants"]] == [(l, f) for l in (6, 8, 13) for f in range(-1, 8)]
    for v in r["variants"]:
        assert v["active"] is (v["lod"] == 13)
        if v["active"]:
            combined(v["proof"])
    layouts = ("desktop", "mobile")
    assert [(x["layout"], x["lod"]) for x in r["lifecycle"]] == [(layout, lod) for layout in layouts for lod in (6, 8)]
    assert [(x["layout"], x["faction"]) for x in r["rows"]] == [(layout, f) for layout in layouts for f in range(8)]
    report = {"source_commit": source, "rows": []}
    for row in r["rows"]:
        combined(row["proof"])
        assert row["baseline"] == row["restored"] != row["candidate"]
        key = f'{row["layout"]}_f{row["faction"]}'
        files = [folder / f"{tag}_{key}.png" for tag in ("satin", "latches", "restored")]
        frames = []
        for file in files:
            with Image.open(file) as im:
                frames.append(im.convert("RGBA"))
        a, b, c = frames
        assert a.size == b.size == c.size
        assert a.tobytes() == c.tobytes(), key
        changed = sum(x != y for x, y in zip(a.getdata(), b.getdata()))
        assert changed > 0, key
        report["rows"].append({"key": key, "changed": changed, "rgba_restore_sha256": hashlib.sha256(a.tobytes()).hexdigest(), "frame_sha256": [hashlib.sha256(f.read_bytes()).hexdigest() for f in files]})
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    print("PASS A08 INTEGRAL LATCHES: 48 native frames and 16 exact RGBA restores")

if __name__ == "__main__":
    source = os.environ["TARVOKA_QA_SOURCE"]
    audit(Path("build/qa/a08-integral-latches-studio"), source)
