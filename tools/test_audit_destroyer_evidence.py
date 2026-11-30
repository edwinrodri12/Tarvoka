"""Regression tests for the offline destroyer evidence auditor."""
import hashlib
import json
from pathlib import Path
import struct
import zlib
import tempfile
import unittest
import zipfile

import audit_destroyer_evidence as audit


def fixture_png(width, height):
    """Valid synthetic grayscale PNG; explicitly not a game render."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (audit.PNG_SIGNATURE + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes((width + 1) * height))) + chunk(b"IEND", b""))


class AuditTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)

    def native_zip(self, revision, delta=0, mutate=None):
        # Minimal synthetic byte fixtures test integrity/schema, not rendering.
        views = ([str(i) for i in range(16)] + [f"D{i}" for i in range(5)]
                 + [f"faction_{i}" for i in range(-1, 8)] + [f"orbit_{i:02d}" for i in range(14)]
                 + [f"sink_{i}" for i in range(4)] + [f"compare_{m}_{i}" for m in ("destroyer", "bastion") for i in range(2)]
                 + [f"light_{i}" for i in range(2)] + [f"silhouette_{l}_{i}" for l in (8, 13) for i in range(2)]
                 + ["detail_D2", "detail_D3", "graded_D2", "graded_D3"])
        payload = fixture_png(900, 650)
        entries = {f"destroyer_v{revision}_{view}.png": payload for view in views}
        entries["evidence.json"] = json.dumps({k: hashlib.sha256(v).hexdigest() for k, v in entries.items()}).encode()
        rows = [{"faction": f, "lod": l, "damage": d, "allocated_meshes": 12, "visible_meshes": 10,
                 "visible_triangles": 100 + (delta if l == 13 else 0)} for f, l, d in sorted(audit.STATES)]
        entries["workload.json"] = json.dumps(rows).encode()
        if mutate:
            mutate(entries)
        path = self.root / f"native-{revision}.zip"
        with zipfile.ZipFile(path, "w") as z:
            for k, v in entries.items():
                z.writestr(k, v)
        return path

    def browser_zip(self, error=False, damage=False, damage_mutator=None):
        path = self.root / "browser.zip"
        reports = []
        damage_reports = []
        with zipfile.ZipFile(path, "w") as z:
            for width, height in ((1280, 720), (844, 390)):
                info = {"role": "destroyer", "revision": "1.36" if damage else "1.32", "lod": 13, "stage": 0, "factions": 9, "damage_states": 5}
                info.update({k: True for k in ("controls_visible", "generic_animation_hidden", "generic_faction_hidden", "naval_controls_in_quick_panel", "water_visible")})
                if damage:
                    info.update({"visible_smoke": 0, "visible_fire": 0, "translucent_smoke": 5, "unexpected_alpha": 0})
                reports.append({"width": width, "height": height, "info": info, "errors": ["injected"] if error else [], "compact_navigation": True})
                payload = fixture_png(width, height)
                for suffix in ("", "-menu"):
                    z.writestr(f"destroyer-{width}{suffix}.png", payload)
                if damage:
                    damaged = dict(info, stage=3, visible_smoke=5, visible_fire=4)
                    damage_reports.append({"width": width, "height": height, "info": damaged, "errors": []})
                    z.writestr(f"destroyer-{width}-D3.png", payload)
            z.writestr("report.json", json.dumps(reports))
            if damage:
                if damage_mutator:
                    damage_mutator(damage_reports)
                z.writestr("damage-report.json", json.dumps(damage_reports))
        return path

    def test_expected_delta(self):
        old = audit.native(self.native_zip(131))
        new = audit.native(self.native_zip(132, 208))
        report = audit.compare(old, new, 208, 0)
        self.assertEqual(report["inspection_states"], 45)
        self.assertEqual(report["tactical_states"], 45)
        self.assertEqual(old["images"] + new["images"], 124)
        with self.assertRaisesRegex(ValueError, "unexpected triangle delta"):
            audit.compare(old, new, 0, 0)

    def test_external_hash(self):
        path = self.native_zip(131)
        self.assertEqual(audit.native(path, audit.file_digest(path))["revision"], "131")
        with self.assertRaisesRegex(ValueError, "ZIP SHA-256 mismatch"):
            audit.native(path, "0" * 64)

    def test_modified_png(self):
        def mutate(entries):
            entries["destroyer_v132_0.png"] += b"changed"
        with self.assertRaisesRegex(ValueError, "invalid PNG or digest"):
            audit.native(self.native_zip(132, mutate=mutate))

    def test_corrupt_png_with_matching_manifest(self):
        def mutate(entries):
            name = "destroyer_v132_0.png"
            payload = bytearray(entries[name])
            payload[29] ^= 1
            entries[name] = bytes(payload)
            manifest = json.loads(entries["evidence.json"])
            manifest[name] = hashlib.sha256(payload).hexdigest()
            entries["evidence.json"] = json.dumps(manifest).encode()
        with self.assertRaisesRegex(ValueError, "PNG CRC mismatch"):
            audit.native(self.native_zip(132, mutate=mutate))

    def test_wrong_native_dimensions(self):
        def mutate(entries):
            name = "destroyer_v132_0.png"
            entries[name] = fixture_png(800, 600)
            manifest = json.loads(entries["evidence.json"])
            manifest[name] = hashlib.sha256(entries[name]).hexdigest()
            entries["evidence.json"] = json.dumps(manifest).encode()
        with self.assertRaisesRegex(ValueError, "incorrect native PNG dimensions"):
            audit.native(self.native_zip(132, mutate=mutate))

    def test_truncated_png(self):
        with self.assertRaisesRegex(ValueError, "missing PNG end chunk"):
            audit.png_dimensions(fixture_png(900, 650)[:-12])
        with self.assertRaisesRegex(ValueError, "trailing PNG data"):
            audit.png_dimensions(fixture_png(900, 650) + b"trailing")

    def test_missing_workload(self):
        def mutate(entries):
            entries["workload.json"] = json.dumps(json.loads(entries["workload.json"])[:-1]).encode()
        with self.assertRaisesRegex(ValueError, "expected 90 workload states"):
            audit.native(self.native_zip(132, mutate=mutate))

    def test_mesh_budget(self):
        def mutate(entries):
            rows = json.loads(entries["workload.json"])
            rows[0]["allocated_meshes"] += 1
            entries["workload.json"] = json.dumps(rows).encode()
        old = audit.native(self.native_zip(131))
        new = audit.native(self.native_zip(132, mutate=mutate))
        with self.assertRaisesRegex(ValueError, "mesh budget changed"):
            audit.compare(old, new, 0, 0)

    def test_missing_view(self):
        def mutate(entries):
            manifest = json.loads(entries["evidence.json"])
            payload = entries.pop("destroyer_v132_0.png")
            manifest["destroyer_v132_unknown.png"] = manifest.pop("destroyer_v132_0.png")
            entries["destroyer_v132_unknown.png"] = payload
            entries["evidence.json"] = json.dumps(manifest).encode()
        with self.assertRaisesRegex(ValueError, "missing required views"):
            audit.native(self.native_zip(132, mutate=mutate))

    def test_browser(self):
        self.assertEqual(audit.browser(self.browser_zip(), "132")["errors"], 0)
        with self.assertRaisesRegex(ValueError, "incorrect model revision/state"):
            audit.browser(self.browser_zip(), "131")
        with self.assertRaisesRegex(ValueError, "browser errors"):
            audit.browser(self.browser_zip(error=True), "132")

    def test_browser_damage_complete(self):
        result = audit.browser(self.browser_zip(damage=True), "136", require_damage=True)
        self.assertEqual(result["critical_damage_viewports"], [(844, 390), (1280, 720)])

    def test_browser_damage_required(self):
        with self.assertRaisesRegex(ValueError, "missing critical damage evidence"):
            audit.browser(self.browser_zip(), "132", require_damage=True)

    def test_browser_damage_missing_fire(self):
        def mutate(reports):
            reports[0]["info"]["visible_fire"] = 3
        with self.assertRaisesRegex(ValueError, "invalid critical damage FX state"):
            audit.browser(self.browser_zip(damage=True, damage_mutator=mutate), "136")

    def test_browser_damage_unexpected_alpha(self):
        def mutate(reports):
            reports[1]["info"]["unexpected_alpha"] = 1
        with self.assertRaisesRegex(ValueError, "invalid critical damage FX state"):
            audit.browser(self.browser_zip(damage=True, damage_mutator=mutate), "136")

    def test_browser_damage_wrong_stage(self):
        def mutate(reports):
            reports[1]["info"]["stage"] = 2
        with self.assertRaisesRegex(ValueError, "incorrect critical damage revision/state"):
            audit.browser(self.browser_zip(damage=True, damage_mutator=mutate), "136")

    def test_browser_damage_duplicate_viewport(self):
        def mutate(reports):
            reports[1]["width"], reports[1]["height"] = 1280, 720
        with self.assertRaisesRegex(ValueError, "invalid critical damage viewport"):
            audit.browser(self.browser_zip(damage=True, damage_mutator=mutate), "136")


if __name__ == "__main__":
    unittest.main()
