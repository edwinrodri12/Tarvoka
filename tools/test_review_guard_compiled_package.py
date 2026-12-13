"""Synthetic Godot 4.3 PCK fixtures; never actual export evidence."""
import hashlib
import struct
import unittest
from pathlib import Path
from review_guard_compiled_package import verify, sha, REQUIRED, PRESET, ADAPTER, INTEGRAL, INTEGRAL_ENTRY


def pack_files(files):
    rows, content = [], bytearray()
    for path, data in files.items():
        encoded = path.encode()
        encoded += b'\0' * ((-len(encoded)) % 4)
        rows.append(struct.pack('<I', len(encoded)) + encoded + struct.pack('<QQ16sI', len(content), len(data), hashlib.md5(data).digest(), 0))
        content.extend(data)
    index = b''.join(rows)
    header = struct.pack('<4sIIIIIQ', b'GDPC', 2, 4, 3, 0, 0, 100+len(index))
    return header + b'\0'*64 + struct.pack('<I', len(rows)) + index + content


class GuardCompiledTests(unittest.TestCase):
    def setUp(self):
        files = {p: sha(p.encode()) for p in sorted(REQUIRED | {PRESET})}
        self.receipt = {'source_commit': 'a'*40, 'files': files}
        self.manifest = {'source_commit': 'a'*40, 'guard_dependency_count': len(files), 'guard_dependency_sha256': dict(files), 'guard_preset_sha256': files[PRESET], 'guard_arm_sha256': files['scripts/ui/InfantryGuardArmTextileReview.gd'], 'guard_preset_entry': '?unidad=g01&arte=cuerpo-completo', 'guard_studio_sha256': 'b'*64}
        self.payload = {}
        for path in [*files, ADAPTER]:
            gdc = 'res://' + str(Path(path).with_suffix('.gdc'))
            self.payload['res://' + path + '.remap'] = ('[remap]\n\npath="' + gdc + '"\n').encode()
            self.payload[gdc] = b'GDSC' + bytes(range(16))
    def verify(self):
        pack = pack_files(self.payload)
        self.manifest['bundle_sha256'] = sha(pack)
        return verify(pack, self.manifest, self.receipt)
    def test_valid(self):
        r = self.verify(); self.assertEqual(r['compiled_count'], 28); self.assertEqual(r['source_count'], 13)
    def test_missing_compiled(self):
        del self.payload['res://' + str(Path(PRESET).with_suffix('.gdc'))]
        with self.assertRaisesRegex(ValueError, 'missing compiled'): self.verify()
    def test_missing_adapter(self):
        del self.payload['res://' + ADAPTER + '.remap']
        with self.assertRaisesRegex(ValueError, 'missing compiled'): self.verify()
    def test_wrong_remap(self):
        self.payload['res://' + PRESET + '.remap'] = b'[remap]\n\npath="res://old.gdc"\n'
        with self.assertRaisesRegex(ValueError, 'wrong remap'): self.verify()
    def test_invalid_bytecode(self):
        self.payload['res://' + str(Path(PRESET).with_suffix('.gdc'))] = b'fake'*16
        with self.assertRaisesRegex(ValueError, 'GDScript header'): self.verify()
    def test_stale_plaintext(self):
        self.payload['res://' + PRESET] = b'old script'
        with self.assertRaisesRegex(ValueError, 'plaintext script'): self.verify()
    def test_missing_layer(self):
        del self.receipt['files'][sorted(REQUIRED)[0]]
        with self.assertRaisesRegex(ValueError, 'twelve-layer'): self.verify()
    def test_wrong_source(self):
        self.receipt['source_commit'] = 'c'*40
        with self.assertRaisesRegex(ValueError, 'source identity'): self.verify()
    def test_wrong_arm(self):
        self.manifest['guard_arm_sha256'] = '0'*64
        with self.assertRaisesRegex(ValueError, 'preset identity'): self.verify()
    def test_wrong_count(self):
        self.manifest['guard_dependency_count'] += 1
        with self.assertRaisesRegex(ValueError, 'closure identity'): self.verify()
    def test_wrong_entry(self):
        self.manifest['guard_preset_entry'] = '?unidad=g01'
        with self.assertRaisesRegex(ValueError, 'body entry'): self.verify()
    def test_invalid_digest(self):
        self.receipt['files'][PRESET] = 'oops'
        with self.assertRaisesRegex(ValueError, 'closure path or digest'): self.verify()
    def test_wrong_bundle(self):
        self.manifest['bundle_sha256'] = '0'*64
        with self.assertRaisesRegex(ValueError, 'package SHA mismatch'): verify(pack_files(self.payload),self.manifest,self.receipt)
    def test_payload_corruption(self):
        p = bytearray(pack_files(self.payload)); p[-1] ^= 1
        self.manifest['bundle_sha256'] = sha(p)
        with self.assertRaisesRegex(ValueError, 'MD5 mismatch'): verify(bytes(p),self.manifest,self.receipt)

    def integral(self):
        digest = sha(INTEGRAL.encode())
        self.receipt['files'][INTEGRAL] = digest
        self.manifest['guard_dependency_sha256'][INTEGRAL] = digest
        self.manifest['guard_dependency_count'] += 1
        self.manifest.update(guard_integral_entry=INTEGRAL_ENTRY, guard_integral_sha256=digest)
        gdc = 'res://' + str(Path(INTEGRAL).with_suffix('.gdc'))
        self.payload['res://' + INTEGRAL + '.remap'] = ('[remap]\n\npath="' + gdc + '"\n').encode()
        self.payload[gdc] = b'GDSC' + bytes(range(16))
    def test_integral(self):
        self.integral(); r = self.verify()
        self.assertTrue(r['integral']); self.assertEqual(r['compiled_count'], 30)
    def test_integral_missing_script(self):
        self.integral(); del self.payload['res://' + str(Path(INTEGRAL).with_suffix('.gdc'))]
        with self.assertRaisesRegex(ValueError, 'missing compiled'): self.verify()
    def test_integral_wrong_digest(self):
        self.integral(); self.manifest['guard_integral_sha256'] = '0'*64
        with self.assertRaisesRegex(ValueError, 'integral entry identity'): self.verify()
    def test_integral_no_route(self):
        self.integral(); del self.manifest['guard_integral_entry']
        with self.assertRaisesRegex(ValueError, 'integral entry identity'): self.verify()
    def test_integral_without_closure(self):
        self.manifest['guard_integral_entry'] = INTEGRAL_ENTRY
        with self.assertRaisesRegex(ValueError, 'integral capability without compiled closure'): self.verify()


if __name__ == '__main__': unittest.main()
