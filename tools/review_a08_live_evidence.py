"""Independent audit of downloaded A08 native framebuffer evidence; no extraction."""
import argparse
import hashlib
import io
import json
import re
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops

PAIRS = {
    "core": [("flight-start", "flight-mid"), ("flight-mid", "flight-end"),
             ("attack-bay-closed", "attack-bay-open"),
             ("counter-bay-closed", "counter-bay-open"),
             ("counter-bay-closed", "counter-impact"),
             ("wreck-delay", "wreck-falling"), ("hit-rest", "hit-active")],
    "target": [("payload-target-rest", "payload-target-impact")],
    "full": [("wreck-grounded", "wreck-cleared"),
             ("payload-counter-target-rest", "payload-counter-target-impact")],
    "faceted": [("payload-target-impact", "payload-target-smoke"),
                ("payload-target-smoke", "payload-target-rest"),
                ("payload-counter-target-impact", "payload-counter-target-smoke"),
                ("payload-counter-target-smoke", "payload-counter-target-rest")],
    "wreck": [("wreck-grounded", "wreck-grounded-fire"),
              ("wreck-grounded-fire", "wreck-grounded-no-fx")],
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique_object(items):
    result = {}
    for key, value in items:
        require(key not in result, f"duplicate manifest key: {key}")
        result[key] = value
    return result


def audit(path, stage, expected_sha=None):
    require(stage in PAIRS, "unknown evidence stage")
    path = Path(path)
    require(path.stat().st_size <= 64 * 1024 * 1024, "archive exceeds bound")
    archive_sha = hashlib.sha256(path.read_bytes()).hexdigest()
    if expected_sha is not None:
        require(bool(re.fullmatch(r"[0-9a-f]{64}", expected_sha)), "invalid archive hash")
        require(archive_sha == expected_sha, "archive SHA256 mismatch")
    pairs = []
    for name, extra in PAIRS.items():
        pairs.extend(extra)
        if name == stage:
            break
    names = {stem + ".png" for pair in pairs for stem in pair}
    with ZipFile(path) as archive:
        infos = archive.infolist()
        files = [info.filename for info in infos]
        require(len(files) == len(set(files)), "duplicate ZIP member")
        require(set(files) == names | {"evidence.json"}, "unexpected or missing ZIP member")
        for info in infos:
            require(0 < info.file_size <= (65536 if info.filename == "evidence.json" else 8 * 1024 * 1024),
                    f"invalid member size: {info.filename}")
        manifest = json.loads(archive.read("evidence.json"), object_pairs_hook=unique_object)
        require(isinstance(manifest, dict) and set(manifest) == {"hashes", "pixel_differences"},
                "invalid manifest fields")
        require(isinstance(manifest["hashes"], dict) and set(manifest["hashes"]) == names,
                "invalid hash inventory")
        hashes, images = {}, {}
        for name in sorted(names):
            data = archive.read(name)
            digest = hashlib.sha256(data).hexdigest()
            require(digest == manifest["hashes"][name], f"PNG hash mismatch: {name}")
            with Image.open(io.BytesIO(data)) as image:
                require(image.format == "PNG" and image.size == (900, 650), f"invalid PNG: {name}")
                require(getattr(image, "n_frames", 1) == 1, f"animated PNG: {name}")
                rgb = image.convert("RGB")
                require(any(lo != hi for lo, hi in rgb.getextrema()), f"uniform frame: {name}")
                images[name] = rgb
            hashes[name] = digest
        differences = {}
        for a, b in pairs:
            diff = ImageChops.difference(images[a + ".png"], images[b + ".png"]).convert("L")
            count = sum(diff.histogram()[9:])
            threshold = 30 if (a, b) in PAIRS["wreck"] else (350 if a.endswith("-smoke") and b.endswith("-rest") else 8)
            require(count > threshold, f"insufficient visual difference: {a} -> {b}: {count}")
            differences[a + " -> " + b] = count
        recorded = manifest["pixel_differences"]
        require(isinstance(recorded, dict) and all(type(v) is int for v in recorded.values())
                and recorded == differences, "pixel difference manifest mismatch")
    return {"stage": stage, "archive_sha256": archive_sha, "frames": len(hashes),
            "pairs": len(differences), "hashes": hashes, "pixel_differences": differences}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive")
    parser.add_argument("--stage", choices=PAIRS, required=True)
    parser.add_argument("--sha256")
    args = parser.parse_args()
    print(json.dumps(audit(args.archive, args.stage, args.sha256), indent=2))


if __name__ == "__main__":
    main()
