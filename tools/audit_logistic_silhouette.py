"""Independent offline pixel audit for the logistic Studio WebGL evidence.
Requires Pillow. Run with an extracted logistic-browser artifact directory.
This measures a connected silhouette, not artistic quality or animation.
"""
import argparse
import hashlib
import json
import math
import re
import tempfile
from collections import deque
from pathlib import Path

from PIL import Image, ImageDraw

BACKGROUND = (20, 35, 45)
SIZES = {"desktop": (1280, 720), "landscape-mobile": (844, 390)}


def measure(image, holder, pack):
    if len(holder) != 4 or not all(math.isfinite(v) and 0 <= v <= 1 for v in holder):
        raise ValueError("invalid holder")
    w, h = image.size
    x0, y0, x1, y1 = (round(v * n) for v, n in zip(holder, (w, h, w, h)))
    if not (0 <= x0 < x1 <= w and 0 <= y0 < y1 <= h):
        raise ValueError("empty holder")
    if len(pack) != 4 or not all(type(v) is int for v in pack):
        raise ValueError("invalid pack pixels")
    a, b, c, d = pack
    if not (x0 <= a < c <= x1 and y0 <= b < d <= y1):
        raise ValueError("pack outside holder")
    crop = image.convert("RGBA").crop((x0, y0, x1, y1))
    cw, ch = crop.size
    mask = bytearray(int(p[3] == 255 and sum(abs(p[i] - BACKGROUND[i]) for i in range(3)) > 25)
                     for p in crop.getdata())
    # Only examine components intersecting the real pack's projected rectangle.
    best = None
    for y in range(b - y0, d - y0):
        for x in range(a - x0, c - x0):
            start = y * cw + x
            if not mask[start]:
                continue
            mask[start] = 0
            todo = deque([start])
            left = right = x
            top = bottom = y
            overlap = count = 0
            while todo:
                index = todo.popleft()
                yy, xx = divmod(index, cw)
                left, right = min(left, xx), max(right, xx)
                top, bottom = min(top, yy), max(bottom, yy)
                count += 1
                overlap += int(a - x0 <= xx < c - x0 and b - y0 <= yy < d - y0)
                for valid, nxt in ((xx > 0, index - 1), (xx + 1 < cw, index + 1),
                                   (yy > 0, index - cw), (yy + 1 < ch, index + cw)):
                    if valid and mask[nxt]:
                        mask[nxt] = 0
                        todo.append(nxt)
            if best is None or overlap > best[0]:
                best = (overlap, count, left, top, right + 1, bottom + 1)
    if best is None or best[0] / ((c - a) * (d - b)) < 0.15:
        raise ValueError("no connected rendered body at pack")
    overlap, count, left, top, right, bottom = best
    result = {"bbox": [left + x0, top + y0, right + x0, bottom + y0],
              "height_ratio": (bottom - top) / ch, "width_ratio": (right - left) / cw,
              "center_x_ratio": (left + right) / (2 * cw) - 0.5,
              "center_y_ratio": (top + bottom) / (2 * ch) - 0.5,
              "foreground_pixels": count, "pack_overlap_ratio": overlap / ((c - a) * (d - b))}
    # Slightly wider than native AABB limits: silhouette is not an AABB.
    result["pass"] = (0.60 <= result["height_ratio"] <= 0.82
                      and result["width_ratio"] <= 0.85
                      and abs(result["center_x_ratio"]) <= 0.06
                      and abs(result["center_y_ratio"]) <= 0.06
                      and min(left / cw, (cw - right) / cw, top / ch, (ch - bottom) / ch) >= 0.06)
    return result


SOURCE_FILES = {"check_logistic_webgl.cjs", "logistic_webgl_pixels.cjs", "test_logistic_webgl_pixels.cjs"}


def verify_sources(directory, manifest, expected_commit=None):
    commit = manifest.get("source_commit", "")
    if (not isinstance(commit, str) or not re.fullmatch(r"[0-9a-f]{40}", commit)
            or (expected_commit is not None and commit != expected_commit)):
        raise ValueError("wrong source commit")
    for key in ("bundle_sha256", "logistic_kit_sha256"):
        value = manifest.get(key, "")
        if not isinstance(value, str) or not re.fullmatch(r"[0-9a-f]{64}", value):
            raise ValueError("invalid manifest hash: " + key)
    if (manifest.get("logistic_preview_revision") != "V94.5"
            or manifest.get("logistic_entry") != "?unidad=logistico"):
        raise ValueError("wrong logistic manifest identity")
    seen = set()
    for line in (directory / "source.sha256").read_text().splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})  ([a-z_]+\.cjs)", line)
        if not match:
            raise ValueError("malformed source hash record")
        digest, name = match.groups()
        if name not in SOURCE_FILES or name in seen:
            raise ValueError("unexpected or duplicate source record")
        seen.add(name)
        if hashlib.sha256((directory / name).read_bytes()).hexdigest() != digest:
            raise ValueError("source hash mismatch: " + name)
    if seen != SOURCE_FILES:
        raise ValueError("incomplete source hashes")


def audit(directory, expected_commit=None):
    manifest = json.loads((directory / "studio-version.json").read_text())
    verify_sources(directory, manifest, expected_commit)
    results = {}
    for name, size in SIZES.items():
        data = json.loads((directory / f"logistic-{name}.json").read_text())
        model = data["model"]
        if (data["name"] != name or data["source_commit"] != manifest["source_commit"]
                or model["role"] != "infantry_logistic" or model["revision"] != "V94.5"
                or model["lod"] != 13 or model["native_viewport"] is not True or data["errors"]):
            raise ValueError(f"{name}: wrong evidence identity")
        with Image.open(directory / f"logistic-{name}.png") as image:
            if image.format != "PNG" or image.size != size:
                raise ValueError(f"{name}: wrong PNG dimensions")
            results[name] = measure(image, model["holder_normalized"], data["pixel_proof"]["rect"])
    return results


def self_test():
    def sample(box, pack, menu=False):
        image = Image.new("RGB", (200, 200), BACKGROUND)
        draw = ImageDraw.Draw(image)
        if menu:
            draw.rectangle((0, 0, 30, 12), fill=(240, 200, 10))
        if box:
            draw.rectangle(box, fill=(100, 130, 80))
        return measure(image, [0, 0, 1, 1], pack)
    assert sample((75, 25, 125, 174), [85, 70, 115, 120], True)["pass"]
    assert not sample((75, 15, 125, 114), [85, 40, 115, 80])["pass"]
    assert not sample((75, 0, 125, 149), [85, 40, 115, 80])["pass"]
    assert not sample((10, 25, 60, 174), [20, 70, 50, 120])["pass"]
    for box, pack in [(None, [85, 70, 115, 120]), ((75, 25, 125, 174), [-1, 1, 10, 10])]:
        try:
            sample(box, pack)
        except ValueError:
            continue
        raise AssertionError("invalid evidence accepted")
    print("PASS: 6 silhouette self-tests")
    with tempfile.TemporaryDirectory() as root:
        directory = Path(root)
        manifest = {"source_commit": "a" * 40, "bundle_sha256": "b" * 64,
                    "logistic_kit_sha256": "c" * 64, "logistic_preview_revision": "V94.5",
                    "logistic_entry": "?unidad=logistico"}
        records = []
        for name in sorted(SOURCE_FILES):
            (directory / name).write_text(name)
            records.append(hashlib.sha256(name.encode()).hexdigest() + "  " + name)
        hashes = directory / "source.sha256"
        hashes.write_text("\n".join(records) + "\n")
        verify_sources(directory, manifest, "a" * 40)
        def rejects(check):
            try:
                check()
            except ValueError:
                return
            raise AssertionError("invalid provenance accepted")
        rejects(lambda: verify_sources(directory, manifest, "d" * 40))
        rejects(lambda: verify_sources(directory, dict(manifest, bundle_sha256="bad")))
        rejects(lambda: verify_sources(directory, dict(manifest, logistic_entry="?unidad=medico")))
        for invalid in [records[:-1], records + records[:1], records + ["a" * 64 + "  ../evil.cjs"]]:
            hashes.write_text("\n".join(invalid) + "\n")
            rejects(lambda: verify_sources(directory, manifest))
        hashes.write_text("\n".join(records) + "\n")
        (directory / sorted(SOURCE_FILES)[0]).write_text("tampered")
        rejects(lambda: verify_sources(directory, manifest))
    print("PASS: 8 provenance self-tests")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--expected-commit", help="Exact expected build commit (40 lowercase hex characters)")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.directory:
        result = audit(args.directory, args.expected_commit)
        print(json.dumps(result, indent=2))
        raise SystemExit(0 if all(v["pass"] for v in result.values()) else 1)
    if not args.self_test:
        parser.error("provide an evidence directory or --self-test")
