"""Stage the exact transitive Guard source closure for the shared Studio.

Only Guard GDScript dependencies of the already overlaid adapter are copied.
Resolve and validate the entire closure before mutating the pinned checkout.
"""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path
import re

ADAPTER = Path("scripts/ui/BastionStudioAdapter.gd")
UI = Path("scripts/ui")
DEPENDENCY = re.compile(r'(?:\b(?:preload|load)\s*\(\s*|\bextends\s+)"res://scripts/ui/(InfantryGuard[A-Za-z0-9_]*\.gd)"')


def checked_file(root: Path, relative: Path) -> Path:
    path = root / relative
    if path.resolve() != path or not path.is_file() or path.stat().st_size == 0:
        raise ValueError(f"Missing, empty or redirected source: {relative}")
    return path


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def closure(source: Path, staged: Path) -> dict[Path, bytes]:
    source = source.resolve()
    staged = staged.resolve()
    if source == staged:
        raise ValueError("Source and staged project must be distinct")
    original = checked_file(source, ADAPTER).read_bytes()
    if checked_file(staged, ADAPTER).read_bytes() != original:
        raise ValueError("Shared adapter is not byte-identical to source")
    pending = [ADAPTER]
    result: dict[Path, bytes] = {}
    while pending:
        relative = pending.pop()
        if relative in result:
            continue
        data = checked_file(source, relative).read_bytes()
        result[relative] = data
        for name in sorted(set(DEPENDENCY.findall(data.decode("utf-8")))):
            pending.append(UI / name)
    result.pop(ADAPTER)
    return dict(sorted(result.items()))


def stage(source: Path, staged: Path, verify: bool = False) -> dict[str, str]:
    staged = staged.resolve()
    files = closure(source, staged)
    # Reject redirected targets before copying a single file.
    for relative in files:
        target = staged / relative
        if target.resolve() != target:
            raise ValueError(f"Redirected destination: {relative}")
    for relative, data in files.items():
        target = staged / relative
        if not verify:
            target.write_bytes(data)
        if checked_file(staged, relative).read_bytes() != data:
            raise ValueError(f"Guard source mismatch: {relative}")
    return {relative.as_posix(): digest(data) for relative, data in files.items()}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    parser.add_argument("staged", type=Path)
    parser.add_argument("--receipt", type=Path, required=True)
    parser.add_argument("--verify", action="store_true")
    args = parser.parse_args()
    receipt = stage(args.source, args.staged, args.verify)
    if args.verify:
        if json.loads(args.receipt.read_text()) != receipt:
            raise ValueError("Guard dependency receipt mismatch")
    else:
        args.receipt.write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
    print(f"PASS Guard Studio source closure: {len(receipt)} exact dependencies")


if __name__ == "__main__":
    main()
