#!/usr/bin/env python3
"""Bind the fourteen native suite outcomes and PNG audit to the exact checkout."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

ORIGINAL = (
    "test_a03_loitering_art_v1", "test_a03_inspection_playback_v1",
    "test_a03_factory_v13", "test_a03_shared_studio_tactical",
    "test_a03_confirmed_actions", "test_a04_shared_studio_tactical",
    "test_a04_confirmed_actions",
)
CROSS = (
    "test_a06_a08_shared_staging", "test_a06_live_map",
    "test_a06_m08_mixed_board", "test_m04_studio_v1",
    "test_m04_live_map_v1", "test_m04_m08_mixed_live", "test_m08_live_map_v1",
)
MARKERS = (
    "PASS A03 NATIVE ART: 27 variants, 22 structure meshes, 28 real GL frames",
    "PASS A03 INSPECTION PLAYBACK:", "PASS A03 FACTORY:",
    "PASS A03 SHARED STUDIO AND TACTICAL:", "PASS A03 CONFIRMED PUBLIC ACTIONS AND LIVE MAP",
    "PASS A04 SHARED STUDIO AND TACTICAL FACTORY", "PASS A04 CONFIRMED PUBLIC ACTIONS AND LIVE MAP",
    "PASS A06/A08/A04 SHARED STAGING 20 live selector transitions",
    "PASS A06 LIVE MAP:", "PASS A06/M08 MIXED BOARD:", "PASS M04 studio:",
    "PASS M04 live map:", "PASS M04/M08 mixed live combat:", "PASS M08 live map:",
)
ERRORS = re.compile(r"SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|Import failed|FAIL M0[48]|FAIL A06", re.I)
FRAMES = set(("front rear left right top bottom three_quarter faction_restored "
              "lod_6 lod_8 lod_13 move_d0 impact_d1 idle_d0 idle_d1 idle_d2 idle_d3 "
              "destroy_d4 destroy_early destroy_late").split()) | {"faction_"+str(i) for i in range(8)}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify(root, commit):
    root = Path(root).resolve()
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "Invalid commit")
    def git(*args):
        return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()
    require(git("rev-parse", "HEAD") == commit, "Wrong checkout")
    require(not git("status", "--porcelain", "--untracked-files=no"), "Dirty tracked checkout")
    out = root / "build/qa/a03-complete"
    frames = root / "build/qa/a03-v1"
    primary = json.loads((out / "receipt.json").read_text())
    audit = json.loads((frames / "audit.json").read_text())
    native = json.loads((frames / "receipt.json").read_text())
    require(primary.get("source_commit") == audit.get("source_commit") == native.get("source_commit") == commit, "Mixed source evidence")
    require(primary.get("status") == "v16_review_native_pass" and primary.get("suites") == list(ORIGINAL) and primary.get("art_frames") == 28, "Invalid primary receipt")
    require(audit.get("status") == "native_evidence_pass" and native.get("failures") == 0 and native.get("revision") == "1.6.0", "Invalid native audit")
    for doc in (primary, audit, native):
        require(doc.get("artistic_approval") is False, "Unverified art approval")
        for flag in ("android_runtime_tested", "publication_verified"):
            require(doc.get(flag, False) is False, "Unverified external approval")
    require(set(audit["rgba_sha256"]) == set(native["frames"]) == FRAMES, "Incorrect capture inventory")
    require({p.stem for p in frames.glob("*.png")} == FRAMES, "Incorrect files")
    for tag in sorted(FRAMES):
        require(sha(frames / (tag + ".png")) == native["frames"][tag]["png_sha256"], "Capture changed: " + tag)
    require((out / "concurrent-source.txt").read_text().strip() == commit, "Wrong concurrent revision")
    for filename, names in (("outcomes.tsv", ORIGINAL), ("concurrent-outcomes.tsv", CROSS)):
        require((out / filename).read_text().splitlines() == [name + "\t0" for name in names], "Suite failure or missing outcome: " + filename)
    hashes = {}
    for name, marker in zip(ORIGINAL + CROSS, MARKERS):
        log = out / (name + ".log")
        contents = log.read_text()
        require(any(line.startswith(marker) for line in contents.splitlines()) and not ERRORS.search(contents), "Missing pass or runtime error: " + name)
        hashes[str(log.relative_to(root))] = sha(log)
        test = root / "tests" / (name + ".gd")
        hashes[str(test.relative_to(root))] = sha(test)
    for name, expected in primary["source_sha256"].items():
        path = (root / name).resolve()
        require(path.is_relative_to(root) and path.is_file() and sha(path) == expected, "Source mismatch: " + name)
        hashes[name] = expected
    for path in (out / "receipt.json", out / "outcomes.tsv", out / "concurrent-outcomes.tsv", out / "concurrent-source.txt", frames / "receipt.json", frames / "audit.json"):
        hashes[str(path.relative_to(root))] = sha(path)
    return {"source_commit": commit, "status": "fourteen_native_suites_verified", "suites": list(ORIGINAL+CROSS), "art_frames": 28, "sha256": hashes, "artistic_approval": False, "android_runtime_tested": False, "publication_verified": False}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--commit", required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    args.output.unlink(missing_ok=True)
    result = verify(args.root, args.commit)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print("PASS A03 FULL NATIVE EVIDENCE: fourteen suites and 28 captures; not artistic approval")
