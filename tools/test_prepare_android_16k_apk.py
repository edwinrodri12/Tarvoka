"""Synthetic packaging checks. No Android execution or signing."""
import hashlib
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import prepare_android_16k_apk as lab
from test_verify_android_native_elf import elf, segment


def pin(data):
    return hashlib.sha256(data).hexdigest()


class ApkTests(unittest.TestCase):
    def setUp(self):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        self.root = Path(root.name)
        self.source = self.root / "game.apk"
        self.out = self.root / "aligned.apk"
        self.native = self.root / "native.zip"
        stock = elf()[:64] + segment(align=4096)
        self.entries = {"classes.dex": b"code", "AndroidManifest.xml": b"manifest",
                        "assets/project.binary": b"game", "assets/país": b"utf8",
                        lab.ABI + lab.CPP: stock, lab.ABI + lab.ENGINE: stock + b"engine",
                        "META-INF/MANIFEST.MF": b"old", "META-INF/TEST.RSA": b"signature"}
        self.stock = {lab.CPP: pin(stock), "debug": pin(stock + b"engine")}
        self.rebuilt = {lab.CPP: pin(elf()), "debug": pin(elf() + b"engine")}
        for config, replacement in [(lab.STOCK, self.stock), (lab.REBUILT, self.rebuilt)]:
            replace = patch.dict(config, replacement)
            replace.start()
            self.addCleanup(replace.stop)
        self.write(self.source, self.entries)
        self.write(self.native, {lab.CPP: elf(), lab.ENGINE: elf() + b"engine"})

    def write(self, path, contents):
        with zipfile.ZipFile(path, "w") as output:
            for name, content in contents.items():
                output.writestr(name, content)

    def prepare(self):
        return lab.prepare(self.source, self.native, self.out, "debug")

    def test_unmodified_source_and_safely_aligned_output(self):
        before = lab.digest(self.source)
        row = self.prepare()
        self.assertEqual(before, lab.digest(self.source))
        self.assertEqual(row, lab.compare(self.source, self.out, "debug"))
        self.assertFalse(row["runtime_verified"])
        self.assertEqual(row["unchanged_entries"], 4)
        self.assertTrue(all(v % 16384 == 0 for v in row["library_offsets"].values()))
        with zipfile.ZipFile(self.out) as archive:
            self.assertFalse(any(n.startswith("META-INF/") for n in archive.namelist()))
        with self.assertRaisesRegex(ValueError, "already exists"):
            self.prepare()

    def test_mutated_game_or_alien_abi_denied(self):
        self.prepare()
        self.entries["assets/project.binary"] = b"unrelated"
        self.write(self.source, self.entries)
        with self.assertRaisesRegex(ValueError, "Changed game content"):
            lab.compare(self.source, self.out, "debug")
        self.entries["lib/x86/lab.so"] = elf()
        self.write(self.source, self.entries)
        with self.assertRaisesRegex(ValueError, "Unexpected APK libraries"):
            lab.compare(self.source, self.out, "debug")

    def test_wrong_variant_or_unpinned_input_does_not_leave_output(self):
        with self.assertRaisesRegex(ValueError, "Wrong rebuild"):
            lab.prepare(self.source, self.native, self.out, "release")
        self.entries[lab.ABI + lab.ENGINE] = elf()
        self.write(self.source, self.entries)
        with self.assertRaisesRegex(ValueError, "Unrecognized"):
            self.prepare()
        self.assertFalse(self.out.exists())

    def test_padding_fits_zip_extra_even_for_one_byte_gap(self):
        for alignment in [4, 16384]:
            for start in [0, 1, 13, alignment-1, 65537]:
                extra = lab.padding(start, alignment)
                self.assertEqual((start + len(extra)) % alignment, 0)
                self.assertTrue(not extra or 6 <= len(extra) <= 65535)


if __name__ == "__main__":
    unittest.main()
