import copy
import hashlib
import json
from pathlib import Path
import struct
import tempfile
import unittest
import zipfile
from audit_sfx_pack import PREFIX, inventory, apk_resources, pck_resources, verify_pcm_reference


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


class PrivateCandidateAudit(unittest.TestCase):
    def test_private_candidate_exclusion(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            apk, pck = root/'test.apk', root/'test.pck'
            files = {PREFIX+'one.res': b'RSRCone'}
            for private in (
                'tools/audio_candidates/service_v1/construction.wav.import',
                '.godot/imported/production.wav-'+'a'*32+'.sample',
                'tests/SfxLoopCenterCandidateV33.gdc',
                'assets/generated/sfx_pcm_v33/engine_tracked.res',
            ):
                with self.subTest(private=private):
                    with zipfile.ZipFile(apk,'w') as z:
                        for name,raw in {**files,private:b'candidate'}.items():
                            z.writestr('assets/'+name,raw)
                    make_pck(pck,{**files,private:b'candidate'})
                    with self.assertRaisesRegex(ValueError,'Private audio candidate packaged'):
                        apk_resources(apk,files)
                    with self.assertRaisesRegex(ValueError,'Private audio candidate packaged'):
                        pck_resources(pck,files)


class PcmReferenceAudit(unittest.TestCase):
    def test_reference_identity_and_rejection(self):
        cues = {"two": {"bytes": 4, "pcm_sha256": "b" * 64, "loop": True}, "one": {"bytes": 2, "pcm_sha256": "a" * 64, "loop": False}}
        manifest = {"schema": 1, "count": 2, "pcm_bytes": 6, "loops": 1, "cues": cues}
        rows = {key: {"bytes": row["bytes"], "pcm_sha256": row["pcm_sha256"]} for key, row in cues.items()}
        identity = hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()
        reference = {"schema": 1, "sample_rate": 22050, "count": 2, "pcm_bytes": 6, "identity_sha256": identity}
        self.assertEqual(verify_pcm_reference(manifest, reference), identity)
        altered = copy.deepcopy(manifest)
        altered["cues"]["one"]["pcm_sha256"] = "c" * 64
        with self.assertRaisesRegex(ValueError, "certified reference"):
            verify_pcm_reference(altered, reference)
        altered = copy.deepcopy(manifest)
        altered["cues"]["one"]["bytes"] = 3
        with self.assertRaisesRegex(ValueError, "byte count"):
            verify_pcm_reference(altered, reference)
        altered = copy.deepcopy(manifest)
        altered["cues"]["one"]["loop"] = True
        with self.assertRaisesRegex(ValueError, "loop total"):
            verify_pcm_reference(altered, reference)
        altered = copy.deepcopy(manifest)
        altered["cues"]["one"]["pcm_sha256"] = "INVALID"
        with self.assertRaisesRegex(ValueError, "digest"):
            verify_pcm_reference(altered, reference)
        with self.assertRaisesRegex(ValueError, "reference totals"):
            verify_pcm_reference(manifest, {**reference, "count": 3})
        with self.assertRaisesRegex(ValueError, "invalid PCM reference"):
            verify_pcm_reference(manifest, {**reference, "sample_rate": 44100})

    def test_exact_loop_identity(self):
        cues = {"motor": {"bytes": 4, "pcm_sha256": "a" * 64, "loop": True},
                "shot": {"bytes": 2, "pcm_sha256": "b" * 64, "loop": False}}
        rows = {key: {k: row[k] for k in ("bytes", "pcm_sha256")} for key, row in cues.items()}
        identity = hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()
        manifest = {"schema": 1, "count": 2, "pcm_bytes": 6, "loops": 1, "cues": cues}
        reference = {"schema": 1, "sample_rate": 22050, "count": 2, "pcm_bytes": 6,
                     "identity_sha256": identity, "loop_cues": ["motor"]}
        self.assertEqual(verify_pcm_reference(manifest, reference), identity)
        swapped = copy.deepcopy(manifest)
        swapped["cues"]["motor"]["loop"] = False
        swapped["cues"]["shot"]["loop"] = True
        with self.assertRaisesRegex(ValueError, "loop identities"):
            verify_pcm_reference(swapped, reference)
        for invalid in (None, "motor", ["motor", "motor"], ["shot", "motor"], ["unknown"], [1]):
            with self.subTest(invalid=invalid), self.assertRaisesRegex(ValueError, "loop inventory"):
                verify_pcm_reference(manifest, {**reference, "loop_cues": invalid})


if __name__ == "__main__":
    unittest.main()
