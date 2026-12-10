"""Synthetic ELF header fixtures, not executable native libraries."""
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

from verify_android_native_elf import RUNTIME, verify_apk, verify_header


def elf(kind=3, machine=183, version=1, phoff=64, ehsize=64, phentsize=56, phnum=1):
    ident = b"\x7fELF" + bytes([2, 1, 1]) + bytes(9)
    return ident + struct.pack("<HHIQQQIHHHHHH", kind, machine, version, 0,
                               phoff, 0, 0, ehsize, phentsize, phnum, 0, 0, 0) + bytes(56)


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
