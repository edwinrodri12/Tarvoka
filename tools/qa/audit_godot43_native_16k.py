#!/usr/bin/env python3
"""Verify both native libraries from an isolated Godot ARM64 build, not an APK."""
import argparse
import hashlib
import json
from pathlib import Path
from audit_android_16k_pages import load_segments

NAMES = ('libgodot_android.so', 'libc++_shared.so')


def audit(directory):
    directory = Path(directory)
    if {p.name for p in directory.glob('*.so')} != set(NAMES):
        raise ValueError('Unexpected native library inventory')
    rows = {}
    for name in NAMES:
        raw = (directory / name).read_bytes()
        segments = load_segments(raw, 183)
        rows[name] = dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), segments=segments,
                          passed=all(s['aligned'] for s in segments))
    return dict(schema=1, status='PASS' if all(r['passed'] for r in rows.values()) else 'FAIL',
                abi='arm64-v8a', libraries=rows, scope='Native ELF alignment only; no APK or device execution')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('directory', type=Path)
    args = p.parse_args()
    try:
        row = audit(args.directory)
        print(json.dumps(row, indent=2))
        return 0 if row['status'] == 'PASS' else 1
    except (OSError, ValueError) as exc:
        p.exit(2, 'Native library audit failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    raise SystemExit(main())
