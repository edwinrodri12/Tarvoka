import io
import struct
import unittest
from zipfile import ZipFile

from verify_catalog_apk import SCRIPTS, verify


class CatalogTests(unittest.TestCase):
    def fixture(self):
        entries = {}
        for script in SCRIPTS:
            base = "scripts/ui/" + script + ".gd"
            entries["assets/"+base+"c"] = b"GDSC"
            entries["assets/"+base+".remap"] = f'[remap]\npath="res://{base}c"'
        for index in range(-1, 8):
            name = f"faction_{index}.png"
            path = f".godot/imported/{name}-a.ctex"
            entries[f"assets/assets/catalog/{name}.import"] = f'path="res://{path}"'
            entries["assets/"+path] = struct.pack("<4sIIIi", b"GST2", 1, 896, 128 if index == -1 else 768, index)
        return entries

    def inspect(self, entries):
        archive = io.BytesIO()
        with ZipFile(archive, "w") as out:
            for name, value in entries.items():
                out.writestr(name, value)
        return verify(archive)

    def test_complete(self):
        self.assertEqual(len(self.inspect(self.fixture())["texture_sha256"]), 9)

    def test_missing(self):
        for path in ("assets/scripts/ui/BattlePublicMotion3D.gdc", "assets/assets/catalog/faction_-1.png.import",
                     "assets/.godot/imported/faction_7.png-a.ctex"):
            with self.subTest(path=path), self.assertRaises(KeyError):
                files = self.fixture()
                del files[path]
                self.inspect(files)

    def test_substituted(self):
        key = "assets/.godot/imported/faction_0.png-a.ctex"
        for replacement in (self.fixture()[key.replace("_0", "_1")], self.fixture()[key.replace("_0", "_-1")]):
            with self.assertRaises(ValueError):
                self.inspect({**self.fixture(), key: replacement})

    def test_wrong_mapping(self):
        files = self.fixture()
        name = "assets/assets/catalog/faction_0.png.import"
        files[name] = files[name.replace("_0", "_2")]
        with self.assertRaises(ValueError):
            self.inspect(files)
