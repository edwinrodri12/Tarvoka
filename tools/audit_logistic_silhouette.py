"""Independent offline pixel audit for the logistic Studio WebGL evidence.
Requires Pillow. Run with an extracted logistic-browser artifact directory.
This measures a connected silhouette, not artistic quality or animation.
"""
import argparse
import hashlib
import json
import math
import re
import shutil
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
V95_SOURCE = "check_logistic_v95_webgl.cjs"
V95_FIELDS = {"logistic_v95_revision", "logistic_v95_entry", "logistic_v95_kit_sha256"}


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
    expected_sources = set(SOURCE_FILES)
    # Only an explicitly versioned manifest can add the fourth source.
    # The established V94.5-only artifact contract stays exactly three files.
    if V95_FIELDS.intersection(manifest):
        digest = manifest.get("logistic_v95_kit_sha256")
        if (manifest.get("logistic_v95_revision") != "V95-review"
                or manifest.get("logistic_v95_entry") != "?unidad=logistico&arte=v95"
                or not isinstance(digest, str) or not re.fullmatch(r"[0-9a-f]{64}", digest)):
            raise ValueError("invalid V95 review manifest")
        expected_sources.add(V95_SOURCE)
    seen = set()
    for line in (directory / "source.sha256").read_text().splitlines():
        match = re.fullmatch(r"([0-9a-f]{64})  ([a-z_0-9]+\.cjs)", line)
        if not match:
            raise ValueError("malformed source hash record")
        digest, name = match.groups()
        if name not in expected_sources or name in seen:
            raise ValueError("unexpected or duplicate source record")
        seen.add(name)
        if hashlib.sha256((directory / name).read_bytes()).hexdigest() != digest:
            raise ValueError("source hash mismatch: " + name)
    if seen != expected_sources:
        raise ValueError("incomplete source hashes")


def verify_native_receipt(model):
    """Reject invalid native evidence independently of screenshot comparison."""
    exact = {"role": "infantry_logistic", "revision": "V94.5", "lod": 13,
             "native_viewport": True, "review_only": True, "physical_pack": True,
             "faction_paint_valid": True, "pack_parts": 3, "pack_triangles": 240,
             "transparent_meshes": []}
    for key, expected in exact.items():
        if type(model.get(key)) is not type(expected) or model[key] != expected:
            raise ValueError("invalid native receipt: " + key)
    for key in ("viewport_width", "viewport_height", "visible_meshes"):
        if type(model.get(key)) is not int or model[key] <= (50 if key == "visible_meshes" else 0):
            raise ValueError("invalid native receipt: " + key)
    def finite(value):
        return type(value) in (int, float) and math.isfinite(value)
    rear = model.get("rear_alignment")
    if not finite(rear) or not 0.65 < rear <= 1.00001:
        raise ValueError("invalid native rear alignment")
    framing = model.get("framing")
    if not isinstance(framing, dict) or framing.get("focus") != "general":
        raise ValueError("invalid native focus")
    for key in ("height_ratio", "width_ratio", "center_x_ratio", "center_y_ratio"):
        if not finite(framing.get(key)):
            raise ValueError("invalid native framing: " + key)
    if not (0.65 <= framing["height_ratio"] <= 0.79 and 0 < framing["width_ratio"] <= 0.83
            and abs(framing["center_x_ratio"]) < 0.02 and abs(framing["center_y_ratio"]) < 0.02):
        raise ValueError("invalid native full-body framing")


def audit(directory, expected_commit=None, predeploy=None):
    if predeploy is not None and expected_commit is None:
        raise ValueError("public evidence requires an explicit expected commit")
    source = predeploy if predeploy is not None else directory
    manifest = json.loads((source / "studio-version.json").read_text())
    verify_sources(source, manifest, expected_commit)
    if predeploy is not None:
        if directory.resolve() == source.resolve():
            raise ValueError("public and pre-deploy evidence must be separate directories")
        baseline = audit(source, expected_commit)
        if not all(item["pass"] for item in baseline.values()):
            raise ValueError("pre-deploy silhouette failed")
    results = {}
    for name, size in SIZES.items():
        data = json.loads((directory / f"logistic-{name}.json").read_text())
        model = data["model"]
        if (data["name"] != name or data["source_commit"] != manifest["source_commit"]
                or model["role"] != "infantry_logistic" or model["revision"] != "V94.5"
                or model["lod"] != 13 or model["native_viewport"] is not True or data["errors"]):
            raise ValueError(f"{name}: wrong evidence identity")
        verify_native_receipt(model)
        if predeploy is not None:
            tested = json.loads((source / f"logistic-{name}.json").read_text())["model"]
            for key in ("faction", "faction_paint_valid", "lod", "native_viewport",
                        "pack_parts", "pack_triangles", "physical_pack", "review_only",
                        "revision", "role", "transparent_meshes", "visible_meshes",
                        "viewport_width", "viewport_height"):
                if key not in model or key not in tested or type(model[key]) is not type(tested[key]) or model[key] != tested[key]:
                    raise ValueError(f"{name}: public identity mismatch: {key}")
            for key in ("height_ratio", "width_ratio", "center_x_ratio", "center_y_ratio"):
                actual, prior = model["framing"][key], tested["framing"][key]
                if not math.isfinite(actual) or not math.isfinite(prior) or abs(actual - prior) > 0.005:
                    raise ValueError(f"{name}: public framing mismatch: {key}")
            if model["framing"]["focus"] != "general" or not 0.65 < model["rear_alignment"] <= 1.00001:
                raise ValueError(f"{name}: public focus or orientation mismatch")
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
    v95_source_self_test()
    public_pair_self_test()


def v95_source_self_test():
    # Synthetic provenance controls only; not real V95 render evidence.
    with tempfile.TemporaryDirectory() as root:
        directory = Path(root)
        legacy = {"source_commit": "a" * 40, "bundle_sha256": "b" * 64,
                  "logistic_kit_sha256": "c" * 64, "logistic_preview_revision": "V94.5",
                  "logistic_entry": "?unidad=logistico"}
        candidate = dict(legacy, logistic_v95_revision="V95-review",
                         logistic_v95_entry="?unidad=logistico&arte=v95",
                         logistic_v95_kit_sha256="d" * 64)
        records = []
        for name in sorted(SOURCE_FILES | {V95_SOURCE}):
            (directory / name).write_text(name)
            records.append(hashlib.sha256(name.encode()).hexdigest() + "  " + name)
        hashes = directory / "source.sha256"
        def write(rows):
            hashes.write_text("\n".join(rows) + "\n")
        def rejects(manifest):
            try:
                verify_sources(directory, manifest)
            except ValueError:
                return
            raise AssertionError("invalid V95 provenance accepted")
        write(records)
        verify_sources(directory, candidate, "a" * 40)
        rejects(legacy)  # fourth source without explicit manifest contract
        for key in sorted(V95_FIELDS):
            incomplete = dict(candidate)
            del incomplete[key]
            rejects(incomplete)
        rejects(dict(candidate, logistic_v95_revision="V95"))
        rejects(dict(candidate, logistic_v95_entry="?unidad=g16"))
        rejects(dict(candidate, logistic_v95_kit_sha256="bad"))
        write([row for row in records if not row.endswith(V95_SOURCE)])
        rejects(candidate)
        verify_sources(directory, legacy, "a" * 40)
        write(records + [next(row for row in records if row.endswith(V95_SOURCE))])
        rejects(candidate)
        write(records + ["a" * 64 + "  unexpected95.cjs"])
        rejects(candidate)
        write(records)
        (directory / V95_SOURCE).write_text("tampered")
        rejects(candidate)
    print("PASS: 13 V95 source provenance controls")


def public_pair_self_test():
    # Synthetic public replay; never report this as a real deployment.
    with tempfile.TemporaryDirectory() as root:
        pre = Path(root) / "pre"
        public = Path(root) / "public"
        pre.mkdir()
        public.mkdir()
        commit = "a" * 40
        manifest = {"source_commit": commit, "bundle_sha256": "b" * 64,
                    "logistic_kit_sha256": "c" * 64, "logistic_preview_revision": "V94.5",
                    "logistic_entry": "?unidad=logistico"}
        (pre / "studio-version.json").write_text(json.dumps(manifest))
        records = []
        for name in sorted(SOURCE_FILES):
            (pre / name).write_text(name)
            records.append(hashlib.sha256(name.encode()).hexdigest() + "  " + name)
        (pre / "source.sha256").write_text("\n".join(records) + "\n")
        for name, (w, h) in SIZES.items():
            image = Image.new("RGB", (w, h), BACKGROUND)
            ImageDraw.Draw(image).rectangle((round(w * .40), round(h * .125),
                                            round(w * .60) - 1, round(h * .875) - 1),
                                           fill=(100, 130, 80))
            png = f"logistic-{name}.png"
            image.save(pre / png)
            shutil.copyfile(pre / png, public / png)
            receipt = {"name": name, "source_commit": commit, "errors": [],
                       "model": {"role": "infantry_logistic", "revision": "V94.5", "lod": 13,
                                 "native_viewport": True, "faction": 0, "faction_paint_valid": True,
                                 "pack_parts": 3, "pack_triangles": 240, "physical_pack": True,
                                 "review_only": True, "transparent_meshes": [], "visible_meshes": 115,
                                 "viewport_width": w, "viewport_height": h, "rear_alignment": .97,
                                 "holder_normalized": [0, 0, 1, 1],
                                 "framing": {"height_ratio": .78, "width_ratio": .20,
                                             "center_x_ratio": 0., "center_y_ratio": 0., "focus": "general"}},
                       "pixel_proof": {"rect": [round(w * .45), round(h * .4),
                                                round(w * .55), round(h * .6)]}}
            for folder in (pre, public):
                (folder / f"logistic-{name}.json").write_text(json.dumps(receipt))
        assert all(v["pass"] for v in audit(public, commit, pre).values())

        def rejects(check):
            try:
                check()
            except ValueError:
                return
            raise AssertionError("invalid public replay accepted")

        rejects(lambda: audit(public, predeploy=pre))
        rejects(lambda: audit(pre, commit, pre))
        rejects(lambda: audit(public, "d" * 40, pre))
        path = public / "logistic-desktop.json"
        original = path.read_text()
        for key, value in (("source_commit", "d" * 40), ("name", "wrong"), ("errors", ["error"])):
            data = json.loads(original)
            data[key] = value
            path.write_text(json.dumps(data))
            rejects(lambda: audit(public, commit, pre))
        for key, value in (("pack_triangles", 239), ("visible_meshes", 114), ("faction", 1),
                           ("native_viewport", False), ("transparent_meshes", ["fake"]),
                           ("viewport_width", 950), ("rear_alignment", .2), ("physical_pack", False)):
            data = json.loads(original)
            data["model"][key] = value
            path.write_text(json.dumps(data))
            rejects(lambda: audit(public, commit, pre))
        for key, value in (("height_ratio", .60), ("center_y_ratio", .1), ("focus", "head")):
            data = json.loads(original)
            data["model"]["framing"][key] = value
            path.write_text(json.dumps(data))
            rejects(lambda: audit(public, commit, pre))
        path.write_text(original)
        # Both captures can agree on bad metadata. A match is not validity.
        pre_path = pre / "logistic-desktop.json"
        pre_original = pre_path.read_text()
        for key, value in (("pack_triangles", 239), ("visible_meshes", 50),
                           ("physical_pack", False), ("review_only", False),
                           ("faction_paint_valid", False), ("native_viewport", 1),
                           ("viewport_width", 0), ("rear_alignment", float("nan")),
                           ("transparent_meshes", ["fake"])):
            data = json.loads(original)
            data["model"][key] = value
            for target in (pre_path, path):
                target.write_text(json.dumps(data))
            rejects(lambda: audit(pre, commit))
            rejects(lambda: audit(public, commit, pre))
        pre_path.write_text(pre_original)
        path.write_text(original)
        print("PASS: 18 shared-invalid native receipt controls")
        Image.new("RGB", SIZES["desktop"], BACKGROUND).save(public / "logistic-desktop.png")
        rejects(lambda: audit(public, commit, pre))
    print("PASS: 19 public pair self-tests")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", nargs="?", type=Path)
    parser.add_argument("--self-test", action="store_true")
    parser.add_argument("--expected-commit", help="Exact expected build commit (40 lowercase hex characters)")
    parser.add_argument("--predeploy", type=Path, help="Verified pre-deploy archive directory for comparison with public PNG/JSON evidence")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    if args.directory:
        result = audit(args.directory, args.expected_commit, args.predeploy)
        print(json.dumps(result, indent=2))
        raise SystemExit(0 if all(v["pass"] for v in result.values()) else 1)
    if not args.self_test:
        parser.error("provide an evidence directory or --self-test")
