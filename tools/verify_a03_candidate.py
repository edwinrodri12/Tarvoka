#!/usr/bin/env python3
"""Fail-closed A03 V1.6 evidence gate; does not approve art or Android."""
import argparse
import json
import re
import subprocess
from pathlib import Path

from review_a03_frames import GROUPS, digest, load_verified

SUITES = ["test_a03_loitering_art_v1", "test_a03_inspection_playback_v1",
          "test_a03_factory_v13", "test_a03_shared_studio_tactical",
          "test_a03_confirmed_actions", "test_a04_shared_studio_tactical",
          "test_a04_confirmed_actions"]
INVENTORY = {"6": {"triangles": 512, "parts": 6},
             "8": {"triangles": 640, "parts": 6},
             "13": {"triangles": 2016, "parts": 10}}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def source_files(root):
    return {str(p.relative_to(root)) for p in (
        *root.glob("scripts/ui/A03*.gd"), *root.glob("tests/test_a03*.gd"),
        *root.glob("tools/test_a03*.cjs"), root / "tools/run_isolated_godot_qa.py",
        *(root / "scripts/ui" / n for n in ("UnitModels3D.gd", "BastionStudioAdapter.gd",
                                             "BattleTerrain3D.gd", "Battle3DMapView.gd")),
        *(root / "tests" / (n + ".gd") for n in SUITES))}


def verify(root, evidence, expected_sha):
    root = root.resolve()
    require(re.fullmatch(r"[0-9a-f]{40}", expected_sha), "Expected full commit SHA")
    head = subprocess.check_output(["git", "-C", str(root), "rev-parse", "HEAD"], text=True).strip()
    require(head == expected_sha, "Checkout commit mismatch")
    dirty = subprocess.check_output(["git", "-C", str(root), "status", "--porcelain", "--untracked-files=no"], text=True)
    require(not dirty, "Tracked checkout is dirty")
    complete, native = evidence / "a03-complete", evidence / "a03-v1"
    combined = json.loads((complete / "receipt.json").read_text())
    require(combined.get("source_commit") == expected_sha and combined.get("status") == "v16_review_native_pass", "Combined receipt mismatch")
    require(combined.get("suites") == SUITES and combined.get("art_frames") == 28, "Suite inventory mismatch")
    require((complete / "outcomes.tsv").read_text().splitlines() == [n + "\t0" for n in SUITES], "Suite outcomes incomplete or failed")
    for key in ("artistic_approval", "android_runtime_tested", "publication_verified"):
        require(combined.get(key) is False, "Unexpected approval claim: " + key)
    hashes = combined["source_sha256"]
    require(set(hashes) == source_files(root), "Source inventory mismatch")
    for name, sha in hashes.items():
        path = root / name
        require(path.resolve().is_relative_to(root) and path.is_file(), "Invalid source path: " + name)
        require(digest(path.read_bytes()) == sha, "Source digest mismatch: " + name)
    receipt, images = load_verified(native)
    require(receipt.get("source_commit") == expected_sha and receipt.get("revision") == "1.6.0", "Native revision mismatch")
    require(receipt.get("inventory") == INVENTORY and receipt.get("artistic_approval") is False, "Native inventory mismatch")
    pixel_hash = {tag: digest(im.tobytes()) for tag, im in images.items()}
    require(pixel_hash["faction_0"] == pixel_hash["faction_restored"] == pixel_hash["idle_d0"], "Restoration mismatch")
    require(len({pixel_hash[f"faction_{n}"] for n in range(8)}) == 8, "Faction frames duplicate")
    require(len({pixel_hash[f"idle_d{n}"] for n in range(4)}) == 4, "Damage frames duplicate")
    require(len({pixel_hash[tag] for tag in GROUPS["angles"]}) >= 5, "Angle frames duplicate")
    require(len({pixel_hash[tag] for tag in GROUPS["motion_damage"]}) == 9, "Motion frames duplicate")
    require(all(im.getcolors(32) is None for im in images.values()), "Low-color frame")
    return {"source_commit": expected_sha, "status": "evidence_verified", "suites": len(SUITES),
            "frames": len(images), "source_files": len(hashes), "artistic_approval": False,
            "android_runtime_tested": False, "publication_verified": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--checkout", type=Path, required=True)
    p.add_argument("--evidence", type=Path, required=True, help="Extracted artifact root containing both QA folders")
    p.add_argument("--sha", required=True)
    a = p.parse_args()
    print(json.dumps(verify(a.checkout, a.evidence, a.sha), indent=2))


if __name__ == "__main__":
    main()
