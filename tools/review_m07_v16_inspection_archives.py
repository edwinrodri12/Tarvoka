"""Cross-check successful M07 V1.6 native and Bastion archives offline.

Use exact artifact digests from Actions and a clone containing both commits.
A successful audit proves receipts, source identity and decoded frame evidence,
not native execution by this program, artistic approval, or Android FPS.
"""
import argparse
import hashlib
import json
import math
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile

from review_m01_evidence import png_size
from review_m07_cross_proof import opaque_rgb_sha

ART = {"scripts/ui/" + name + ".gd" for name in (
    "M07LandingShipV1", "M07InspectionSurfaceV16", "M07InspectionFinishV16",
    "M07InspectionDamageV16", "M07InspectionMechanismsV16")}
NATIVE_TEST = "tests/diagnose_m07_inspection_finish_v16.gd"
COMPARE_TESTS = {"tests/test_m03_bastion_comparison.gd",
                 "tests/test_m07_bastion_inspection_comparison.gd"}
REFERENCE = {"scripts/ui/UnitModels3D.gd", "scripts/ui/APCClosedTiresV25.gd"}
NATIVE_PNG = {f"{mode}-{view}.png" for mode in ("baseline", "candidate")
              for view in ("0", "1", "2", "3", "4", "ramp", "damage", "repair",
                           "bridge-macro", "stern-macro", "deck-macro", "ramp-macro")}
TAGS = {f"{mode}_D{stage}" for mode in ("baseline", "candidate", "bastion")
        for stage in (0, 3)}
COMPARE_PNG = {f"{tag}_{angle}.png" for tag in TAGS for angle in range(3)}
HEX64 = re.compile(r"[a-f0-9]{64}")
HEX40 = re.compile(r"[a-f0-9]{40}")
SOURCE = re.compile(r"(?:scripts/ui/[A-Za-z0-9_]+|tests/[A-Za-z0-9_]+)\.gd")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def integer(value):
    return type(value) is int


def parse_sources(raw, comparison=False):
    rows = {}
    for line in raw.decode("utf-8").splitlines():
        match = re.fullmatch(r"([a-f0-9]{64})  (.+)", line)
        require(match is not None, "invalid source receipt line")
        digest, path = match.groups()
        require(SOURCE.fullmatch(path) and path not in rows, "invalid/duplicate source path")
        rows[path] = digest
    expected = ART | (COMPARE_TESTS | REFERENCE if comparison else {NATIVE_TEST})
    require(expected <= rows.keys(), "missing required source paths")
    extras = rows.keys() - expected
    require(not extras or comparison and all(re.fullmatch(r"scripts/ui/APC[A-Za-z0-9_]*\.gd", x) for x in extras),
            "unexpected source path")
    return rows


def verify_sources(native, compare, load_native, load_compare):
    for path, digest in native.items():
        require(sha(load_native(path)) == digest, f"native source hash: {path}")
    for path, digest in compare.items():
        require(sha(load_compare(path)) == digest, f"comparison source hash: {path}")
    require(all(native[path] == compare[path] for path in ART), "different M07 art sources")


def verify_native(receipt, declared_rgb, png_hashes, rgb):
    require(receipt.get("candidate") == "1.6-inspection" and
            integer(receipt.get("failures")) and receipt["failures"] == 0, "native identity/failures")
    require(set(png_hashes) == set(rgb) == NATIVE_PNG and
            receipt.get("frames") == png_hashes and declared_rgb == rgb, "native raster receipt mismatch")
    states = receipt.get("states")
    require(isinstance(states, list) and len(states) == 27, "native state count")
    seen = {}
    for row in states:
        require(isinstance(row, dict) and set(row) == {"faction", "lod", "original_triangles", "candidate_triangles"}
                and all(integer(v) for v in row.values()), "native state fields")
        key = (row["faction"], row["lod"])
        require(key not in seen and key[0] in range(-1, 8) and key[1] in (6, 8, 13), "native state key")
        old, new = row["original_triangles"], row["candidate_triangles"]
        require(0 < old <= new < 6500 and (new == old if key[1] < 13 else new > old), "native triangle budget")
        seen[key] = (old, new)
    require(set(seen) == {(f, lod) for f in range(-1, 8) for lod in (6, 8, 13)}, "missing native states")
    for mode in ("baseline", "candidate"):
        require(rgb[f"{mode}-2.png"] == rgb[f"{mode}-repair.png"], "repair raster differs")
        require(len({rgb[f"{mode}-{i}.png"] for i in range(5)}) == 5, "duplicate healthy views")
        for state in ("damage", "ramp"):
            require(rgb[f"{mode}-{state}.png"] != rgb[f"{mode}-2.png"], "state raster unchanged")
        independent_views = {name for name in NATIVE_PNG if name.startswith(mode + "-") and name != f"{mode}-repair.png"}
        require(len({rgb[name] for name in independent_views}) == len(independent_views),
                f"duplicate native state/view raster: {mode}")
    for view in ("0", "1", "2", "3", "4", "bridge-macro", "stern-macro", "deck-macro", "ramp-macro"):
        require(rgb[f"baseline-{view}.png"] != rgb[f"candidate-{view}.png"], "candidate view unchanged")
    return seen


def verify_compare(report, declared, png_hashes, rgb, native_states):
    require(integer(report.get("schema")) and report["schema"] == 1 and
            integer(report.get("failures")) and report["failures"] == 0, "comparison schema/failures")
    rows = report.get("models", {})
    require(set(rows) == TAGS and set(png_hashes) == set(rgb) == COMPARE_PNG, "comparison inventory")
    require(declared == {name: {"png_sha256": png_hashes[name], "rgb_sha256": rgb[name]}
                         for name in COMPARE_PNG}, "comparison raster receipt mismatch")
    require(len(set(rgb.values())) == 18, "duplicate comparison RGB")
    for tag, row in rows.items():
        for key in ("triangles", "visible_meshes", "normal_mapped_meshes", "visible_sprite_quads", "sprite_triangles"):
            require(integer(row.get(key)) and row[key] >= 0, f"invalid metric: {tag}/{key}")
        require(row["triangles"] > 0 and row["visible_meshes"] > 0 and
                row["normal_mapped_meshes"] <= row["visible_meshes"] and
                row["sprite_triangles"] == 2 * row["visible_sprite_quads"], "comparison metrics")
        frames = row.get("detail_frame", [])
        require(isinstance(frames, list) and len(frames) == 3, "comparison angle count")
        require(all(integer(f.get("angle")) for f in frames) and
                {f["angle"] for f in frames} == {0, 1, 2}, "comparison angle inventory")
        for frame in frames:
            coverage, size = frame.get("coverage"), frame.get("camera_size")
            require(type(coverage) in (float, int) and math.isfinite(coverage) and abs(coverage - .8) < .001 and
                    type(size) in (float, int) and math.isfinite(size) and size > 0 and
                    integer(frame.get("vertices")) and frame["vertices"] > 8, "comparison projected frame")
        if tag.startswith(("baseline_", "candidate_")):
            budget = native_states[(0, 13)][int(tag.startswith("candidate_"))]
            require(row["triangles"] <= budget, "visible geometry exceeds allocated native budget")
        if tag.startswith("candidate_"):
            require(row["normal_mapped_meshes"] >= 6 and
                    row["visible_sprite_quads"] == (4 if tag.endswith("D3") else 0), "candidate channels/FX")
    return rows


def load_json(raw):
    """Reject ambiguous evidence, including repeated keys at every depth."""
    def unique_object(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, f"duplicate JSON key: {key}")
            result[key] = value
        return result

    def invalid_constant(value):
        raise ValueError(f"nonfinite JSON constant: {value}")

    return json.loads(raw, object_pairs_hook=unique_object, parse_constant=invalid_constant)


def read_archive(path, expected_hash, expected_commit, comparison=False):
    require(HEX64.fullmatch(expected_hash) and HEX40.fullmatch(expected_commit), "invalid expected identity")
    require(Path(path).stat().st_size <= 100_000_000, "archive too large")
    require(sha(Path(path).read_bytes()) == expected_hash, "archive SHA-256 mismatch")
    pngs = COMPARE_PNG if comparison else NATIVE_PNG
    receipt = "comparison.json" if comparison else "receipt.json"
    rgb_receipt = "raster-receipts.json" if comparison else "rgb-audit.json"
    log = "comparison.log" if comparison else "native.log"
    expected = pngs | {receipt, rgb_receipt, log, "checkout.txt", "source-sha256.txt", "import.log"}
    with ZipFile(path) as archive:
        infos = [x for x in archive.infolist() if not x.is_dir()]
        names = {x.filename for x in infos}
        require(len(infos) == len(names) and names == expected, "missing/duplicate/unexpected ZIP entry")
        require(all(x.file_size <= 16_000_000 for x in infos), "oversized evidence entry")
        require(archive.testzip() is None, "ZIP CRC mismatch")
        require(archive.read("checkout.txt").decode().strip() == expected_commit, "checkout identity mismatch")
        sources = parse_sources(archive.read("source-sha256.txt"), comparison)
        marker = ("PASS M07 Bastion comparison: 18 native D0/D3 frames" if comparison
                  else "PASS M07 V1.6 inspection: 27 variants, 24 native frames")
        native_log = archive.read(log).decode("utf-8", "replace")
        import_log = archive.read("import.log").decode("utf-8", "replace")
        require(marker in native_log and not re.search(r"SCRIPT ERROR:|ERROR:|Parse Error:", native_log)
                and not re.search(r"SCRIPT ERROR:|Parse Error:|Import failed", import_log), "missing PASS or runtime error")
        png_hashes, rgb = {}, {}
        for name in sorted(pngs):
            data = archive.read(name)
            require(png_size(data) == ((1000, 750) if comparison else (1200, 900)), f"invalid frame size: {name}")
            png_hashes[name], rgb[name] = sha(data), opaque_rgb_sha(data)
        return sources, load_json(archive.read(receipt)), load_json(archive.read(rgb_receipt)), png_hashes, rgb


def git_source(repo, commit, path):
    return subprocess.check_output(["git", "-C", str(repo), "show", f"{commit}:{path}"])


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("native", type=Path)
    p.add_argument("comparison", type=Path)
    for role in ("native", "comparison"):
        p.add_argument(f"--{role}-sha256", required=True)
        p.add_argument(f"--{role}-commit", required=True)
    p.add_argument("--repo", type=Path, default=Path("."))
    args = p.parse_args()
    n = read_archive(args.native, args.native_sha256, args.native_commit)
    c = read_archive(args.comparison, args.comparison_sha256, args.comparison_commit, True)
    verify_sources(n[0], c[0], lambda path: git_source(args.repo, args.native_commit, path),
                   lambda path: git_source(args.repo, args.comparison_commit, path))
    states = verify_native(*n[1:])
    verify_compare(*c[1:], states)
    print(json.dumps({"native_commit": args.native_commit, "comparison_commit": args.comparison_commit,
                      "native_archive_sha256": args.native_sha256, "comparison_archive_sha256": args.comparison_sha256,
                      "matched_art_sources": {path: n[0][path] for path in sorted(ART)},
                      "native_states": len(states), "native_frames": len(n[3]), "comparison_frames": len(c[3]),
                      "scope": "offline evidence audit; artistic and physical device approval not implied"}, indent=2))


if __name__ == "__main__":
    main()
