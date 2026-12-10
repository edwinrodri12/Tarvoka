#!/usr/bin/env python3
"""Check actual ELF headers of the Android APK's native libraries.

This detects mislabeled architecture, malformed ELF headers and truncated
program-header tables. It is not a full loader, emulator or device test.
"""
import argparse
from pathlib import Path
import re
import struct
import zipfile

HEADER_SIZE = 64
PROGRAM_HEADER_SIZE = 56
RUNTIME = "lib/arm64-v8a/libgodot_android.so"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def verify_header(header, size):
    require(len(header) == HEADER_SIZE and size >= HEADER_SIZE, "Truncated ELF64 header")
    require(header[:4] == b"\x7fELF", "Invalid ELF magic")
    require(header[4] == 2, "ELF must be 64-bit")
    require(header[5] == 1, "ELF must be little-endian")
    require(header[6] == 1, "Invalid ELF identification version")
    fields = struct.unpack_from("<HHIQQQIHHHHHH", header, 16)
    kind, machine, version, _, phoff, _, _, ehsize, phentsize, phnum, _, _, _ = fields
    require(kind == 3, "ELF must be a shared object (ET_DYN)")
    require(machine == 183, "ELF machine must be AArch64")
    require(version == 1 and ehsize == HEADER_SIZE, "Invalid ELF64 header version or size")
    require(phentsize == PROGRAM_HEADER_SIZE and 0 < phnum < 0xffff,
            "Invalid or unsupported ELF program-header count/size")
    require(phoff >= HEADER_SIZE and phoff + phnum * phentsize <= size,
            "ELF program-header table outside native library")


def verify_apk(path):
    verified = []
    with zipfile.ZipFile(path) as archive:
        members = archive.infolist()
        require(len(members) == len({item.filename for item in members}), "Duplicate APK ZIP paths")
        native = [item for item in members
                  if item.filename.startswith("lib/") and item.filename.endswith(".so")]
        require(any(item.filename == RUNTIME for item in native), "Missing Godot ARM64 runtime")
        for item in sorted(native, key=lambda item: item.filename):
            require(re.fullmatch(r"lib/arm64-v8a/[^/]+\.so", item.filename),
                    "Unexpected native library path: " + item.filename)
            try:
                with archive.open(item) as stream:
                    verify_header(stream.read(HEADER_SIZE), item.file_size)
            except ValueError as error:
                raise ValueError(item.filename + ": " + str(error)) from error
            verified.append(item.filename)
    return verified


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    args = parser.parse_args()
    try:
        libraries = verify_apk(args.apk)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android native ELF validation failed: " + str(error) + "\n")
    for library in libraries:
        print("  AArch64 ELF64 shared object: " + library)
    print(f"PASS Android native ELF: {len(libraries)} ARM64 shared object headers verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
