#!/usr/bin/env python3
"""Bind the Android QA workflow's declared sources to a complete SHA-256 inventory.

This covers the declared trigger scope, not every transitive game dependency.
Use the tracked helper inventory so generated Godot files cannot change it.
"""
import argparse
import hashlib
from pathlib import Path, PurePosixPath
import re
import subprocess

WORKFLOW = '.github/workflows/android-playable-smoke-qa.yml'
HELPERS = 'tests/helpers/**'
REQUIRED = {WORKFLOW, HELPERS, 'project.godot', 'export_presets.cfg',
            'scenes/Main.tscn', 'tools/qa/android_source_manifest.py',
            'tools/qa/test_android_source_manifest.py'}
HEADER = 'on:\n  pull_request:\n    paths:\n'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def safe_path(path):
    require(isinstance(path, str) and re.fullmatch(r'[A-Za-z0-9_./-]+', path) is not None,
            'Invalid source path: ' + str(path))
    parsed = PurePosixPath(path)
    require(not parsed.is_absolute() and parsed.as_posix() == path and '..' not in parsed.parts
            and path not in ('.', ''), 'Unsafe source path: ' + path)
    return path


def expected_paths(root):
    root = Path(root)
    workflow = (root / WORKFLOW).read_text(encoding='utf-8')
    require(workflow.count(HEADER) == 1, 'Missing or ambiguous workflow trigger declaration')
    block = workflow.split(HEADER, 1)[1].split('  workflow_dispatch:\n', 1)
    require(len(block) == 2, 'Missing workflow trigger boundary')
    patterns = []
    for line in block[0].splitlines():
        match = re.fullmatch(r"      - '([^']+)'", line)
        require(match is not None, 'Unexpected workflow trigger syntax: ' + line)
        patterns.append(match.group(1))
    require(len(patterns) == len(set(patterns)) and REQUIRED <= set(patterns),
            'Missing or duplicate required workflow triggers')
    paths = []
    for pattern in patterns:
        if pattern == HELPERS:
            raw = subprocess.check_output(['git', 'ls-files', '-z', '--', 'tests/helpers/'], cwd=root)
            helpers = [p for p in raw.decode('utf-8').split('\0') if p]
            require(helpers and all(p.startswith('tests/helpers/') for p in helpers),
                    'Missing tracked QA helpers')
            paths.extend(safe_path(p) for p in helpers)
        else:
            paths.append(safe_path(pattern))
    require(len(paths) == len(set(paths)), 'Duplicate source manifest path')
    return sorted(paths)


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def manifest(root):
    root = Path(root).resolve()
    entries = []
    for name in expected_paths(root):
        path = root / name
        require(path.is_file() and path.resolve() == path, 'Missing or unsafe source: ' + name)
        entries.append(digest(path) + '  ' + name + '\n')
    return ''.join(entries)


def verify(root, path):
    expected = manifest(root).encode('utf-8')
    actual = Path(path).read_bytes()
    require(actual == expected, 'Source manifest inventory or SHA-256 mismatch')
    return len(expected.splitlines())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('mode', choices=('write', 'verify'))
    parser.add_argument('path', type=Path)
    parser.add_argument('--root', type=Path, default=Path('.'))
    args = parser.parse_args()
    try:
        if args.mode == 'write':
            data = manifest(args.root)
            args.path.write_bytes(data.encode('utf-8'))
            count = len(data.splitlines())
        else:
            count = verify(args.root, args.path)
        print(f'PASS Android source manifest: {count} exact declared sources ({args.mode})')
    except (ValueError, OSError, subprocess.SubprocessError) as error:
        parser.exit(1, f'Android source manifest failed: {error}\n')


if __name__ == '__main__':
    main()
