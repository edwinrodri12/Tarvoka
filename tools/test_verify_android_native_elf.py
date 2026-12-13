"""Synthetic ELF header fixtures, not executable native libraries."""
from pathlib import Path
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

from verify_android_native_elf import RUNTIME, inspect_page_size, verify_apk, verify_header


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


def load_elf(align=16384, offset=0, vaddr=0, filesz=120, memsz=120):
    return elf()[:64] + struct.pack("<IIQQQQQQ", 1, 5, offset, vaddr, 0, filesz, memsz, align)


class PageAlignmentTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / "fixture.apk"

    def save(self, data, stored=False, aligned=False):
        info = zipfile.ZipInfo(RUNTIME)
        info.compress_type = zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED
        if aligned:
            extra_length = 16384 - 30 - len(RUNTIME.encode("ascii"))
            info.extra = struct.pack("<HH", 0xcafe, extra_length - 4) + bytes(extra_length - 4)
        with zipfile.ZipFile(self.path, "w") as archive:
            archive.writestr(info, data)
        return self.path

    def test_valid_compressed_16k(self):
        result = inspect_page_size(self.save(load_elf()))
        self.assertTrue(result["static_alignment_pass"])
        self.assertIsNone(result["libraries"][0]["stored_zip_page_aligned"])
        self.assertEqual(result["libraries"][0]["load_segments"][0]["alignment"], 16384)

    def test_4k_is_not_16k(self):
        apk = self.save(load_elf(align=4096))
        self.assertTrue(inspect_page_size(apk, 4096)["static_alignment_pass"])
        self.assertFalse(inspect_page_size(apk, 16384)["static_alignment_pass"])
        self.assertEqual(verify_apk(apk), [RUNTIME])

    def test_stored_zip_alignment(self):
        result = inspect_page_size(self.save(load_elf(), stored=True))
        self.assertTrue(result["libraries"][0]["elf_page_compatible"])
        self.assertFalse(result["static_alignment_pass"])
        result = inspect_page_size(self.save(load_elf(), stored=True, aligned=True))
        self.assertEqual(result["libraries"][0]["zip_data_offset"], 16384)
        self.assertTrue(result["static_alignment_pass"])

    def test_congruence_and_ranges_fail_closed(self):
        for data, message in [(load_elf(vaddr=4096), "Incongruent"),
                              (load_elf(align=12288), "Non-power-of-two"),
                              (load_elf(filesz=121, memsz=120), "range"),
                              (load_elf(filesz=121, memsz=121), "range"),
                              (elf(), "Missing PT_LOAD")]:
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                inspect_page_size(self.save(data))

    def test_invalid_page_size(self):
        with self.assertRaisesRegex(ValueError, "Unsupported Android page size"):
            inspect_page_size(self.save(load_elf()), 8192)

    def test_cli_rejects_4k_and_preserves_report(self):
        script = Path(__file__).with_name("verify_android_native_elf.py")
        apk = self.save(load_elf(align=4096))
        report = self.path.with_suffix(".json")
        result = subprocess.run([sys.executable, str(script), str(apk), "--page-size", "16384", "--out", str(report)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertNotIn("PASS", result.stdout)
        self.assertIn('"static_alignment_pass": false', report.read_text())

    def test_cli_never_overwrites_apk(self):
        script = Path(__file__).with_name("verify_android_native_elf.py")
        apk = self.save(load_elf())
        original = apk.read_bytes()
        result = subprocess.run([sys.executable, str(script), str(apk), "--page-size", "16384", "--out", str(apk)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(apk.read_bytes(), original)



if __name__ == "__main__":
    unittest.main(verbosity=2)
