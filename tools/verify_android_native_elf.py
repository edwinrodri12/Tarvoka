#!/usr/bin/env python3
"""Check actual ELF headers of the Android APK's native libraries.

Validate ARM64 load segments and report 16 KiB page alignment blockers.
Use --require-16k for release preflight. This does not run the Android loader.
"""
import argparse
from pathlib import Path
import re
import struct
import zipfile

HEADER_SIZE = 64
PROGRAM_HEADER = struct.Struct("<IIQQQQQQ")
PROGRAM_HEADER_SIZE = PROGRAM_HEADER.size
PAGE_SIZE = 16 * 1024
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

    return phoff, phnum


def verify_load_segments(stream, size):
    phoff, phnum = verify_header(stream.read(HEADER_SIZE), size)
    stream.seek(phoff)
    alignments = []
    executable = False
    for _ in range(phnum):
        data = stream.read(PROGRAM_HEADER_SIZE)
        require(len(data) == PROGRAM_HEADER_SIZE, "Truncated ELF program header")
        kind, flags, offset, address, _, filesz, memsz, align = PROGRAM_HEADER.unpack(data)
        if kind != 1:  # PT_LOAD
            continue
        require(filesz <= memsz and offset + filesz <= size, "Invalid ELF PT_LOAD extent")
        require(align >= 4096 and align & (align - 1) == 0, "Invalid ELF PT_LOAD alignment")
        require(address % align == offset % align, "Incongruent ELF PT_LOAD address and offset")
        alignments.append(align)
        if flags & 1 and filesz:  # PF_X
            executable = True
    require(executable, "No file-backed executable ELF PT_LOAD segment")
    return min(alignments)


def native_data_offset(apk, item):
    # zipalign pads the local extra field. Its length can differ from the central directory.
    apk.seek(item.header_offset)
    header = apk.read(30)
    require(len(header) == 30 and header.startswith(b"PK\x03\x04"), "Invalid ZIP local header")
    require(struct.unpack_from("<H", header, 8)[0] == item.compress_type,
            "ZIP compression differs between local and central headers")
    name_size, extra_size = struct.unpack_from("<HH", header, 26)
    return item.header_offset + len(header) + name_size + extra_size


def inspect_apk(path):
    verified, blockers = [], []
    with open(path, "rb") as apk, zipfile.ZipFile(apk) as archive:
        members = archive.infolist()
        require(len(members) == len({item.filename for item in members}), "Duplicate APK ZIP paths")
        native = [item for item in members
                  if item.filename.startswith("lib/") and item.filename.endswith(".so")]
        require(any(item.filename == RUNTIME for item in native), "Missing Godot ARM64 runtime")
        for item in sorted(native, key=lambda item: item.filename):
            require(re.fullmatch(r"lib/arm64-v8a/[^/]+\.so", item.filename),
                    "Unexpected native library path: " + item.filename)
            try:
                offset = native_data_offset(apk, item)
                if item.compress_type == zipfile.ZIP_STORED and offset % PAGE_SIZE:
                    blockers.append(f"{item.filename}: uncompressed ZIP data at byte {offset}")
                with archive.open(item) as stream:
                    alignment = verify_load_segments(stream, item.file_size)
                if alignment < PAGE_SIZE:
                    blockers.append(f"{item.filename}: minimum ELF PT_LOAD alignment {alignment} bytes")
            except ValueError as error:
                raise ValueError(item.filename + ": " + str(error)) from error
            verified.append(item.filename)
    return verified, blockers


def verify_apk(path):
    return inspect_apk(path)[0]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--require-16k", action="store_true",
                        help="Fail if ELF segments or uncompressed ZIP libraries lack 16 KiB alignment")
    args = parser.parse_args()
    try:
        libraries, blockers = inspect_apk(args.apk)
        if blockers:
            message = "16 KiB alignment blocked:\n  " + "\n  ".join(blockers)
            require(not args.require_16k, message)
            print("WARNING: " + message)
        else:
            print("PASS Android 16 KiB alignment: ARM64 ELF segments and uncompressed ZIP libraries")
    except (OSError, EOFError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android native ELF validation failed: " + str(error) + "\n")
    for library in libraries:
        print("  AArch64 ELF64 shared object: " + library)
    print(f"PASS Android native ELF: {len(libraries)} ARM64 shared object headers verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
