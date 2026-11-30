#!/usr/bin/env python3
"""Audit native TARVOKA destroyer QA ZIPs, without extracting files.

Example: python tools/audit_destroyer_evidence.py old.zip new.zip --detail-delta 208
Optional SHA-256 values come from the GitHub Actions artifact metadata.
This verifies evidence and workload parity, not subjective art approval or FPS.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys
import struct
import zlib
import zipfile

FIELDS = {"faction", "lod", "damage", "allocated_meshes", "visible_meshes", "visible_triangles"}
STATES = {(f, l, d) for f in range(-1, 8) for l in (8, 13) for d in range(5)}
PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def png_dimensions(payload):
    """Check PNG chunk framing, CRCs, required chunks and complete termination."""
    require(payload.startswith(PNG_SIGNATURE), "invalid PNG signature")
    offset = len(PNG_SIGNATURE)
    dimensions = None
    idat = False
    while offset + 12 <= len(payload):
        length, kind = struct.unpack_from(">I4s", payload, offset)
        end = offset + 12 + length
        require(end <= len(payload), "truncated PNG chunk")
        data = payload[offset + 8:end - 4]
        checksum = struct.unpack_from(">I", payload, end - 4)[0]
        require(zlib.crc32(kind + data) == checksum, "PNG CRC mismatch")
        if dimensions is None:
            require(kind == b"IHDR" and length == 13, "invalid PNG header")
            dimensions = struct.unpack_from(">II", data)
            require(all(v > 0 for v in dimensions), "invalid PNG dimensions")
        elif kind == b"IHDR":
            raise ValueError("duplicate PNG header")
        if kind == b"IDAT":
            idat = idat or bool(length)
        if kind == b"IEND":
            require(length == 0 and idat and end == len(payload), "incomplete or trailing PNG data")
            return dimensions
        offset = end
    raise ValueError("missing PNG end chunk")


def file_digest(path):
    digest = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def native(path, expected_digest=None):
    digest = file_digest(path)
    require(expected_digest is None or digest == expected_digest.lower(), f"{path}: ZIP SHA-256 mismatch")
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), f"{path}: duplicate ZIP entries")
        manifest = json.loads(z.read("evidence.json"))
        require(isinstance(manifest, dict) and len(manifest) == 62, f"{path}: expected 62 images")
        require(set(names) == set(manifest) | {"evidence.json", "workload.json"}, f"{path}: unexpected/missing entries")
        revisions = set()
        for name, expected in manifest.items():
            match = re.fullmatch(r"destroyer_v(\d+)_[A-Za-z0-9_-]+\.png", name)
            require(match is not None and isinstance(expected, str) and re.fullmatch(r"[0-9a-f]{64}", expected), f"{path}: invalid manifest entry {name}")
            revisions.add(match.group(1))
            payload = z.read(name)
            require(hashlib.sha256(payload).hexdigest() == expected, f"{path}: invalid PNG or digest {name}")
            require(png_dimensions(payload) == (900, 650), f"{path}: incorrect native PNG dimensions {name}")
        require(len(revisions) == 1, f"{path}: mixed art revisions")
        revision = revisions.pop()
        required_suffixes = {*(str(i) for i in range(16)), *(f"D{i}" for i in range(5)), *(f"faction_{i}" for i in range(-1, 8)), *(f"orbit_{i:02d}" for i in range(14)), *(f"sink_{i}" for i in range(4)), *(f"compare_{model}_{i}" for model in ("destroyer", "bastion") for i in range(2)), *(f"light_{i}" for i in range(2)), *(f"silhouette_{lod}_{i}" for lod in (8, 13) for i in range(2)), "detail_D2", "detail_D3", "graded_D2", "graded_D3"}
        require(set(manifest) == {f"destroyer_v{revision}_{s}.png" for s in required_suffixes}, f"{path}: missing required views")
        rows = json.loads(z.read("workload.json"))
        require(isinstance(rows, list) and len(rows) == 90, f"{path}: expected 90 workload states")
        states = {}
        for row in rows:
            require(isinstance(row, dict) and set(row) == FIELDS and all(type(v) is int for v in row.values()), f"{path}: invalid workload row")
            key = (row["faction"], row["lod"], row["damage"])
            require(key in STATES and key not in states, f"{path}: invalid or repeated state {key}")
            require(0 < row["visible_meshes"] <= row["allocated_meshes"] and row["visible_triangles"] > 0, f"{path}: invalid workload {key}")
            states[key] = row
        require(set(states) == STATES, f"{path}: incomplete workload")
    return {"revision": revision, "sha256": digest, "images": len(manifest), "states": states}


def compare(before, after, detail_delta, tactical_delta):
    result = {"tactical_states": 0, "inspection_states": 0, "tactical_triangle_delta": tactical_delta, "inspection_triangle_delta": detail_delta}
    for key in sorted(STATES):
        old, new = before["states"][key], after["states"][key]
        expected = tactical_delta if key[1] == 8 else detail_delta
        require(old["allocated_meshes"] == new["allocated_meshes"] and old["visible_meshes"] == new["visible_meshes"], f"{key}: mesh budget changed")
        require(new["visible_triangles"] - old["visible_triangles"] == expected, f"{key}: unexpected triangle delta")
        result["tactical_states" if key[1] == 8 else "inspection_states"] += 1
    return result


def browser(path, revision, require_damage=False):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "WebGL: duplicate ZIP entries")
        reports = json.loads(z.read("report.json"))
        require(isinstance(reports, list) and len(reports) == 2, "WebGL: expected two viewport reports")
        viewports = set()
        damage_available = "damage-report.json" in names
        require(not require_damage or damage_available, "WebGL: missing critical damage evidence")
        for r in reports:
            size = (r["width"], r["height"])
            require(size in {(1280, 720), (844, 390)} and size not in viewports, "WebGL: invalid viewport")
            viewports.add(size)
            i = r["info"]
            require(i["role"] == "destroyer" and i["revision"].replace(".", "") == revision and i["lod"] == 13 and i["stage"] == 0, "WebGL: incorrect model revision/state")
            require(i["factions"] == 9 and i["damage_states"] == 5 and r["errors"] == [], "WebGL: missing variants or browser errors")
            require(all(i[k] is True for k in ("controls_visible", "generic_animation_hidden", "generic_faction_hidden", "naval_controls_in_quick_panel", "water_visible")) and r["compact_navigation"] is True, "WebGL: incorrect controls/layout")
            if damage_available:
                require(i["visible_smoke"] == 0 and i["visible_fire"] == 0 and i["translucent_smoke"] == 5 and i["unexpected_alpha"] == 0, "WebGL: invalid intact FX state")
            for suffix in ("", "-menu"):
                payload = z.read(f"destroyer-{size[0]}{suffix}.png")
                require(png_dimensions(payload) == size, "WebGL: incorrect PNG dimensions")
        result = {"viewports": sorted(viewports), "errors": 0, "sha256": file_digest(path)}
        if damage_available:
            damage_reports = json.loads(z.read("damage-report.json"))
            require(isinstance(damage_reports, list) and len(damage_reports) == 2, "WebGL: expected two critical damage reports")
            damage_viewports = set()
            for r in damage_reports:
                size = (r["width"], r["height"])
                require(size in viewports and size not in damage_viewports, "WebGL: invalid critical damage viewport")
                damage_viewports.add(size)
                i = r["info"]
                require(i["role"] == "destroyer" and i["revision"].replace(".", "") == revision and i["lod"] == 13 and i["stage"] == 3, "WebGL: incorrect critical damage revision/state")
                require(i["visible_smoke"] == 5 and i["visible_fire"] == 4 and i["translucent_smoke"] == 5 and i["unexpected_alpha"] == 0, "WebGL: invalid critical damage FX state")
                require(r["errors"] == [] and i["factions"] == 9 and i["damage_states"] == 5, "WebGL: critical damage browser errors or variants")
                require(all(i[k] is True for k in ("controls_visible", "generic_animation_hidden", "generic_faction_hidden", "naval_controls_in_quick_panel", "water_visible")), "WebGL: critical damage controls/layout")
                require(png_dimensions(z.read(f"destroyer-{size[0]}-D3.png")) == size, "WebGL: incorrect critical damage PNG dimensions")
            require(damage_viewports == viewports, "WebGL: incomplete critical damage coverage")
            result["critical_damage_viewports"] = sorted(damage_viewports)
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before")
    parser.add_argument("after")
    parser.add_argument("--before-sha256")
    parser.add_argument("--after-sha256")
    parser.add_argument("--detail-delta", type=int, default=0)
    parser.add_argument("--tactical-delta", type=int, default=0)
    parser.add_argument("--webgl")
    parser.add_argument("--require-damage", action="store_true", help="Require real WebGL D3 evidence in both viewports")
    args = parser.parse_args()
    if args.require_damage and not args.webgl:
        parser.error("--require-damage needs --webgl")
    try:
        old = native(args.before, args.before_sha256)
        new = native(args.after, args.after_sha256)
        result = compare(old, new, args.detail_delta, args.tactical_delta)
        result.update({"before": old["revision"], "after": new["revision"], "verified_images": old["images"] + new["images"], "before_sha256": old["sha256"], "after_sha256": new["sha256"], "after_d0": [new["states"][(-1, lod, 0)] for lod in (8, 13)]})
        if args.webgl:
            result["webgl"] = browser(args.webgl, new["revision"], args.require_damage)
        print(json.dumps(result, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, KeyError, TypeError, AttributeError, zipfile.BadZipFile) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
