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


def projected_rect(holder, rect, size):
    for values in (holder, rect):
        if (not isinstance(values, list) or len(values) != 4
                or any(type(n) not in (int, float) or not math.isfinite(n) or not 0 <= n <= 1 for n in values)
                or not (values[0] < values[2] and values[1] < values[3])):
            raise ValueError("invalid projected rectangle")
    x, y, r, b = holder
    u, v, w, h = rect
    width, height = size
    result = [math.ceil(width * (x + (r - x) * u) - 1e-7),
              math.ceil(height * (y + (b - y) * v) - 1e-7),
              math.floor(width * (x + (r - x) * w) + 1e-7),
              math.floor(height * (y + (b - y) * h) + 1e-7)]
    a, b, c, d = result
    if not (0 <= a < c <= width and 0 <= b < d <= height and c - a >= 3 and d - b >= 3):
        raise ValueError("projected area outside visible screenshot")
    return result


def compare_raster(before, after, rect):
    if before.size != after.size:
        raise ValueError("different raster sizes")
    if (not isinstance(rect, list) or len(rect) != 4 or any(type(n) is not int for n in rect)
            or not (0 <= rect[0] < rect[2] <= before.width and 0 <= rect[1] < rect[3] <= before.height)):
        raise ValueError("invalid comparison pixel rectangle")
    old = before.convert("RGBA").crop(rect)
    new = after.convert("RGBA").crop(rect)
    count = changed = foreground = 0
    colors = set()
    for p, q in zip(old.getdata(), new.getdata()):
        if p[3] != 255 or q[3] != 255:
            raise ValueError("transparent comparison pixels")
        count += 1
        changed += int(sum(abs(p[i] - q[i]) for i in range(3)) > 24)
        if sum(abs(q[i] - BACKGROUND[i]) for i in range(3)) > 25:
            foreground += 1
            colors.add(tuple(v >> 4 for v in q[:3]))
    if count == 0 or foreground / count <= 0.15 or len(colors) < 3 or changed < 6 or changed / count < 0.03:
        raise ValueError("canteen region blank, uniform or unchanged")
    return {"rect": rect, "changed_pixels": changed, "changed_ratio": changed / count,
            "foreground_ratio": foreground / count, "color_bins": len(colors)}


def compare_outside_canteens(before, after, holder, rects):
    """V95 must not alter the remaining body in the matched fixed-camera views."""
    if before.size != after.size or len(rects) != 2:
        raise ValueError("invalid isolated comparison")
    viewport = projected_rect(holder, [0, 0, 1, 1], after.size)
    left, top, right, bottom = viewport
    # Four screenshot pixels cover antialiasing around each projected mesh.
    margin = 4
    allowed = []
    for rect in rects:
        if (not isinstance(rect, list) or len(rect) != 4
                or any(type(n) is not int for n in rect)
                or not (left <= rect[0] < rect[2] <= right and top <= rect[1] < rect[3] <= bottom)):
            raise ValueError("canteen region outside comparison viewport")
        a, b, c, d = rect
        allowed.append((max(left, a-margin), max(top, b-margin),
                        min(right, c+margin), min(bottom, d+margin)))
    old = before.convert("RGBA").crop(viewport)
    new = after.convert("RGBA").crop(viewport)
    changed = outside = 0
    for index, (p, q) in enumerate(zip(old.getdata(), new.getdata())):
        if p[3] != 255 or q[3] != 255:
            raise ValueError("transparent viewport comparison")
        if sum(abs(p[i] - q[i]) for i in range(3)) <= 24:
            continue
        changed += 1
        x, y = left + index % old.width, top + index // old.width
        if not any(a <= x < c and b <= y < d for a, b, c, d in allowed):
            outside += 1
    if outside:
        raise ValueError(f"unexpected V95 raster changes outside canteens: {outside}")
    return {"changed_viewport_pixels": changed, "changed_outside_canteens": outside,
            "allowed_margin_pixels": margin}


def verify_v95_receipt(model, baseline):
    verify_native_receipt(baseline)
    if model.get("revision") != "V95-review" or model.get("physical_canteens") is not True or type(model.get("damage_stage")) is not int or model["damage_stage"] != 0:
        raise ValueError("wrong candidate revision, physical canteens or damage")
    verify_native_receipt(dict(model, revision="V94.5"))
    for key in ("faction", "visible_meshes", "viewport_width", "viewport_height"):
        if key not in baseline or type(model.get(key)) is not type(baseline[key]) or model[key] != baseline[key]:
            raise ValueError("different comparison identity: " + key)
    for key in ("height_ratio", "width_ratio", "center_x_ratio", "center_y_ratio"):
        if abs(model["framing"][key] - baseline["framing"][key]) > .005:
            raise ValueError("different comparison framing: " + key)
    holders = [model.get("holder_normalized"), baseline.get("holder_normalized")]
    for holder in holders:
        projected_rect(holder, [0, 0, 1, 1], (1280, 720))
    if any(abs(x - y) > .002 for x, y in zip(*holders)):
        raise ValueError("different viewport holder")
    bottles = model.get("canteens")
    if not isinstance(bottles, list) or len(bottles) != 2:
        raise ValueError("missing physical canteens")
    sides = set()
    for bottle in bottles:
        if (not isinstance(bottle, dict) or type(bottle.get("side")) is not int
                or bottle["side"] not in (-1, 1) or bottle["side"] in sides
                or type(bottle.get("triangles")) is not int or bottle["triangles"] != 576):
            raise ValueError("wrong physical canteen identity or geometry budget")
        sides.add(bottle["side"])
        projected_rect(holders[0], bottle.get("rect"), (1280, 720))
    return bottles


def audit_v95(directory, baseline, expected_commit, predeploy=None):
    """Audit a real V95 archive against V94.5 from the same WebGL export.

    The independent projection assumes the full-size canvas used by the
    shared Studio. If the layout changes, fail rather than trust a stale rect.
    For public evidence, pass the V94.5 predeploy archive for source identity.
    """
    if not expected_commit or directory.resolve() == baseline.resolve():
        raise ValueError("V95 requires distinct evidence and exact expected commit")
    source = predeploy if predeploy is not None else baseline
    manifest = json.loads((source / "studio-version.json").read_text())
    verify_sources(source, manifest, expected_commit)
    if not V95_FIELDS.issubset(manifest) or json.loads((directory / "studio-version.json").read_text()) != manifest:
        raise ValueError("candidate manifest differs from tested V94.5 export")
    if not all(item["pass"] for item in audit(baseline, expected_commit, predeploy).values()):
        raise ValueError("baseline silhouette failed")
    results = {}
    for name, size in SIZES.items():
        prior = json.loads((baseline / f"logistic-{name}.json").read_text())
        data = json.loads((directory / f"logistic-v95-{name}.json").read_text())
        if data.get("name") != name or data.get("source_commit") != expected_commit or data.get("errors") != []:
            raise ValueError("wrong candidate browser evidence identity")
        model = data["model"]
        bottles = verify_v95_receipt(model, prior["model"])
        records = data.get("canteens")
        if not isinstance(records, list) or len(records) != 2:
            raise ValueError("missing browser canteen pixel proof")
        if any(not isinstance(record, dict) or type(record.get("side")) is not int for record in records):
            raise ValueError("wrong browser canteen proof identity")
        by_side = {record["side"]: record for record in records}
        if set(by_side) != {-1, 1}:
            raise ValueError("wrong browser canteen proof sides")
        with Image.open(baseline / f"logistic-{name}.png") as before, Image.open(directory / f"logistic-v95-{name}.png") as after:
            if any(image.format != "PNG" or image.size != size for image in (before, after)):
                raise ValueError("wrong comparison PNG dimensions")
            holder = model["holder_normalized"]
            pack_rect = projected_rect(holder, model["pack_rect"], size)
            if pack_rect != data.get("pack", {}).get("rect"):
                raise ValueError("browser pack projection does not match screenshot")
            body = measure(after, holder, pack_rect)
            if not body["pass"]:
                raise ValueError("V95 silhouette failed")
            measurements = []
            for bottle in bottles:
                rect = projected_rect(holder, bottle["rect"], size)
                measurement = compare_raster(before, after, rect)
                record = by_side[bottle["side"]]
                for key in ("rect", "changed_pixels", "color_bins"):
                    if type(measurement[key]) is not type(record.get(key)) or measurement[key] != record[key]:
                        raise ValueError("browser pixel proof differs: " + key)
                for key in ("changed_ratio", "foreground_ratio"):
                    value = record.get(key)
                    if type(value) not in (int, float) or not math.isfinite(value) or abs(measurement[key] - value) > 1e-9:
                        raise ValueError("browser pixel ratio differs: " + key)
                measurements.append(dict(measurement, side=bottle["side"]))
            isolation = compare_outside_canteens(before, after, holder, [item["rect"] for item in measurements])
            results[name] = {"silhouette": body, "canteens": measurements, "isolation": isolation, "pass": True}
    return results


def v95_comparison_self_test():
    # Calibrate independently on synthetic images, not a claim of live WebGL.
    before = Image.new("RGBA", (32, 32), (*BACKGROUND, 255))
    after = before.copy()
    rect = [8, 8, 20, 20]
    for y in range(8, 20):
        for x in range(8, 20):
            after.putpixel((x, y), (80 + (x % 4) * 20, 130, 70, 255))
    assert projected_rect([0, 0, 1, 1], [.25, .25, .625, .625], before.size) == rect
    assert compare_raster(before, after, rect)["changed_pixels"] == 144
    def rejects(check):
        try:
            check()
        except ValueError:
            return
        raise AssertionError("invalid V95 comparison accepted")
    rejects(lambda: compare_raster(after, after, rect))
    rejects(lambda: compare_raster(before, before, rect))
    rejects(lambda: compare_raster(before, Image.new("RGBA", (16, 16)), rect))
    rejects(lambda: projected_rect([0, 0, 1, 1], [-.1, .25, .625, .625], before.size))
    rejects(lambda: projected_rect([0, 0, 1, 1], [.25, .25, .26, .26], before.size))
    rejects(lambda: projected_rect([0, 0, 1, 1], [.25, .25, float("nan"), .625], before.size))
    rejects(lambda: compare_raster(before, after, [-1, 8, 20, 20]))
    after.putpixel((8, 8), (100, 130, 70, 0))
    rejects(lambda: compare_raster(before, after, rect))
    print("PASS: 10 V95 independent raster controls")
    after.putpixel((8, 8), (80, 130, 70, 255))
    other = [22, 22, 28, 28]
    assert compare_outside_canteens(before, after, [0, 0, 1, 1], [rect, other])["changed_outside_canteens"] == 0
    after.putpixel((1, 1), (255, 255, 255, 255))
    rejects(lambda: compare_outside_canteens(before, after, [0, 0, 1, 1], [rect, other]))
    after.putpixel((1, 1), (*BACKGROUND, 255))
    rejects(lambda: compare_outside_canteens(before, after, [0, 0, 1, 1], [rect, [-1, 1, 5, 5]]))
    rejects(lambda: compare_outside_canteens(before, after, [0, 0, 1, 1], [rect]))
    print("PASS: 4 V95 isolated viewport regression controls")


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
    v95_comparison_self_test()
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
    parser.add_argument("--v95", type=Path, help="Separate V95 candidate WebGL archive; directory is the V94.5 baseline from the same export")
    args = parser.parse_args()
    if args.v95 and (not args.directory or not args.expected_commit):
        parser.error("--v95 requires the V94.5 directory and --expected-commit")
    if args.self_test:
        self_test()
    if args.directory:
        result = (audit_v95(args.v95, args.directory, args.expected_commit, args.predeploy)
                  if args.v95 else audit(args.directory, args.expected_commit, args.predeploy))
        print(json.dumps(result, indent=2))
        raise SystemExit(0 if all(v["pass"] for v in result.values()) else 1)
    if not args.self_test:
        parser.error("provide an evidence directory or --self-test")
