#!/usr/bin/env python3
"""Prepare a native-only NDK r28b build experiment on pristine Godot 4.3.

No game edits, no Android manifest/Gradle SDK upgrade, no APK signing.
This is an experimental adaptation of upstream NDK changes, not a proven backport.
"""
import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path

COMMIT = '77dcf97d82cbfe4e4615475fa52ca03da645dbd8'
NDK = '28.1.13356709'
BLOBS = {
    'platform/android/detect.py': '0a10754e246a18322ed6c02a4a5149d9bbcd2af8',
    'platform/android/SCsub': '8c88b419b331b9c318133f794230f847c00cf79c',
    'platform/android/java/app/config.gradle': 'eb9ad9de059e25b625cf4ffc8bf04fe19b9557a9',
}
OLD_STL = '''    stl_lib_path = (
        str(env["ANDROID_NDK_ROOT"]) + "/sources/cxx-stl/llvm-libc++/libs/" + lib_arch_dir + "/libc++_shared.so"
    )'''
NEW_STL = '''    # TARVOKA experiment: NDK r28b stores libc++ in the LLVM sysroot.
    # This adaptation is deliberately restricted to the Linux build host.
    triple = {"arm64-v8a": "aarch64-linux-android", "x86_64": "x86_64-linux-android",
              "armeabi-v7a": "arm-linux-androideabi", "x86": "i686-linux-android"}[lib_arch_dir]
    stl_lib_path = (
        str(env["ANDROID_NDK_ROOT"]) + "/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/"
        + triple + "/libc++_shared.so"
    )'''


def need(ok, message):
    if not ok:
        raise ValueError(message)


def blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def replace_once(text, old, new):
    need(text.count(old) == 1, 'Unexpected or repeated source anchor: ' + old)
    return text.replace(old, new, 1)


def transform(path, raw):
    text = raw.decode('utf-8')
    if path == 'platform/android/detect.py':
        text = replace_once(text, 'return "23.2.8568313"', 'return "' + NDK + '"')
        anchor = '    env.Append(LINKFLAGS="-Wl,--gc-sections -Wl,--no-undefined -Wl,-z,now".split())'
        text = replace_once(text, anchor, anchor + '\n    if env["arch"] in ("arm64", "x86_64"):\n        env.Append(LINKFLAGS=["-Wl,-z,max-page-size=16384"])')
    elif path == 'platform/android/SCsub':
        text = replace_once(text, OLD_STL, NEW_STL)
    elif path == 'platform/android/java/app/config.gradle':
        text = replace_once(text, "ndkVersion         : '23.2.8568313'", "ndkVersion         : '" + NDK + "'")
    else:
        raise ValueError('Unexpected source path')
    return text.encode('utf-8')


def git(root, *args):
    return subprocess.check_output(['git', '-C', str(root), *args], text=True).strip()


def prepare(root, apply=False):
    root = Path(root).resolve()
    need(sys.platform.startswith('linux'), 'Experiment requires Linux host')
    need(Path(git(root, 'rev-parse', '--show-toplevel')).resolve() == root, 'Expected source root')
    need(git(root, 'rev-parse', 'HEAD') == COMMIT, 'Unexpected engine commit')
    need(not git(root, 'status', '--porcelain', '--untracked-files=no'), 'Tracked source changes already present')
    before, after = {}, {}
    for name, expected in BLOBS.items():
        path = root / name
        need(path.resolve().is_relative_to(root) and not path.is_symlink(), 'Unsafe source path: ' + name)
        raw = path.read_bytes()
        need(blob(raw) == expected, 'Source blob mismatch: ' + name)
        before[name] = raw
        after[name] = transform(name, raw)
    if apply:
        changed = []
        try:
            for name, raw in after.items():
                changed.append(name)
                (root / name).write_bytes(raw)
        except OSError:
            for name in reversed(changed):
                (root / name).write_bytes(before[name])
            raise
    return dict(schema=1, status='PASS', engine_commit=COMMIT, ndk=NDK, applied=apply,
                files={n: dict(before=blob(before[n]), after=blob(after[n])) for n in before},
                scope='Source preparation only; not a built engine or API 36 / 16 KiB runtime certification')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('engine_root', type=Path)
    p.add_argument('--apply', action='store_true')
    a = p.parse_args()
    try:
        print(json.dumps(prepare(a.engine_root, a.apply), indent=2))
    except (OSError, ValueError, subprocess.CalledProcessError) as exc:
        p.exit(1, 'Native backport preparation failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
