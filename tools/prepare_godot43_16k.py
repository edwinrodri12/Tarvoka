#!/usr/bin/env python3
"""Apply a narrowly scoped, experimental r28b native-build backport to Godot 4.3.

Only the exact upstream 4.3-stable source files are accepted. No game source,
Gradle/SDK migration, export template, ELF header or binary is modified.
"""
import argparse
import hashlib
import json
import subprocess
from pathlib import Path

UPSTREAM = "77dcf97d82cbfe4e4615475fa52ca03da645dbd8"
NDK = "28.1.13356709"
OLD_NDK = "23.2.8568313"
DETECT = "platform/android/detect.py"
SCSUB = "platform/android/SCsub"
CONFIG = "platform/android/java/app/config.gradle"
# Git blob IDs read from the exact upstream release, not inferred from a tag.
BLOBS = {
    DETECT: "0a10754e246a18322ed6c02a4a5149d9bbcd2af8",
    SCSUB: "8c88b419b331b9c318133f794230f847c00cf79c",
    CONFIG: "eb9ad9de059e25b625cf4ffc8bf04fe19b9557a9",
}
OLD_STL = '''    stl_lib_path = (
        str(env["ANDROID_NDK_ROOT"]) + "/sources/cxx-stl/llvm-libc++/libs/" + lib_arch_dir + "/libc++_shared.so"
    )'''
NEW_STL = '''    # TARVOKA isolated native-build experiment: Linux ARM64 only.
    # NDK r28b stores libc++ in the LLVM sysroot (upstream PR #105611).
    if not sys.platform.startswith("linux") or env["arch"] != "arm64":
        raise RuntimeError("16 KiB experiment supports Linux ARM64 builds only")
    stl_lib_path = (
        str(env["ANDROID_NDK_ROOT"])
        + "/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so"
    )'''


def need(condition, message):
    if not condition:
        raise ValueError(message)


def blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest()


def replace_once(source, old, new):
    need(source.count(old) == 1, "Missing or ambiguous backport anchor")
    return source.replace(old, new, 1)


def patch_sources(sources):
    need(set(sources) == set(BLOBS), "Unexpected upstream file set")
    for path, expected in BLOBS.items():
        need(blob(sources[path]) == expected, "Unexpected upstream blob: " + path)
    result = dict(sources)
    result[DETECT] = replace_once(sources[DETECT].decode(), f'return "{OLD_NDK}"', f'return "{NDK}"').encode()
    result[SCSUB] = replace_once(sources[SCSUB].decode(), OLD_STL, NEW_STL).encode()
    result[CONFIG] = replace_once(sources[CONFIG].decode(), f"ndkVersion         : '{OLD_NDK}'", f"ndkVersion         : '{NDK}'").encode()
    return result


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args], text=True).strip()


def prepare(root):
    root = Path(root).resolve()
    need(git(root, "rev-parse", "--show-toplevel") == str(root), "Not the upstream repository root")
    need(git(root, "rev-parse", "HEAD") == UPSTREAM, "Wrong Godot source revision")
    need(not git(root, "status", "--porcelain", "--untracked-files=all"), "Upstream source must be clean")
    sources = {name: (root / name).read_bytes() for name in BLOBS}
    patched = patch_sources(sources)
    # Validate all inputs and construct all outputs before writing any file.
    compile(patched[DETECT], DETECT, "exec")
    compile(patched[SCSUB], SCSUB, "exec")
    for name, data in patched.items():
        (root / name).write_bytes(data)
    changed = set(git(root, "diff", "--name-only").splitlines())
    need(changed == set(BLOBS), "Unexpected source changes")
    return {"scope": "experimental_native_build_source_backport_only", "upstream_commit": UPSTREAM,
            "ndk_version": NDK, "files": {name: {"before": blob(sources[name]), "after": blob(patched[name]),
            "sha256_after": hashlib.sha256(patched[name]).hexdigest()} for name in sorted(BLOBS)},
            "engine_version_changed": False, "game_source_changed": False,
            "native_build_certified": False, "runtime_certified": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    try:
        need(not args.out.resolve().is_relative_to(args.source.resolve()), "Report must be outside source checkout")
        result = prepare(args.source)
        args.out.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
        print("PASS exact Godot 4.3 source backport preparation; native build not yet certified")
    except (ValueError, OSError, subprocess.CalledProcessError, SyntaxError) as error:
        parser.exit(1, f"Godot 4.3 backport preparation failed: {error}\n")


if __name__ == "__main__":
    main()
