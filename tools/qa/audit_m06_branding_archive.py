#!/usr/bin/env python3
"""Narrow audit of two archived M06 QA APKs, not runtime texture loading."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import struct
import zipfile
from PIL import Image

CASES = (
    ("276513c049cc69fc052e287a032145b5cfaacff4", "e8f080990e6caeffc29e697d27ae1a862914c0a382f0ea6db49b841e01abc2d0", "dee84473edb42fd9e1726380324eac9f03bd1916c8990de8e88740be41b6d6a1"),
    ("12089d35dac479dfd7ccda359397281dc0862682", "6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6", "7409aba0e034245fd0168ef7bafc4bc31ec1a08a5c1874aff383772d40c3a643"),
)
BRAND = "assets/branding/"
HD = BRAND + "tarvoka_emblem_fictional_planet_512.webp"
ICON = BRAND + "tarvoka_icon_fictional_planet_64.png"
UID = "assets/.godot/uid_cache.bin"
HOME = "assets/scripts/ui/HomeMenu.gd.remap"


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def inventory(z):
    names = z.namelist()
    require(len(names) == len(set(names)) and z.testzip() is None, "ZIP inventory/CRC")
    return names


def pixels(raw, size):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format == "WEBP" and im.size == (size, size), "WebP format/dimensions")
        im.load()
        return im.convert("RGBA").tobytes()


def ctex(raw, size):
    # Only the exact observed GST2 v1, one lossless WebP image layout is supported.
    require(len(raw) >= 72 and struct.unpack_from("<4sIII", raw) == (b"GST2", 1, size, size), "CTEX header")
    length = struct.unpack_from("<I", raw, 52)[0]
    payload = raw[56:]
    require(length == len(payload) and payload[:4] == b"RIFF" and payload[8:16] == b"WEBPVP8L", "CTEX lossless payload")
    require(struct.unpack_from("<I", payload, 4)[0] + 8 == length, "RIFF length")
    return pixels(payload, size)


def uid_paths(raw):
    require(len(raw) >= 4, "UID header")
    count = struct.unpack_from("<I", raw)[0]
    require(0 < count <= 10000, "UID count")
    offset = 4
    ids, paths = set(), set()
    for _ in range(count):
        require(offset + 12 <= len(raw), "UID record")
        uid, length = struct.unpack_from("<QI", raw, offset)
        offset += 12
        require(0 < length <= 4096 and offset + length <= len(raw), "UID path length")
        path = raw[offset:offset+length].decode("utf-8")
        offset += length
        require(uid not in ids and path not in paths and path.startswith("res://"), "UID duplicate/path")
        ids.add(uid)
        paths.add(path)
    require(offset == len(raw), "UID trailing bytes")
    return paths


def collect(read):
    result = {}
    paths = uid_paths(read(UID))
    for logical, size in ((HD, 512), (ICON, 64)):
        raw = read("assets/" + logical + ".import")
        text = raw.rstrip(b"\0").decode("utf-8")
        require('importer="texture"' in text and 'type="CompressedTexture2D"' in text, "texture remap type")
        targets = re.findall(r'^path="res://(\.godot/imported/[^"/]+\.ctex)"$', text, re.M)
        require(len(targets) == 1 and targets[0].startswith(".godot/imported/" + Path(logical).name + "-"), "texture remap target")
        require("res://" + logical in paths, "UID path absent")
        image = read("assets/" + targets[0])
        decoded = ctex(image, size)
        row = {"target": targets[0], "size": size, "ctex_sha256": sha(image), "rgba_sha256": sha(decoded)}
        if logical == HD:
            source = read("assets/" + logical)
            require(pixels(source, size) == decoded, "HD original/imported pixels differ")
            row["raw_sha256"] = sha(source)
        result[logical] = row
    require(read(HOME) == b'[remap]\n\npath="res://scripts/ui/HomeMenu.gdc"\n', "Home remap")
    require(bool(read("assets/scripts/ui/HomeMenu.gdc")), "Home compiled script absent")
    return result


def audit(path, case, negative=False):
    source, digest, apk_digest = case
    raw = Path(path).read_bytes()
    require(sha(raw) == digest, "archive SHA256")
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names = inventory(z)
        require(z.read("source_commit.txt").decode().strip() == source, "source commit")
        apks = [n for n in names if n.endswith(".apk")]
        require(len(apks) == 1, "one APK required")
        apk = z.read(apks[0])
    require(sha(apk) == apk_digest, "APK SHA256")
    with zipfile.ZipFile(io.BytesIO(apk)) as z:
        inventory(z)
        report = collect(z.read)
        if negative:
            target = "assets/" + report[HD]["target"]
            mutations = (
                ("missing remap", "assets/"+HD+".import", b""),
                ("wrong remap", "assets/"+HD+".import", z.read("assets/"+ICON+".import")),
                ("truncated texture", target, z.read(target)[:-1]),
                ("wrong image", "assets/"+HD, z.read("assets/"+report[ICON]["target"])[56:]),
                ("truncated UID", UID, z.read(UID)[:-1]),
                ("missing script", HOME, b""),
            )
            for label, name, replacement in mutations:
                try:
                    collect(lambda key: replacement if key == name else z.read(key))
                except (ValueError, OSError, KeyError):
                    continue
                raise ValueError("negative accepted: " + label)
    return {"source": source, "apk_sha256": apk_digest, "textures": report}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline")
    parser.add_argument("candidate")
    args = parser.parse_args()
    old = audit(args.baseline, CASES[0])
    new = audit(args.candidate, CASES[1], True)
    require(old["textures"] == new["textures"], "branding differs from baseline")
    print(json.dumps({"status": "PASS", "baseline": old, "candidate": new, "negative_checks": 6,
                      "runtime_texture_loading_verified": False, "production_approved": False}, indent=2))


if __name__ == "__main__":
    main()
