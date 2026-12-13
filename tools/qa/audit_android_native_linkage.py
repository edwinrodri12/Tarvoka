#!/usr/bin/env python3
"""Audit strong dynamic imports of the exact original and 16 KiB ARM64 pair.

Static symbol evidence only: not Android linker execution or proof of
minimum SDK compatibility. Optional NDK API 21 stubs check the six new
platform imports, not every runtime API or dlopen/dlsym path.
"""
import argparse
import json
import re
import subprocess
from pathlib import Path

from prepare_android_16k_apk_pair import ORIGINAL, NATIVE, LIBS, digest, sha, need
import zipfile
import tempfile

EXPECTED_NEW = {n + '@LIBC' for n in ('fdopendir', 'fputwc', 'getwc', 'openat', 'ungetwc', 'unlinkat')}


def parse_symbols(text):
    rows = {}
    for line in text.splitlines():
        parts = line.split()
        if not parts or not re.fullmatch(r'\d+:', parts[0]):
            continue
        if parts[0] == '0:' and len(parts) == 7:
            continue
        need(len(parts) >= 8, 'Malformed dynamic symbol row')
        _, _, _, kind, bind, visibility, section, name = parts[:8]
        need(name not in rows, 'Duplicate dynamic symbol: ' + name)
        rows[name] = (kind, bind, visibility, section)
    need(bool(rows), 'No dynamic symbols')
    return rows


def symbols(path):
    return parse_symbols(subprocess.check_output(['readelf', '--dyn-syms', '-W', str(path)], text=True))


def imports(rows, bind):
    return {n for n, (_, b, _, section) in rows.items() if section == 'UND' and b == bind}


def exports(rows):
    result = set()
    for n, (_, b, visibility, section) in rows.items():
        if section != 'UND' and b in ('GLOBAL', 'WEAK', 'UNIQUE') and visibility in ('DEFAULT', 'PROTECTED'):
            result.add(n.replace('@@', '@'))
            if '@@' in n:
                result.add(n.split('@@', 1)[0])
    return result


def summarize(godot, cpp):
    provided = exports(godot) | exports(cpp)
    strong = imports(godot, 'GLOBAL') | imports(cpp, 'GLOBAL')
    external = strong - provided
    missing_cpp = {n for n in external if n.startswith(('_Z', '__cxa', '_Unwind')) and '@' not in n}
    need(not missing_cpp, 'Unresolved strong C++ imports: ' + ', '.join(sorted(missing_cpp)))
    return dict(strong_imports=len(strong), external_imports=sorted(external),
                godot_imports_resolved_by_cpp=len(imports(godot, 'GLOBAL') & exports(cpp)),
                weak_imports=sorted(imports(godot, 'WEAK') | imports(cpp, 'WEAK')))


def compare(old, new):
    a, b = summarize(*old), summarize(*new)
    added = set(b['external_imports']) - set(a['external_imports'])
    need(added == EXPECTED_NEW, 'Unexpected change in external import inventory: ' + str(sorted(added)))
    need(a['weak_imports'] == b['weak_imports'], 'Weak import inventory changed')
    introduced = imports(new[0], 'GLOBAL') - imports(old[0], 'GLOBAL')
    need(introduced <= exports(new[1]), 'New Godot imports not provided by candidate libc++')
    return dict(old=a, new=b, new_godot_imports_resolved_by_cpp=sorted(introduced),
                added_platform_imports=sorted(added),
                removed_platform_imports=sorted(set(a['external_imports']) - set(b['external_imports'])))


def check_stubs(path, expected):
    path = Path(path)
    need(path.is_file() and path.name == 'libc.so', 'Expected NDK API 21 libc.so stub')
    header = subprocess.check_output(['readelf', '-hW', str(path)], text=True)
    need(re.search(r'Machine:\s+AArch64\s*$', header, re.M) is not None, 'Wrong stub architecture')
    missing = set(expected) - exports(symbols(path))
    need(not missing, 'New platform imports absent from stub: ' + ', '.join(sorted(missing)))
    return dict(sha256=digest(path), checked=sorted(expected),
                scope='Supplied stub symbol availability only; independently establish NDK and API level provenance')


def audit(original, native_dir, stub=None):
    original, native_dir = Path(original), Path(native_dir)
    need(digest(original) == ORIGINAL, 'Unexpected original APK digest')
    need({p.name for p in native_dir.iterdir()} == set(NATIVE), 'Unexpected candidate inventory')
    need(all(digest(native_dir/n) == NATIVE[n] for n in NATIVE), 'Unexpected candidate library digest')
    names = ('libgodot_android.so', 'libc++_shared.so')
    with zipfile.ZipFile(original) as z, tempfile.TemporaryDirectory() as work:
        need(len(z.namelist()) == len(set(z.namelist())) and z.testzip() is None, 'Invalid original APK')
        need({n for n in z.namelist() if n.startswith('lib/') and n.endswith('.so')} == LIBS, 'Unexpected original native inventory')
        for name in names:
            (Path(work)/name).write_bytes(z.read('lib/arm64-v8a/' + name))
        row = compare([symbols(Path(work)/n) for n in names], [symbols(native_dir/n) for n in names])
    row.update(schema=1, status='PASS', original_sha256=ORIGINAL, candidate_sha256=NATIVE,
               platform_stub=check_stubs(stub, EXPECTED_NEW) if stub else None,
               scope='Pinned static native pair; no runtime, Android API compatibility or Play certification')
    return row


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('original', type=Path)
    p.add_argument('native_dir', type=Path)
    p.add_argument('--api21-libc-stub', type=Path)
    args = p.parse_args()
    try:
        print(json.dumps(audit(args.original, args.native_dir, args.api21_libc_stub), indent=2))
    except (OSError, ValueError, subprocess.SubprocessError, zipfile.BadZipFile) as exc:
        p.exit(1, 'Native linkage audit failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
