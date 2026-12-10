"""Audit real native A08 prototype renders; no aesthetic score."""
import argparse
import hashlib
import json
import math
import os
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ANGLES = ("front", "rear", "left", "right", "top", "bottom", "three_quarter")
MACROS = ("oblique", "side", "front")
DEFAULT = Path("build/qa/a08-forward-profile-prototype")


def open_rgb(path):
    with Image.open(path) as image:
        image.load()
        return image.convert("RGB")


def pixel_proof(before, after, rect=None):
    if before.size != after.size:
        raise ValueError("inconsistent framebuffer size")
    delta = ImageChops.difference(before, after)
    bbox = delta.getbbox()
    count = sum(any(px) for px in delta.getdata())
    outside = 0
    if rect is not None:
        x0, y0, x1, y1 = rect
        width, height = before.size
        if not (0 <= x0 < x1 <= width and 0 <= y0 < y1 <= height):
            raise ValueError(f"invalid projected support: {rect}")
        if bbox is not None:
            strips = ((0, 0, width, y0), (0, y1, width, height),
                      (0, y0, x0, y1), (x1, y0, width, y1))
            outside = sum(sum(any(px) for px in delta.crop(box).getdata())
                          for box in strips if box[0] < box[2] and box[1] < box[3])
    return {"changed": count, "outside": outside, "bbox": bbox}


def self_test():
    a = Image.new("RGB", (8, 8), (10, 20, 30))
    b = a.copy()
    b.putpixel((3, 3), (10, 21, 30))
    assert pixel_proof(a, b, [2, 2, 4, 4]) == {
        "changed": 1, "outside": 0, "bbox": (3, 3, 4, 4)}
    b.putpixel((4, 3), (10, 20, 31))
    assert pixel_proof(a, b, [2, 2, 4, 4])["outside"] == 1
    assert pixel_proof(a, a)["changed"] == 0
    try:
        pixel_proof(a, b, [0, 0, 9, 8])
    except ValueError:
        pass
    else:
        raise AssertionError("out-of-bounds support accepted")
    # Exercise real sheet generation on the installed Pillow, not just diffs.
    with tempfile.TemporaryDirectory() as directory:
        folder = Path(directory)
        a.save(folder / "a.png")
        b.save(folder / "b.png")
        sheet(folder, "fixture", ["a.png", "b.png"], ["before", "after"])
        assert open_rgb(folder / "fixture.png").size == (960, 378)
    print("PASS A08 FORWARD PROFILE RASTER FIXTURES")


def sheet(folder, name, paths, labels):
    width, height = 480, 350
    canvas = Image.new("RGB", (width * len(paths), height + 28), "#14232c")
    draw = ImageDraw.Draw(canvas)
    for i, (path, label) in enumerate(zip(paths, labels)):
        image = open_rgb(folder / path)
        image.thumbnail((width - 12, height - 12), getattr(Image, "Resampling", Image).LANCZOS)
        canvas.paste(image, (i * width + (width - image.width) // 2,
                             (height - image.height) // 2))
        draw.text((i * width + 12, height + 6), label, fill="white")
    canvas.save(folder / (name + ".png"))


def audit(folder, source):
    receipt = json.loads((folder / "receipt.json").read_text())
    assert receipt["source_commit"] == source and receipt["failures"] == 0
    expected = [(lod, faction) for lod in (6, 8, 13) for faction in range(-1, 8)]
    assert [(r["lod"], r["faction"]) for r in receipt["variants"]] == expected
    for row in receipt["variants"]:
        assert row["active"] is (row["lod"] == 13)
        if row["active"]:
            p = row["proof"]
            assert 0 < p["triangles_added"] <= 448
            assert math.isfinite(p["support_error"]) and 0 <= p["support_error"] <= 0.00001
            assert math.isfinite(p["query_error"]) and 0 <= p["query_error"] <= 0.0002
            assert math.isfinite(p["minimum_seat"]) and p["minimum_seat"] >= 0.003
            assert math.isfinite(p["minimum_raise"]) and p["minimum_raise"] >= 0.015
            assert p["support_samples"] == 168
            assert math.isfinite(p["minimum_sampled_clearance"]) and p["minimum_sampled_clearance"] >= 0.001
            assert p["opaque"] is True and p["mesh_delta"] == p["material_delta"] == 0
    assert receipt["before"] == receipt["restored"]
    assert receipt["before"]["frames"] == receipt["candidate"]["frames"]
    assert set(receipt["rects"]) == set(ANGLES)
    before = receipt["before"]["metrics"]
    after = receipt["candidate"]["metrics"]
    assert before["triangles"] == 5756
    assert after["triangles"] - before["triangles"] == receipt["proof"]["triangles_added"]
    assert {k: v for k, v in before.items() if k != "triangles"} == {
        k: v for k, v in after.items() if k != "triangles"}
    names = [f"{tag}_{angle}.png" for tag in ("bastion", "before", "candidate", "restored")
             for angle in ANGLES]
    names += [f"{tag}_macro_{angle}.png" for tag in ("before", "candidate", "restored")
              for angle in MACROS]
    assert len(names) == 37
    assert set(p.name for p in folder.glob("*.png")) >= set(names)
    report = {"source_commit": source, "frames": {
        name: hashlib.sha256((folder / name).read_bytes()).hexdigest() for name in names},
        "views": {}, "macros": {}}
    for angle in ANGLES:
        a, b, c = [open_rgb(folder / f"{tag}_{angle}.png")
                   for tag in ("before", "candidate", "restored")]
        report["views"][angle] = {
            "change": pixel_proof(a, b, receipt["rects"][angle]),
            "restore": pixel_proof(a, c)}
        sheet(folder, f"comparison_{angle}",
              [f"bastion_{angle}.png", f"before_{angle}.png", f"candidate_{angle}.png"],
              ["Bastion V25", "A08 satin predecessor", "A08 forward profile prototype"])
    for angle in MACROS:
        a, b, c = [open_rgb(folder / f"{tag}_macro_{angle}.png")
                   for tag in ("before", "candidate", "restored")]
        report["macros"][angle] = {"change": pixel_proof(a, b), "restore": pixel_proof(a, c)}
        sheet(folder, f"macro_comparison_{angle}",
              [f"{tag}_macro_{angle}.png" for tag in ("before", "candidate", "restored")],
              ["A08 satin", "Rounded nose experiment", "Exact restored"])
    (folder / "raster.json").write_text(json.dumps(report, indent=2) + "\n")
    for angle, row in report["views"].items():
        assert row["change"]["outside"] == 0, (angle, row)
        assert row["restore"]["changed"] == 0, (angle, row)
    for angle in ("front", "left", "right", "three_quarter"):
        assert report["views"][angle]["change"]["changed"] > 0, angle
    for angle, row in report["macros"].items():
        assert row["change"]["changed"] > 0 and row["restore"]["changed"] == 0, (angle, row)
    print("PASS A08 FORWARD PROFILE REAL RASTERS: 37 source frames, 10 exact restorations")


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
