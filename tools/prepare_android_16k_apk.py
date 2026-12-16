#!/usr/bin/env python3
"""Prepare an unsigned Godot 4.3 ARM64 APK for 16 KiB page testing.

Uses only the two reviewed native pairs. No signing credentials, publishing or
modifications to the input export. Run verify again on the final signed APK.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import tempfile
import zipfile

from verify_android_native_elf import PAGE_SIZE, inspect_apk, native_data_offset, require

ABI = "lib/arm64-v8a/"
ENGINE = "libgodot_android.so"
CPP = "libc++_shared.so"
STOCK = {
    CPP: "f8ccc2038a0774cde288d8e58390236ad2605aad6515dfa0d146647cf40ddbb0",
    "debug": "a426523b85ae0a8f404dbdb6f8080b551399447a7c36c89c6eaa0bd0bf025638",
    "release": "79c7635a0b1a19d1950afb31ba3a1e4bc7e7a39bf60f6e26245287cd9d488563",
}
# Godot 77dcf97d8, Android NDK r28b. Actions runs 49084100411 and 49203387370.
REBUILT = {
    CPP: "77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754",
    "debug": "87909a92a5f320f6bf612901cc372307f9e5fb723c881065d86e0b5e57c616e8",
    "release": "c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0",
}
LIBS = {ABI + CPP, ABI + ENGINE}
V1_SIGNATURE = re.compile(r"META-INF/(?:MANIFEST\.MF|[A-Z0-9_-]{1,8}\.(?:SF|RSA|DSA|EC))")


def digest(path):
    with path.open("rb") as stream:
        value = hashlib.sha256()
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
        return value.hexdigest()


def inventory(apk):
    names = set(apk.namelist())
    require(len(names) == len(apk.infolist()), "Duplicate APK paths")
    require({n for n in names if n.startswith("lib/")} == LIBS, "Unexpected APK libraries")
    require({"AndroidManifest.xml", "classes.dex", "assets/project.binary"} <= names, "Not a game APK")
    require(all(not n.startswith("/") and "\\" not in n and ".." not in n.split("/") for n in names),
            "Unsafe APK member")
    return {n for n in names if not V1_SIGNATURE.fullmatch(n)}


def check_pair(archive, prefix, pins, mode):
    for name in (CPP, ENGINE):
        data = archive.read(prefix + name)
        require(hashlib.sha256(data).hexdigest() == pins[mode if name == ENGINE else name],
                f"Unrecognized {mode} binary: {name}")


def native_pair(path, mode):
    if path.is_dir():
        source = {name: (path / name).read_bytes() for name in (CPP, ENGINE)}
    else:
        with zipfile.ZipFile(path) as archive:
            prefix = "native/arm64-v8a/" if "native/arm64-v8a/" + ENGINE in archive.namelist() else ""
            require(len(set(archive.namelist())) == len(archive.namelist()), "Duplicate native ZIP paths")
            source = {name: archive.read(prefix + name) for name in (CPP, ENGINE)}
    for name, data in source.items():
        require(hashlib.sha256(data).hexdigest() == REBUILT[mode if name == ENGINE else name],
                "Wrong rebuild for " + name)
    return {ABI + n: data for n, data in source.items()}


def padding(start, alignment):
    # Android's 0xd935 alignment extra field includes a uint16 alignment.
    if start % alignment == 0:
        return b""
    zeros = -(start + 6) % alignment
    return struct.pack("<HHH", 0xd935, zeros + 2, alignment) + bytes(zeros)


def repack(original, output, replacements):
    with zipfile.ZipFile(output, "x", allowZip64=False) as target:
        for item in original.infolist():
            name = item.filename
            if V1_SIGNATURE.fullmatch(name):
                continue
            info = zipfile.ZipInfo(name, item.date_time)
            info.external_attr = item.external_attr
            info.compress_type = zipfile.ZIP_STORED if name in replacements else item.compress_type
            if info.compress_type == zipfile.ZIP_STORED:
                start = target.fp.tell() + 30 + len(name.encode("utf-8"))
                info.extra = padding(start, PAGE_SIZE if name in replacements else 4)
            target.writestr(info, replacements[name] if name in replacements else original.read(item))


def compare(source, candidate, mode):
    with zipfile.ZipFile(source) as old, zipfile.ZipFile(candidate) as new, candidate.open("rb") as raw:
        names = inventory(old)
        require(names == inventory(new), "Changed APK member inventory")
        check_pair(old, ABI, STOCK, mode)
        check_pair(new, ABI, REBUILT, mode)
        offsets = {}
        for name in sorted(names):
            entry = new.getinfo(name)
            if name in LIBS:
                require(entry.compress_type == zipfile.ZIP_STORED, "Compressed native code")
                offsets[name] = native_data_offset(raw, entry)
            else:
                require(old.read(name) == new.read(name), "Changed game content: " + name)
                if entry.compress_type == zipfile.ZIP_STORED:
                    require(native_data_offset(raw, entry) % 4 == 0, "Unaligned data: " + name)
    _, blockers = inspect_apk(candidate)
    require(not blockers, str(blockers))
    return {"variant": mode, "source_sha256": digest(source), "apk_sha256": digest(candidate),
            "library_offsets": offsets, "unchanged_entries": len(names) - 2,
            "page_size": PAGE_SIZE, "runtime_verified": False}


def prepare(source, native, output, mode):
    require(not output.exists(), "Output already exists")
    replacements = native_pair(native, mode)
    with tempfile.TemporaryDirectory(dir=output.parent) as work:
        tmp = Path(work) / "unaltered-game-unsigned.apk"
        with zipfile.ZipFile(source) as old:
            inventory(old)
            check_pair(old, ABI, STOCK, mode)
            repack(old, tmp, replacements)
        result = compare(source, tmp, mode)
        os.link(tmp, output)  # Atomic, including when another job creates the output first.
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["debug", "release"])
    parser.add_argument("source", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--prepare-from", type=Path, help="Pinned native ZIP or directory. Omit to verify only.")
    args = parser.parse_args()
    try:
        if args.prepare_from:
            report = prepare(args.source, args.prepare_from, args.candidate, args.mode)
        else:
            report = compare(args.source, args.candidate, args.mode)
        print(json.dumps(report, indent=2))
    except (KeyError, OSError, ValueError, RuntimeError, zipfile.BadZipFile) as exc:
        parser.exit(1, f"16 KiB APK check failed: {exc}\n")


if __name__ == "__main__":
    main()
