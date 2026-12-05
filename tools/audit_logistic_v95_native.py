"""Independent raster audit of the 12 native Godot V95 macro captures."""
import argparse
import hashlib
import json
import re
import tempfile
from collections import deque
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

SIZE = (840, 700)
FACTIONS = (0, 5)
ANGLES = (-1, 0, 1)
SOURCE_PATHS = {
    "scripts/ui/LogisticStudioCanteenReview.gd",
    "tests/test_logistic_studio_v95_candidate.gd",
    "scripts/ui/LogisticStudioPackReview.gd",
    "scripts/ui/MedicStudioSculptReview.gd",
    "scripts/ui/MedicStudioKitReview.gd",
    "scripts/ui/UnitModels3D.gd",
}
AUDITOR = "tools/audit_logistic_v95_native.py"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def changed_mask(before, after):
    require(before.size == after.size, "different image sizes")
    for image in (before, after):
        require(image.convert("RGBA").getchannel("A").getextrema() == (255, 255),
                "transparent native screenshot")
    r, g, b = ImageChops.difference(before.convert("RGB"), after.convert("RGB")).split()
    # Saturation cannot alter the >24 predicate.
    return ImageChops.add(ImageChops.add(r, g), b).point(lambda n: 255 if n > 24 else 0).tobytes()


def components(mask, size):
    width, height = size
    pending = bytearray(mask)
    found = []
    for start, value in enumerate(pending):
        if not value:
            continue
        pending[start] = 0
        queue = deque([start])
        count = 0
        left, top, right, bottom = width, height, 0, 0
        while queue:
            index = queue.popleft()
            y, x = divmod(index, width)
            count += 1
            left, top = min(left, x), min(top, y)
            right, bottom = max(right, x + 1), max(bottom, y + 1)
            for valid, nxt in ((x > 0, index - 1), (x + 1 < width, index + 1),
                               (y > 0, index - width), (y + 1 < height, index + width)):
                if valid and pending[nxt]:
                    pending[nxt] = 0
                    queue.append(nxt)
        found.append((count, [left, top, right, bottom]))
    return sorted(found, reverse=True)


def pair_metrics(mask, size):
    width, height = size
    area = width * height
    require(len(mask) == area, "wrong native mask dimensions")
    total = mask.count(255)
    require(0.03 <= total / area <= 0.12, "unchanged or broadly altered native frame")
    parts = components(mask, size)
    require(len(parts) >= 2, "two separate changed canteens required")
    main = sorted(parts[:2], key=lambda p: p[1][0])
    for count, (left, top, right, bottom) in main:
        require(0.015 <= count / area <= 0.10, "missing or oversized canteen change")
        require(0 < left < right < width and 0 < top < bottom < height, "clipped canteen")
    require(main[0][1][2] < width / 2 < main[1][1][0], "canteens not isolated on opposite sides")
    residual = total - sum(p[0] for p in main)
    require(residual / total <= 0.01, "unexpected raster changes outside two main canteens")
    return {"changed_pixels": total, "parts": [{"pixels": n, "bbox": box} for n, box in main],
            "residual_pixels": residual}


def similarity(a, b):
    require(len(a) == len(b), "different mask sizes")
    union = sum(bool(x or y) for x, y in zip(a, b))
    return sum(bool(x and y) for x, y in zip(a, b)) / union if union else 0.0


def angle_metrics(images):
    masks = {f: changed_mask(images["baseline", f], images["candidate", f]) for f in FACTIONS}
    size = images["baseline", 0].size
    results = {str(f): pair_metrics(masks[f], size) for f in FACTIONS}
    same_parts = similarity(masks[0], masks[5])
    require(same_parts >= 0.995, "different canteen changes between faction renders")
    paint = {rev: changed_mask(images[rev, 0], images[rev, 5]) for rev in ("baseline", "candidate")}
    for mask in paint.values():
        require(mask.count(255) >= size[0] * size[1] * 0.015, "missing visible faction paint")
    same_paint = similarity(paint["baseline"], paint["candidate"])
    require(same_paint >= 0.995, "candidate alters faction paint regions")
    overlap = sum(bool(x and y) for x, y in zip(paint["candidate"], masks[0]))
    require(overlap / paint["candidate"].count(255) <= 0.01, "canteen changes overlap faction paint")
    return {"factions": results, "canteen_mask_similarity": same_parts,
            "faction_mask_similarity": same_paint, "paint_overlap_pixels": overlap}


def verify_source(root, expected_commit, source_root=None):
    require(re.fullmatch(r"[0-9a-f]{40}", expected_commit) is not None, "invalid expected commit")
    require((root / "source-commit.txt").read_text().strip() == expected_commit, "wrong native source commit")
    expected = SOURCE_PATHS | ({AUDITOR} if source_root is not None else set())
    seen = set()
    for line in (root / "source.sha256").read_text().splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})  (.+)", line)
        require(match is not None, "malformed native source digest")
        digest, path = match.groups()
        require(path in SOURCE_PATHS | {AUDITOR} and path not in seen, "unexpected native source digest")
        if source_root is not None:
            require(hashlib.sha256((source_root / path).read_bytes()).hexdigest() == digest,
                    "native source digest mismatch: " + path)
        seen.add(path)
    require(expected <= seen, "incomplete native source digest set")


def audit(root, expected_commit, source_root=None):
    verify_source(root, expected_commit, source_root)
    names = {f"{rev}_f{f}_{a}.png" for rev in ("baseline", "candidate") for f in FACTIONS for a in ANGLES}
    require({p.name for p in root.glob("*.png")} == names, "wrong native capture set")
    results = {}
    for angle in ANGLES:
        images = {}
        for rev in ("baseline", "candidate"):
            for f in FACTIONS:
                with Image.open(root / f"{rev}_f{f}_{angle}.png") as image:
                    require(image.format == "PNG" and image.size == SIZE, "wrong native capture format or dimensions")
                    images[rev, f] = image.convert("RGBA")
        results[str(angle)] = angle_metrics(images)
    return {"source_commit": expected_commit, "source_files_checked": source_root is not None,
            "captures": len(names), "angles": results, "pass": True}


def self_test():
    size = (120, 100)
    images = {}
    for rev in ("baseline", "candidate"):
        for f in FACTIONS:
            image = Image.new("RGBA", size, (20, 35, 45, 255))
            draw = ImageDraw.Draw(image)
            for left in (20, 88):
                draw.rectangle((left, 50, left + 10, 70), fill=(160, 160, 160, 255) if rev == "baseline" else (80, 130, 70, 255))
            draw.rectangle((40, 20, 80, 30), fill=(50, 110, 240, 255) if f == 0 else (230, 130, 40, 255))
            images[rev, f] = image
    result = angle_metrics(images)
    require(result["canteen_mask_similarity"] == result["faction_mask_similarity"] == 1, "valid synthetic pair failed")
    def rejects(check):
        try:
            check()
        except ValueError:
            return
        raise AssertionError("invalid native evidence accepted")
    rejects(lambda: angle_metrics(images | {("candidate", 0): images["baseline", 0]}))
    rejects(lambda: angle_metrics(images | {("candidate", 5): images["candidate", 0]}))
    altered = images["candidate", 0].copy()
    ImageDraw.Draw(altered).rectangle((44, 80, 74, 90), fill=(255, 255, 255, 255))
    rejects(lambda: angle_metrics(images | {("candidate", 0): altered}))
    clipped = images["candidate", 0].copy()
    clipped.putpixel((5, 5), (1, 1, 1, 0))
    rejects(lambda: changed_mask(images["baseline", 0], clipped))
    rejects(lambda: changed_mask(images["baseline", 0], Image.new("RGB", (10, 10))))
    wrong = images["candidate", 5].copy()
    ImageDraw.Draw(wrong).rectangle((40, 20, 80, 30), fill=(50, 110, 240, 255))
    rejects(lambda: angle_metrics(images | {("candidate", 5): wrong}))
    single = images["candidate", 0].copy()
    single.paste(images["baseline", 0].crop((88, 50, 99, 71)), (88, 50))
    rejects(lambda: angle_metrics(images | {("candidate", 0): single}))
    print("PASS: 8 native raster controls")
    with tempfile.TemporaryDirectory() as temporary:
        repo = Path(temporary) / "repo"
        root = Path(temporary) / "evidence"
        root.mkdir()
        commit = "a" * 40
        (root / "source-commit.txt").write_text(commit + "\n")
        rows = []
        for path in sorted(SOURCE_PATHS | {AUDITOR}):
            target = repo / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(path)
            rows.append(hashlib.sha256(target.read_bytes()).hexdigest() + "  " + path)
        source = root / "source.sha256"
        def write(records):
            source.write_text("\n".join(records) + "\n")
        write(rows)
        verify_source(root, commit, repo)
        rejects(lambda: verify_source(root, "b" * 40, repo))
        write(rows + rows[:1])
        rejects(lambda: verify_source(root, commit, repo))
        write(rows + ["b" * 64 + "  ../outside"])
        rejects(lambda: verify_source(root, commit, repo))
        write([row for row in rows if not row.endswith(AUDITOR)])
        rejects(lambda: verify_source(root, commit, repo))
        verify_source(root, commit)
        write(rows)
        (repo / AUDITOR).write_text("changed")
        rejects(lambda: verify_source(root, commit, repo))
    print("PASS: 7 native source controls")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path)
    parser.add_argument("--expected-commit")
    parser.add_argument("--source-root", type=Path)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.directory:
        if not args.expected_commit:
            parser.error("native audit requires --expected-commit")
        print(json.dumps(audit(args.directory, args.expected_commit, args.source_root), indent=2))
    elif not args.self_test:
        parser.error("provide directory or --self-test")
