"""Synthetic ELF header fixtures, not executable native libraries."""
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

from verify_android_native_elf import RUNTIME, inspect_apk, verify_apk, verify_header


def segment(kind=1, flags=5, offset=0, address=0, filesz=120, memsz=120, align=16384):
    return struct.pack("<IIQQQQQQ", kind, flags, offset, address, 0, filesz, memsz, align)


def elf(kind=3, machine=183, version=1, phoff=64, ehsize=64, phentsize=56, phnum=1):
    ident = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
    return ident + struct.pack("<HHIQQQIHHHHHH", kind, machine, version, 0,
                               phoff, 0, 0, ehsize, phentsize, phnum, 0, 0, 0) + segment()


class NativeElfTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / "fixture.apk"

    def apk(self, entries):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
                for name, data in entries:
                    archive.writestr(name, data)
        return self.path

    def test_valid_headers(self):
        names = [RUNTIME, "lib/arm64-v8a/libaudio.so"]
        self.assertEqual(verify_apk(self.apk([(name, elf()) for name in names])), sorted(names))

    def test_mislabeled_architecture(self):
        for machine in (3, 40, 62, 243):
            with self.subTest(machine=machine), self.assertRaisesRegex(ValueError, "AArch64"):
                verify_apk(self.apk([(RUNTIME, elf(machine=machine))]))

    def test_invalid_identification(self):
        for offset, value in ((0, 0), (4, 1), (5, 2), (6, 0)):
            data = bytearray(elf())
            data[offset] = value
            with self.subTest(offset=offset), self.assertRaises(ValueError):
                verify_header(data[:64], len(data))

    def test_invalid_header_fields(self):
        for changes in ({"kind": 2}, {"version": 0}, {"ehsize": 32}, {"phentsize": 32},
                        {"phnum": 0}, {"phnum": 65535}, {"phoff": 32}, {"phoff": 1000},
                        {"phnum": 2}):
            data = elf(**changes)
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                verify_header(data[:64], len(data))

    def test_truncated_or_dummy_library(self):
        for data in (b"not a library", elf()[:63], elf()[:64]):
            with self.subTest(size=len(data)), self.assertRaises(ValueError):
                verify_apk(self.apk([(RUNTIME, data)]))

    def test_bad_zip_paths(self):
        for name in ("lib/x86_64/libfoo.so", "lib/arm64-v8a/sub/libfoo.so", "lib/arm64-v8a/.so"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "path"):
                verify_apk(self.apk([(RUNTIME, elf()), (name, elf())]))

    def test_missing_or_duplicate_runtime(self):
        for entries in ([("lib/arm64-v8a/libfoo.so", elf())], [(RUNTIME, elf()), (RUNTIME, elf())]):
            with self.subTest(entries=len(entries)), self.assertRaises(ValueError):
                verify_apk(self.apk(entries))

    def test_invalid_load_segments(self):
        for changes in ({"kind": 0}, {"flags": 4}, {"filesz": 0}, {"memsz": 119},
                        {"filesz": 121, "memsz": 121}, {"address": 4096},
                        {"align": 0}, {"align": 2048}, {"align": 16385}):
            data = elf()[:64] + segment(**changes)
            with self.subTest(changes=changes), self.assertRaisesRegex(ValueError, "PT_LOAD"):
                verify_apk(self.apk([(RUNTIME, data)]))

    def test_second_segment_blocks_16k_on_compressed_library(self):
        data = elf(phnum=2) + segment(flags=6, align=4096)
        self.apk([(RUNTIME, elf()), ("lib/arm64-v8a/libaudio.so", data)])
        libraries, blockers = inspect_apk(self.path)
        self.assertEqual(len(libraries), 2)
        self.assertEqual(blockers, [
            "lib/arm64-v8a/libaudio.so: minimum ELF PT_LOAD alignment 4096 bytes"
        ])

    def test_uncompressed_zip_alignment(self):
        # Vary the length of a preceding entry to exercise the real local data offset.
        padding = 16384 - 2 * 30 - len("pad") - len(RUNTIME)
        for delta in (-1, 0, 1):
            with zipfile.ZipFile(self.path, "w", compression=zipfile.ZIP_STORED) as archive:
                archive.writestr("pad", bytes(padding + delta))
                archive.writestr(RUNTIME, elf())
            with self.subTest(delta=delta):
                blockers = inspect_apk(self.path)[1]
                if delta:
                    self.assertEqual(blockers, [f"{RUNTIME}: uncompressed ZIP data at byte {16384 + delta}"])
                else:
                    self.assertEqual(blockers, [])

    def test_16k_release_preflight(self):
        script = Path(__file__).with_name("verify_android_native_elf.py")
        for alignment in (4096, 16384, 65536):
            self.apk([(RUNTIME, elf()[:64] + segment(align=alignment))])
            with self.subTest(alignment=alignment):
                result = subprocess.run([sys.executable, str(script), str(self.path), "--require-16k"],
                                        capture_output=True, text=True)
                if alignment == 4096:
                    self.assertEqual(result.returncode, 1)
                    self.assertIn("16 KiB alignment blocked", result.stderr)
                    self.assertNotIn("PASS", result.stdout)
                else:
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertIn("PASS Android 16 KiB alignment", result.stdout)

    def test_cli_pass_and_fail(self):
        script = Path(__file__).with_name("verify_android_native_elf.py")
        for payload, status in ((elf(), 0), (elf(machine=62), 1)):
            self.apk([(RUNTIME, payload)])
            result = subprocess.run([sys.executable, str(script), str(self.path)],
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, status, result.stderr)
            if status == 0:
                self.assertIn("PASS Android native ELF: 1 ARM64 shared object headers verified", result.stdout)
            else:
                self.assertNotIn("PASS", result.stdout)
                self.assertIn("AArch64", result.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
