import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zipfile
from audit_sfx_pack import PREFIX, inventory, apk_resources, pck_resources


def make_pck(path, files):
    index = bytearray()
    content = bytearray()
    for name, data in files.items():
        raw = ("res://" + name).encode()
        raw += b"\0" * (-len(raw) % 4)
        index += struct.pack("<I",len(raw)) + raw
        index += struct.pack("<QQ16sI",len(content),len(data),hashlib.md5(data).digest(),0)
        content += data
    base = 100 + len(index)
    header = struct.pack("<4sIIIIIQ",b"GDPC",2,4,3,0,0,base) + bytes(64) + struct.pack("<I",len(files))
    path.write_bytes(header + index + content)


class PackAudit(unittest.TestCase):
    def test_exact_inventory_and_bytes(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            generated = root / "generated"
            generated.mkdir()
            (generated / "manifest.json").write_text(json.dumps({"schema":1,"count":2,"pcm_bytes":8,"loops":1,"cues":{"one":{},"two":{}}}))
            (generated / "one.res").write_bytes(b"RSRCone")
            (generated / "two.res").write_bytes(b"RSRCtwo")
            files, _ = inventory(generated)
            apk = root / "test.apk"
            pck = root / "test.pck"
            with zipfile.ZipFile(apk,"w") as z:
                for name,data in files.items():
                    z.writestr("assets/"+name,data)
            apk_resources(apk,files)
            make_pck(pck,files)
            pck_resources(pck,files)
            altered = dict(files)
            altered[PREFIX+"one.res"] = b"RSRCxxx"
            make_pck(pck,altered)
            with self.assertRaisesRegex(ValueError,"bytes differ"):
                pck_resources(pck,files)
            with zipfile.ZipFile(apk,"w") as z:
                for name,data in altered.items():
                    z.writestr("assets/"+name,data)
            with self.assertRaisesRegex(ValueError,"bytes differ"):
                apk_resources(apk,files)
            del altered[PREFIX+"two.res"]
            make_pck(pck,altered)
            with self.assertRaisesRegex(ValueError,"inventory"):
                pck_resources(pck,files)
            (generated / "extra.res").write_bytes(b"RSRCextra")
            with self.assertRaisesRegex(ValueError,"inventory"):
                inventory(generated)


if __name__ == "__main__":
    unittest.main()
