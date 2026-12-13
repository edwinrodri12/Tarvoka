"""Audit actual Guard tactical captures, including unsuccessful native runs."""
import argparse
import hashlib
import io
import json
import math
import re
import sys
from pathlib import PurePosixPath
from zipfile import BadZipFile, ZipFile

from PIL import Image, ImageChops

SIZE = (640, 400)
EXTRA = ("map_body_reactivated.png", "map_restored_again.png")
BASE = ("map_face.png", "map_body.png", "map_restored.png")
FIRST = ("map_initial_active.png", "map_initial_return.png", "map_unmodified_peer.png")
REPLAY = {
    "baseline_idle": ("map_face_repeated.png", 0),
    "baseline_return": ("map_face_returned.png", 0),
    "public_clear": ("map_public_cleared.png", 2),
    "public_reactivate": ("map_public_reactivated.png", 1),
}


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


def depth_clip_receipt(m, required):
    if "depth_clip" not in m:
        require(not required, "missing depth clip receipt")
        return None
    clip = m["depth_clip"]
    require(isinstance(clip, dict), "invalid depth clip receipt")
    near, far, default = (clip.get(key) for key in ("near", "far", "default_far"))
    require(all(type(v) in (int, float) and math.isfinite(v) for v in (near, far, default)), "invalid depth clip values")
    require(0 < near < far < default and far >= 32, "depth clip did not improve precision")
    dims = clip.get("board_dims")
    require(isinstance(dims, list) and len(dims) == 2 and all(type(v) is int and v > 0 for v in dims), "invalid depth clip board dimensions")
    return clip


def audit(path, source, *, require_depth_clip=False):
    require(isinstance(source, str) and re.fullmatch(r"[0-9a-f]{40}", source), "full source SHA required")
    with ZipFile(path) as z:
        folder = locate(z, BASE[0])
        r = json.loads(read_named(z, folder, "receipt.json"))
        require(r.get("source_commit") == source, "source mismatch")
        require(type(r.get("failures")) is int and r["failures"] >= 0, "invalid failure count")
        m = r["map"]
        depth = depth_clip_receipt(m, require_depth_clip)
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
        replay = None
        if "diagnostic_replay" in m or any(name in extra_names for name, _ in REPLAY.values()):
            declared = m["diagnostic_replay"]
            require(isinstance(declared, dict) and set(declared) == set(REPLAY), "diagnostic replay inventory")
            replay = {}
            for key, (name, index) in REPLAY.items():
                measured = measure((a, b, c)[index], frame(z, folder, name), region)
                claim = declared[key]
                for field, value in measured.items():
                    if field == "changed_bbox" and value is None:
                        require(claim.get(field) in (None, [SIZE[0], SIZE[1], 0, 0]), f"diagnostic {key}: empty bbox mismatch")
                    else:
                        require(claim.get(field) == value, f"diagnostic {key}: {field} mismatch")
                replay[key] = measured
            structure = m["restored_structure"]
            require(type(structure.get("root_equal")) is bool and type(structure.get("ground_equal")) is bool, "invalid structural receipt")
            require(isinstance(structure.get("node_differences"), list) and all(isinstance(x, str) for x in structure["node_differences"]), "invalid node difference paths")
        first = None
        initial_passed = None
        if "initial_transaction" in m or any(n in extra_names for n in FIRST):
            active, returned, peer = [frame(z, folder, n) for n in FIRST]
            first = {"activation": measure(a, active, region), "restoration": measure(a, returned, region), "unmodified_peer": measure(a, peer, region)}
            claim = m["initial_transaction"]
            for key, measured in first.items():
                for field, value in measured.items():
                    actual = claim[key].get(field)
                    require(actual == value or (field == "changed_bbox" and value is None and actual == [SIZE[0], SIZE[1], 0, 0]), f"initial {key}: {field} mismatch")
            for key in ("same_resources", "root_equal", "banks_released"):
                require(type(claim.get(key)) is bool, f"invalid initial {key}")
            initial_passed = (first["activation"]["changed_pixels"] >= 64 and first["activation"]["outside_actor"] == 0
                              and first["restoration"]["changed_pixels"] == 0 and all(claim[key] for key in ("same_resources", "root_equal", "banks_released")))
            require(type(claim.get("exact_restore")) is bool and claim["exact_restore"] == (first["restoration"]["changed_pixels"] == 0), "initial exact restoration claim mismatch")
            # Independently match every reported ray sample to the decoded pixel.
            # Hit names/distances are native diagnostics, not a renderer proof.
            samples = m["ray_samples"]
            expected = [(x, y) for y in range(SIZE[1]) for x in range(SIZE[0]) if a.getpixel((x, y)) != c.getpixel((x, y))][:16]
            require(isinstance(samples, list) and len(samples) == len(expected), "ray sample count mismatch")
            for sample, xy in zip(samples, expected):
                require(sample.get("pixel") == list(xy) and sample.get("baseline_rgba") == list(a.getpixel(xy)) and sample.get("restored_rgba") == list(c.getpixel(xy)), "ray pixel receipt mismatch")
                for key in ("baseline_hits", "restored_hits"):
                    hits = sample.get(key)
                    require(isinstance(hits, list) and len(hits) <= 6, "invalid ray hit inventory")
                    distances = []
                    for hit in hits:
                        distance = hit.get("distance")
                        require(isinstance(hit.get("part"), str) and hit["part"] and type(distance) in (int, float) and math.isfinite(distance) and distance >= 0, "invalid ray hit")
                        distances.append(distance)
                    require(distances == sorted(distances), "unsorted ray hits")
        # The old unmodified-peer sample was diagnostic only. A claimed
        # precision candidate must also reproduce that untouched control.
        require(depth is None or first is not None, "depth clip requires independent peer evidence")
        depth_passed = None if depth is None else first["unmodified_peer"]["changed_pixels"] == 0
        passed = (r["failures"] == 0 and changed["changed_pixels"] >= 64 and changed["outside_actor"] == 0
                  and restored["changed_pixels"] == 0 and (same is None or all(v["changed_pixels"] == 0 for v in same.values()))
                  and (replay is None or (all(v["changed_pixels"] == 0 for v in replay.values())
                       and structure["root_equal"] and structure["ground_equal"] and not structure["node_differences"]))
                  and (first is None or initial_passed) and (depth is None or depth_passed))
        return {"source_commit": source, "native_failures": r["failures"], "activation": changed,
                "cross_build_restore": restored, "same_scene_replay": same, "passed": passed,
                "diagnostic_replay": replay, "restored_structure": m.get("restored_structure"),
                "depth_clip": depth, "depth_peer_exact": depth_passed,
                "initial_transaction": first, "initial_transaction_passed": initial_passed, "ray_samples": m.get("ray_samples"),
                "frame_sha256": {n: hashlib.sha256(read_named(z, folder, n)).hexdigest() for n in BASE + (EXTRA if same is not None else ()) + (tuple(name for name, _ in REPLAY.values()) if replay is not None else ()) + (FIRST if first is not None else ())}}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("artifact")
    parser.add_argument("--source", required=True)
    parser.add_argument("--require-depth-clip", action="store_true")
    args = parser.parse_args(argv)
    try:
        result = audit(args.artifact, args.source, require_depth_clip=args.require_depth_clip)
    except (BadZipFile, OSError, ValueError, KeyError, TypeError, AttributeError, RuntimeError) as exc:
        print(json.dumps({"error": str(exc), "passed": False}), file=sys.stderr)
        return 2
    print(json.dumps(result, indent=2, sort_keys=True))
    return 0 if result["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
