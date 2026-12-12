"""Independently measure a two-body, same-instance service housing diagnostic."""
import argparse
import json
from pathlib import Path

from review_m03_cross_proof import commit, digest, need, read_zip, sha
from review_m03_material_delta import native_frame_rgb, receipts

WIDTH, HEIGHT = 900, 650
MODES = ("baseline", "satin_pair", "uv_left", "uv_right", "uv_pair",
         "baseline_restored")
CASES = {(f, a, m) for f in (-1, 0) for a in range(3) for m in MODES}
ART = "scripts/ui/M03CorvetteV1.gd"
TEST = "tests/test_m03_service_housing_diagnosis.gd"
PREFIX = "build/qa/m03-service-housing-diagnosis/"


def rectangle(value, width, height):
    need(isinstance(value, list) and len(value) == 4
         and all(type(v) is int for v in value), "invalid housing rectangle")
    x, y, w, h = value
    need(x >= 0 and y >= 0 and w > 0 and h > 0
         and x+w <= width and y+h <= height, "housing rectangle outside raster")
    return x, y, x+w, y+h


def metrics(a, b, regions, width=WIDTH, height=HEIGHT):
    need(len(a) == len(b) == width*height*3, "RGB size")
    boxes = [rectangle(region, width, height) for region in regions]
    result = dict(exact=a == b, changed=0, over_3=0, max_delta=0)
    outside = 0
    if a == b:
        return result, outside
    stride = width*3
    for y in range(height):
        start = y*stride
        before, after = a[start:start+stride], b[start:start+stride]
        if before == after:
            continue
        for i in range(0, stride, 3):
            d = max(abs(before[i+j]-after[i+j]) for j in range(3))
            if not d:
                continue
            result["changed"] += 1
            result["over_3"] += int(d > 3)
            result["max_delta"] = max(result["max_delta"], d)
            x = i//3
            if d > 3 and not any(x0 <= x < x1 and y0 <= y < y1
                                 for x0, y0, x1, y1 in boxes):
                outside += 1
    return result, outside


def verify_case(rows, frames, width=WIDTH, height=HEIGHT):
    need(set(rows) == set(frames) == set(MODES), "missing intervention modes")
    first = rows["baseline"]
    left, right = first["left_region"], first["right_region"]
    rectangle(left, width, height)
    rectangle(right, width, height)
    stats = {}
    for m in MODES:
        row = rows[m]
        need(row["left_region"] == left and row["right_region"] == right,
             "projection changed during intervention")
        need(row["triangles_per_body"] == 60 and row["protected_parts"] == 18,
             "wrong geometry or protected hardware inventory")
        regions = [left] if m == "uv_left" else [right] if m == "uv_right" else [left, right]
        actual, outside = metrics(frames["baseline"], frames[m], regions, width, height)
        need(actual == row["stats"] and outside == row["outside_over_3"],
             "pixel receipt mismatch")
        need(outside == 0, "material intervention escaped its own housing")
        if m in ("baseline", "baseline_restored"):
            need(actual["exact"], "original framebuffer not restored")
        if m in ("satin_pair", "uv_pair"):
            need(actual["over_3"] > 0, "paired intervention not visible")
        stats[m] = actual
    return stats


def audit(path, expected, checkout):
    need(digest(expected) and sha(path.read_bytes()) == expected, "archive SHA")
    archive = read_zip(path)
    need(commit(checkout) and archive["checkout.txt"].decode().strip() == checkout,
         "checkout identity")
    need(receipts(archive["source-sha256.txt"]) ==
         {p: sha(Path(p).read_bytes()) for p in (ART, TEST)}, "source identities")
    report = json.loads(archive["stability.json"])
    rows = report["records"]
    need(report["threshold_rgb"] == 3 and len(rows) == 36, "record count")
    keys = [(r["faction"], r["angle"], r["mode"]) for r in rows]
    need(all(type(f) is int and type(a) is int for f, a, _ in keys)
         and set(keys) == CASES, "case inventory")
    names = {f"{f}_{a}_{m}.png" for f, a, m in CASES}
    hashes = receipts(archive["raster-sha256.txt"])
    need(set(hashes) == {PREFIX+n for n in names|{"stability.json"}}, "receipt inventory")
    need({n for n in archive if n.endswith(".png")} == names, "PNG inventory")
    need(all(sha(archive[n]) == hashes[PREFIX+n] for n in names|{"stability.json"}),
         "raster SHA")
    by_key = dict(zip(keys, rows))
    results = []
    for f in (-1, 0):
        for a in range(3):
            decoded, group = {}, {}
            for m in MODES:
                row = by_key[f, a, m]
                name = f"{f}_{a}_{m}.png"
                need(row["file"] == name, "record filename")
                decoded[m] = native_frame_rgb(name, archive[name])
                group[m] = row
            results.append(dict(faction=f, angle=a,
                                metrics=verify_case(group, decoded)))
    # A single body can be occluded from one camera. Require an actual
    # visible independent intervention on both bodies in every variant.
    for f in (-1, 0):
        for side in ("uv_left", "uv_right"):
            need(any(r["metrics"][side]["over_3"] > 0 for r in results
                     if r["faction"] == f), "missing independently visible housing")
    return dict(checkout=checkout, archive_sha256=expected, frames=36,
                localized_interventions=24, exact_restorations=6,
                triangles_per_body=60, protected_parts=18, cases=results,
                scope="diagnostic only; no production art or artistic approval")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive", type=Path)
    p.add_argument("sha256")
    p.add_argument("checkout")
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    result = audit(a.archive, a.sha256, a.checkout)
    a.output.write_text(json.dumps(result, indent=2, sort_keys=True)+"\n")
    print("PASS independent M03 service housing: 36 decoded PNGs, 24 localized interventions, six exact restorations")


if __name__ == "__main__":
    main()
