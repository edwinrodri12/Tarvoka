"""Independent eight-layer Studio receipt and exact RGBA return audit."""
import hashlib
import json
import os
from pathlib import Path
from PIL import Image
from review_a08_integral_latches_studio import combined as seven_combined

def combined(p):
    assert (p["triangles_added"], p["mesh_delta"], p["material_delta"], p["texture_delta"], p["decoded_texture_bytes_added"], p["additional_shared_cache_bytes"]) == (1000, 0, 2, 6, 524296, 699048)
    seven_combined(p["assembly"])
    c=p["coating"]
    assert all(c[k]==0 for k in ("triangles_added","mesh_delta","material_delta","active_texture_delta","active_decoded_bytes_delta"))
    assert c["additional_shared_cache_bytes"]==699048 and c["normal_unchanged"] and c["faction_repaint_preserved"] and len(c["paths"])==4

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
        files = [folder / f"{tag}_{key}.png" for tag in ("satin", "coated", "restored")]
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
    print("PASS A08 INTEGRAL COATED: 48 native frames and 16 exact RGBA restores")

if __name__ == "__main__":
    source = os.environ["TARVOKA_QA_SOURCE"]
    audit(Path("build/qa/a08-integral-coated-studio"), source)
