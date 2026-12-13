#!/usr/bin/env python3
"""Check actual ELF headers of the Android APK's native libraries.

This detects mislabeled architecture, malformed ELF headers and truncated
program-header tables. It is not a full loader, emulator or device test.
"""
import argparse
import hashlib
import json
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


def load_segments(stream, size, page_size):
    """Report PT_LOAD alignment without treating headers as a loader test."""
    header = stream.read(HEADER_SIZE)
    verify_header(header, size)
    fields = struct.unpack_from("<HHIQQQIHHHHHH", header, 16)
    phoff, phentsize, phnum = fields[4], fields[8], fields[9]
    table_size = phentsize * phnum
    require(phoff + table_size <= 1024 * 1024, "Unsupported large program-header table")
    stream.seek(phoff)
    table = stream.read(table_size)
    require(len(table) == table_size, "Truncated program-header table")
    segments = []
    for index in range(phnum):
        kind, flags, offset, vaddr, _, filesz, memsz, align = struct.unpack_from(
            "<IIQQQQQQ", table, index * phentsize)
        if kind != 1:  # PT_LOAD
            continue
        require(filesz <= memsz and offset <= size and filesz <= size - offset,
                "Invalid PT_LOAD file/memory range")
        require(vaddr + memsz <= (1 << 64), "PT_LOAD virtual range overflows")
        require(align <= 1 or (align & (align - 1)) == 0, "Non-power-of-two PT_LOAD alignment")
        require(align <= 1 or offset % align == vaddr % align, "Incongruent ELF PT_LOAD alignment")
        segments.append({"index": index, "offset": offset, "vaddr": vaddr,
                         "filesz": filesz, "memsz": memsz, "alignment": align,
                         "page_congruent": offset % page_size == vaddr % page_size,
                         "page_aligned": align >= page_size and offset % page_size == vaddr % page_size})
    require(bool(segments), "Missing PT_LOAD segments")
    return segments


def local_data_offset(raw, item, apk_size):
    raw.seek(item.header_offset)
    header = raw.read(30)
    require(len(header) == 30 and header[:4] == b"PK\x03\x04", "Invalid local ZIP header")
    compression = struct.unpack_from("<H", header, 8)[0]
    name_len, extra_len = struct.unpack_from("<HH", header, 26)
    require(compression == item.compress_type and raw.read(name_len) == item.filename.encode("ascii"),
            "Local and central ZIP headers differ")
    offset = item.header_offset + 30 + name_len + extra_len
    require(0 <= offset <= apk_size and item.compress_size <= apk_size - offset,
            "Native ZIP entry outside APK")
    return offset


def inspect_page_size(path, page_size=16384):
    require(page_size in (4096, 16384), "Unsupported Android page size")
    path = Path(path)
    apk_size = path.stat().st_size
    require(0 < apk_size <= 512 * 1024 * 1024, "Invalid APK size")
    libraries = verify_apk(path)
    result = []
    with zipfile.ZipFile(path) as archive, path.open("rb") as raw:
        members = archive.infolist()
        require(len(members) <= 20000 and sum(i.file_size for i in members) <= 1024 * 1024 * 1024,
                "Oversized APK expansion")
        require(all(not i.flag_bits & 1 and i.file_size <= 256 * 1024 * 1024 for i in members),
                "Encrypted or oversized APK member")
        require(archive.testzip() is None, "APK ZIP CRC failure")
        for name in libraries:
            item = archive.getinfo(name)
            try:
                with archive.open(item) as stream:
                    segments = load_segments(stream, item.file_size, page_size)
                offset = local_data_offset(raw, item, apk_size)
            except ValueError as error:
                raise ValueError(name + ": " + str(error)) from error
            stored = item.compress_type == zipfile.ZIP_STORED
            require(stored or item.compress_type == zipfile.ZIP_DEFLATED, "Unsupported native ZIP compression")
            elf_ok = all(s["page_aligned"] for s in segments)
            zip_ok = offset % page_size == 0 if stored else None
            result.append({"path": name, "load_segments": segments,
                           "elf_page_compatible": elf_ok, "zip_compression": item.compress_type,
                           "zip_data_offset": offset, "stored_zip_page_aligned": zip_ok,
                           "static_alignment_pass": elf_ok and zip_ok is not False})
        raw.seek(0)
        digest = hashlib.sha256()
        for chunk in iter(lambda: raw.read(1024 * 1024), b""):
            digest.update(chunk)
    return {"scope": "native_elf_and_stored_zip_alignment_only", "apk_sha256": digest.hexdigest(),
            "page_size": page_size, "libraries": result,
            "static_alignment_pass": all(r["static_alignment_pass"] for r in result),
            "limits": ["Compressed native entries have no direct stored ZIP mmap alignment requirement in this check.",
                       "PT_LOAD and stored ZIP alignment are necessary structural checks, not proof of loader, manifest extraction, runtime or store approval.",
                       "Does not verify APK signature, target SDK or device page size."]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--page-size", type=int, choices=(4096, 16384),
                        help="Also require PT_LOAD and applicable stored ZIP alignment")
    parser.add_argument("--out", type=Path, help="JSON alignment report (requires --page-size)")
    args = parser.parse_args()
    if args.out and args.page_size is None:
        parser.error("--out requires --page-size")
    try:
        if args.page_size is not None:
            report = inspect_page_size(args.apk, args.page_size)
            if args.out:
                require(args.out.resolve() != args.apk.resolve(), "Report must not overwrite APK")
                args.out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
            for library in report["libraries"]:
                print(f"  {library['path']}: ELF alignment {library['elf_page_compatible']}, stored ZIP alignment {library['stored_zip_page_aligned']}")
            if not report["static_alignment_pass"]:
                parser.exit(1, f"Android native alignment failed for {args.page_size}-byte pages\n")
            print(f"PASS Android native static alignment: {args.page_size}-byte pages")
            return 0
        libraries = verify_apk(args.apk)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, "Android native ELF validation failed: " + str(error) + "\n")
    for library in libraries:
        print("  AArch64 ELF64 shared object: " + library)
    print(f"PASS Android native ELF: {len(libraries)} ARM64 shared object headers verified")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
