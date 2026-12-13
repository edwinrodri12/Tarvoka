"""Audit actual Guard tactical captures, including unsuccessful native runs."""
import argparse
import hashlib
import io
import json
import re
import sys
from pathlib import PurePosixPath
from zipfile import BadZipFile, ZipFile

from PIL import Image, ImageChops

SIZE = (640, 400)
EXTRA = ("map_body_reactivated.png", "map_restored_again.png")
BASE = ("map_face.png", "map_body.png", "map_restored.png")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def locate(z, name):
    matches = [i for i in z.infolist() if not i.is_dir() and PurePosixPath(i.filename).name == name]
    require(len(matches) == 1, f"expected one {name}, found {len(matches)}")
    return PurePosixPath(matches[0].filename).parent


def read_named(z, folder, name):
    matches = [i for i in z.infolist() if not i.is_dir() and PurePosixPath(i.filename) == folder / name]
    require(len(matches) == 1, f"expected one {name}, found {len(matches)}")
    require(matches[0].file_size <= 8 * 1024 * 1024, f"oversized {name}")
    return z.read(matches[0])


def frame(z, folder, name):
    require(locate(z, name) == folder, f"misplaced raster {name}")
    raw = read_named(z, folder, name)
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format == "PNG" and im.size == SIZE, f"invalid raster {name}")
        return im.convert("RGBA")


def measure(a, b, region):
    channels = ImageChops.difference(a, b).split()
    mask = channels[0]
    for c in channels[1:]:
        mask = ImageChops.lighter(mask, c)
    count = sum(mask.histogram()[1:])
    inside = sum(mask.crop(region).histogram()[1:])
    box = mask.getbbox()
    return {"changed_pixels": count, "outside_actor": count - inside,
            "changed_bbox": list(box) if box else None}


def audit(path, source):
    require(isinstance(source, str) and re.fullmatch(r"[0-9a-f]{40}", source), "full source SHA required")
    with ZipFile(path) as z:
        folder = locate(z, BASE[0])
        r = json.loads(read_named(z, folder, "receipt.json"))
        require(r.get("source_commit") == source, "source mismatch")
        require(type(r.get("failures")) is int and r["failures"] >= 0, "invalid failure count")
        m = r["map"]
        region = m["actor_bbox"]
        require(isinstance(region, list) and len(region) == 4 and all(type(v) is int for v in region), "invalid actor bbox")
        x0, y0, x1, y1 = region
        require(0 <= x0 < x1 <= SIZE[0] and 0 <= y0 < y1 <= SIZE[1], "actor bbox outside frame")
        require([m.get("width"), m.get("height")] == list(SIZE), "receipt raster size mismatch")
        a, b, c = [frame(z, folder, name) for name in BASE]
        changed = measure(a, b, region)
        restored = measure(a, c, region)
        for key in changed:
            expected = changed[key]
            if key == "changed_bbox" and expected is None:
                require(m.get(key) in (None, [SIZE[0], SIZE[1], 0, 0]), "empty activation bbox mismatch")
            else:
                require(m.get(key) == expected, f"activation receipt mismatch: {key}")
        require(type(m.get("exact_restore")) is bool and m["exact_restore"] == (restored["changed_pixels"] == 0), "restore receipt mismatch")
        extra_names = [PurePosixPath(i.filename).name for i in z.infolist() if not i.is_dir()]
        extra_declared = any(k in m for k in ("same_scene_exact", "same_scene_body_exact", "cross_build_restore_delta"))
        extra_present = any(n in extra_names for n in EXTRA)
        same = None
        if extra_declared or extra_present:
            d, e = [frame(z, folder, name) for name in EXTRA]
            body_replay, restore_replay = measure(b, d, region), measure(c, e, region)
            same = {"body": body_replay, "restored": restore_replay}
            for key, item in (("same_scene_exact", restore_replay), ("same_scene_body_exact", body_replay)):
                require(type(m.get(key)) is bool and m[key] == (item["changed_pixels"] == 0), f"{key} receipt mismatch")
            delta = m["cross_build_restore_delta"]
            for key in ("changed_pixels", "outside_actor"):
                require(delta.get(key) == restored[key], f"cross-build receipt mismatch: {key}")
            if restored["changed_pixels"]:
                require(delta.get("changed_bbox") == restored["changed_bbox"], "cross-build bbox mismatch")
        passed = (r["failures"] == 0 and changed["changed_pixels"] >= 64 and changed["outside_actor"] == 0
                  and restored["changed_pixels"] == 0 and (same is None or all(v["changed_pixels"] == 0 for v in same.values())))
        return {"source_commit": source, "native_failures": r["failures"], "activation": changed,
                "cross_build_restore": restored, "same_scene_replay": same, "passed": passed,
                "frame_sha256": {n: hashlib.sha256(read_named(z, folder, n)).hexdigest() for n in BASE + (EXTRA if same is not None else ())}}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact")
    parser.add_argument("--source", required=True)
    args = parser.parse_args(argv)
    try:
        result = audit(args.artifact, args.source)
    except (BadZipFile, OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError) as exc:
        print(json.dumps({"error": str(exc), "passed": False}), file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
