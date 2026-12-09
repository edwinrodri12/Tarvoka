"""Independently verify archived V1.37 radar diagnostic evidence."""
import argparse
import json
import math
from pathlib import Path
from review_m03_cross_proof import need, read_zip, sha
from review_m03_material_delta import native_frame_rgb, receipts

MODES = ("baseline", "satin", "uv_atlas", "baseline_restored")
CASES = {(f, a, m) for f in (-1, 0) for a in range(3) for m in MODES}
ART = "scripts/ui/M03CorvetteV1.gd"
TEST = "tests/test_m03_radar_finish_diagnosis.gd"
PREFIX = "build/qa/m03-radar-finish-diagnosis/"

def delta(a, b):
    need(len(a) == len(b) and len(a) > 0 and len(a) % 3 == 0, "RGB size")
    changed = over = maximum = 0
    for i in range(0, len(a), 3):
        d = max(abs(a[i+j]-b[i+j]) for j in range(3))
        changed += int(d > 0)
        over += int(d > 3)
        maximum = max(maximum, d)
    return dict(exact=a == b, changed=changed, over_3=over, max_delta=maximum)

def audit(path, expected, checkout):
    need(sha(path.read_bytes()) == expected, "archive SHA")
    archive = read_zip(path)
    need(archive["checkout.txt"].decode().strip() == checkout, "checkout identity")
    need(receipts(archive["source-sha256.txt"]) ==
         {p: sha(Path(p).read_bytes()) for p in (ART, TEST)}, "source identities")
    report = json.loads(archive["stability.json"])
    rows = report["records"]
    need(report["threshold_rgb"] == 3 and len(rows) == 24, "record count")
    keys = [(r["faction"], r["angle"], r["mode"]) for r in rows]
    need(all(type(f) is int and type(a) is int for f,a,_ in keys)
         and set(keys) == CASES, "case inventory")
    names = {f"{f}_{a}_{m}.png" for f,a,m in CASES}
    hashes = receipts(archive["raster-sha256.txt"])
    need(set(hashes) == {PREFIX+n for n in names|{"stability.json"}}, "receipt inventory")
    need({n for n in archive if n.endswith(".png")} == names, "PNG inventory")
    need(all(sha(archive[n]) == hashes[PREFIX+n] for n in names|{"stability.json"}), "raster SHA")
    by_key = dict(zip(keys, rows))
    results = []
    triangle_counts = set()
    for f in (-1, 0):
        for a in range(3):
            decoded = {}
            geometry = set()
            for m in MODES:
                row = by_key[f,a,m]
                name = f"{f}_{a}_{m}.png"
                need(row["file"] == name, "record filename")
                decoded[m] = native_frame_rgb(name, archive[name])
                t = row["triangles"]
                nd, ue, yaw = (row[k] for k in ("max_normal_delta", "max_normal_unit_error", "radar_yaw"))
                need(type(t) is int and t > 0 and all(math.isfinite(x) for x in (nd,ue,yaw))
                     and 0 <= nd <= .0002 and 0 <= ue <= .0002, "geometry receipt")
                geometry.add((t,nd,ue,yaw))
                triangle_counts.add(t)
            need(len(geometry) == 1, "geometry differs between finishes")
            metrics = {}
            for m in MODES:
                actual = delta(decoded["baseline"], decoded[m])
                need(actual == by_key[f,a,m]["stats"], "pixel receipt mismatch")
                if m in ("baseline","baseline_restored"):
                    need(actual["exact"], "restoration differs")
                else:
                    need(actual["over_3"] > 0, "invisible material intervention")
                metrics[m] = actual
            results.append(dict(faction=f, angle=a, metrics=metrics))
        yaws = [by_key[f,a,"baseline"]["radar_yaw"] for a in range(3)]
        need(abs(yaws[0]-yaws[1]) < .001 and abs((yaws[2]-yaws[0])-37) < .001, "rotated pose absent")
    need(len(triangle_counts) == 1, "triangle inventory differs by case")
    return dict(checkout=checkout, archive_sha256=expected, frames=24,
                visible_interventions=12, exact_restorations=6,
                triangles=next(iter(triangle_counts)), cases=results)

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("sha256")
    p.add_argument("checkout")
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    result = audit(args.archive, args.sha256, args.checkout)
    args.output.write_text(json.dumps(result, indent=2, sort_keys=True)+"\n")
    print("PASS independent M03 radar: 24 decoded PNGs, 12 visible interventions, six exact restorations")

if __name__ == "__main__":
    main()
