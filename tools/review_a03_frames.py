#!/usr/bin/env python3
"""Create a visual-review sheet from the 28 audited A03 native PNGs.

Usage: python3 tools/review_a03_frames.py build/qa/a03-v1 --output review
Requires Pillow. This is inspection support, not artistic or Android approval.
"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageOps

GROUPS = {
    "angles": ["front", "rear", "left", "right", "top", "bottom", "three_quarter"],
    "factions": [f"faction_{n}" for n in range(8)] + ["faction_restored"],
    "lod": ["lod_6", "lod_8", "lod_13"],
    "motion_damage": ["move_d0", "impact_d1", "idle_d0", "idle_d1", "idle_d2", "idle_d3", "destroy_d4", "destroy_early", "destroy_late"],
}
PAIRS = [("faction_0", "faction_restored"), ("idle_d0", "faction_restored"),
         ("lod_6", "lod_8"), ("lod_8", "lod_13"), ("idle_d0", "move_d0"),
         ("idle_d0", "impact_d1"), ("destroy_early", "destroy_late")]
PAIRS += [(f"idle_d{n}", f"idle_d{n+1}") for n in range(3)]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def load_verified(folder):
    receipt = json.loads((folder / "receipt.json").read_text())
    audit = json.loads((folder / "audit.json").read_text())
    expected = {tag for tags in GROUPS.values() for tag in tags}
    if (audit.get("status") != "native_evidence_pass" or
            not receipt.get("source_commit") or
            audit.get("source_commit") != receipt["source_commit"] or
            receipt.get("failures") != 0 or receipt.get("variants") != 27 or
            set(receipt["frames"]) != expected or set(audit["rgba_sha256"]) != expected or
            {p.stem for p in folder.glob("*.png")} != expected):
        raise ValueError("Incomplete or mismatched native evidence")
    images = {}
    for tag in sorted(expected):
        path = folder / (tag + ".png")
        meta = receipt["frames"][tag]
        if digest(path.read_bytes()) != meta["png_sha256"]:
            raise ValueError(f"PNG digest mismatch: {tag}")
        with Image.open(path) as raw:
            if raw.format != "PNG" or raw.size != (960, 720) or raw.size != (meta["width"], meta["height"]):
                raise ValueError(f"Invalid PNG dimensions: {tag}")
            frame = raw.convert("RGBA")
        if digest(frame.tobytes()) != audit["rgba_sha256"][tag]:
            raise ValueError(f"Decoded pixel digest mismatch: {tag}")
        images[tag] = frame
    return receipt, images


def sheet(images, tags, heading, path):
    w, h = 320, 240
    cols = 3
    rows = (len(tags) + cols - 1) // cols
    canvas = Image.new("RGB", (cols * (w + 16) + 16, rows * (h + 36) + 48), "#191e25")
    draw = ImageDraw.Draw(canvas)
    draw.text((16, 12), heading, fill="white")
    for n, tag in enumerate(tags):
        x, y = 16 + (n % cols) * (w + 16), 36 + (n // cols) * (h + 36)
        # Retain original aspect ratio and composite any transparency explicitly.
        thumb = ImageOps.contain(images[tag], (w, h), Image.Resampling.LANCZOS)
        canvas.paste(thumb, (x, y), thumb)
        draw.text((x, y + h + 5), tag, fill="white")
    canvas.save(path)


def compare(a, b):
    delta = ImageChops.difference(a, b)
    bands = delta.split()
    maximum = bands[0]
    for band in bands[1:]:
        maximum = ImageChops.lighter(maximum, band)
    hist = maximum.histogram()
    total = a.width * a.height
    return {"changed_fraction": round(1 - hist[0] / total, 8),
            "mean_max_channel_delta": round(sum(i * n for i, n in enumerate(hist)) / total, 6),
            "identical": hist[0] == total}


def review(folder, output):
    receipt, images = load_verified(folder)
    checks = {f"{a}__{b}": compare(images[a], images[b]) for a, b in PAIRS}
    for a, b in PAIRS[:2]:
        if not checks[f"{a}__{b}"]["identical"]:
            raise ValueError(f"Exact restoration failed: {a} vs {b}")
    output.mkdir(parents=True, exist_ok=True)
    for group, tags in GROUPS.items():
        sheet(images, tags, f"A03 {receipt['revision']} | {group} | {receipt['source_commit'][:12]}", output / f"{group}.png")
    result = {"source_commit": receipt["source_commit"], "revision": receipt["revision"],
              "frame_count": len(images), "comparisons": checks,
              "artistic_approval": False, "android_runtime_tested": False,
              "manual_review": ["silhouette and proportion", "surface seams and intersections", "plaque legibility and mirroring",
                                "faction contrast", "LOD coherence", "damage and effect continuity"]}
    (output / "review.json").write_text(json.dumps(result, indent=2) + "\n")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    if args.folder.resolve() == args.output.resolve():
        parser.error("output must not overwrite native evidence directory")
    result = review(args.folder, args.output)
    print(f"Verified {result['frame_count']} frames; manual review remains required.")


if __name__ == "__main__":
    main()
