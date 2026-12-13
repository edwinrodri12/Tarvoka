#!/usr/bin/env python3
"""Copy and verify the exact Guard script closure in the shared Pages overlay."""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOTS = (
    "scripts/ui/BastionStudioAdapter.gd",
    "scripts/ui/UnitModels3D.gd",
    "scripts/ui/BattleTerrain3D.gd",
)
PRESET = "scripts/ui/InfantryGuardBodyPreset.gd"
REF = re.compile(rb'''\b(?:preload|load)\(\s*["']res://(scripts/ui/InfantryGuard[A-Za-z0-9_]*\.gd)["']\s*\)''')
LAYERS = (
    "LowerBody", "ShoulderPanel", "SoleSurface", "EquipmentShell", "ChestPanel",
    "PackTextile", "LegPanel", "UniformTextile", "KneeBadge", "BootUpper", "ToeCap", "ArmTextile",
)
REQUIRED = {f"scripts/ui/InfantryGuard{name}Review.gd" for name in LAYERS}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read(root, name):
    path = root / name
    require(path.is_file() and not path.is_symlink(), f"missing regular source: {name}")
    require(path.resolve().is_relative_to(root.resolve()), f"source escapes root: {name}")
    data = path.read_bytes()
    require(bool(data), f"empty source: {name}")
    return data


def references(data):
    return {name.decode("ascii") for name in REF.findall(data)}


def inventory(root):
    pending = set().union(*(references(read(root, name)) for name in ROOTS))
    visited = {}
    while pending:
        name = min(pending)
        pending.remove(name)
        if name in visited:
            continue
        data = read(root, name)
        visited[name] = hashlib.sha256(data).hexdigest()
        pending.update(references(data) - visited.keys())
    if PRESET in visited:
        require(REQUIRED <= references(read(root, PRESET)), "incomplete twelve-layer preset dependencies")
        require(REQUIRED <= visited.keys(), "incomplete preset closure")
    return dict(sorted(visited.items()))


def capture(source, target, commit):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "invalid source commit")
    for name in ROOTS:
        require(read(source, name) == read(target, name), f"overlay root differs: {name}")
    files = inventory(source)  # Validate the whole graph before writing anything.
    for name in files:
        dest = target / name
        require(not dest.is_symlink() and dest.resolve().is_relative_to(target.resolve()), f"unsafe destination: {name}")
    for name in files:
        dest = target / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(read(source, name))
    require(inventory(target) == files, "copied dependency inventory differs")
    return {"source_commit": commit, "files": files}


def verify(target, receipt, commit):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "invalid source commit")
    require(isinstance(receipt, dict) and set(receipt) == {"source_commit", "files"} and receipt["source_commit"] == commit, "invalid closure receipt")
    files = inventory(target)
    require(files == receipt["files"], "exported Guard dependency inventory differs")
    # Stable per-file hashes in the public manifest, not only a total count.
    return {"guard_dependency_sha256": files, "guard_dependency_count": len(files)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("capture", "verify"))
    parser.add_argument("--source", type=Path)
    parser.add_argument("--target", type=Path, required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--receipt", type=Path, required=True)
    args = parser.parse_args()
    if args.mode == "capture":
        require(args.source is not None, "capture requires exact source")
        receipt = capture(args.source, args.target, args.commit)
        args.receipt.write_text(json.dumps(receipt, sort_keys=True, indent=2) + "\n")
        print(f"PASS exact Guard dependency closure: {len(receipt['files'])} scripts")
    else:
        print(json.dumps(verify(args.target, json.loads(args.receipt.read_text()), args.commit), sort_keys=True))


if __name__ == "__main__":
    main()
