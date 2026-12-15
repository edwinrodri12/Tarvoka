#!/usr/bin/env python3
"""Exercise compiled manifest verifier against a real QA APK and mutations."""
import argparse
import struct
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch
import audit_api36_manifest as audit


def attribute_offsets(data, resource_id):
    """Find typed attributes via the actual Android resource map."""
    at, indices = 8, []
    while at < len(data):
        kind, header, size = struct.unpack_from('<HHI', data, at)
        if kind == 0x180:
            indices = [i for i, (value,) in enumerate(struct.iter_unpack('<I', data[at+header:at+size])) if value == resource_id]
        elif kind == 0x102:
            start, width, count = struct.unpack_from('<HHH', data, at+24)
            for i in range(count):
                pos = at+16+start+i*width
                if struct.unpack_from('<I', data, pos+4)[0] in indices:
                    yield pos
        at += size


class ManifestTests(unittest.TestCase):
    def test_actual_manifest(self):
        report = audit.audit(self.raw)
        self.assertEqual(report['target_sdk'], 36)
        self.assertEqual(report['permissions'], 0)
        self.assertFalse(report['production_approved'])
        self.assertFalse(report['runtime_certified'])

    def mutate_value(self, resource, old, new):
        offsets = [p for p in attribute_offsets(self.raw, resource) if struct.unpack_from('<I', self.raw, p+16)[0] == old]
        self.assertEqual(len(offsets), 1)
        data = bytearray(self.raw)
        struct.pack_into('<I', data, offsets[0]+16, new)
        return data

    def test_wrong_target(self):
        with self.assertRaisesRegex(ValueError, 'Wrong target SDK'):
            audit.audit(self.mutate_value(0x01010270, 36, 35))

    def test_wrong_debug_flag(self):
        offsets = list(attribute_offsets(self.raw, 0x0101000f))
        self.assertEqual(len(offsets), 1)
        data = bytearray(self.raw)
        struct.pack_into('<I', data, offsets[0]+16, 0)
        with self.assertRaisesRegex(ValueError, 'Not disposable debug'):
            audit.audit(data)

    def replace_string(self, original, replacement):
        self.assertEqual(len(original), len(replacement))
        for encoding in ('utf-8', 'utf-16le'):
            old, new = (original+'\0').encode(encoding), (replacement+'\0').encode(encoding)
            if old in self.raw:
                self.assertEqual(self.raw.count(old), 1)
                return self.raw.replace(old, new)
        self.fail('String missing from real manifest')

    def test_wrong_package(self):
        with self.assertRaisesRegex(ValueError, 'Wrong QA package'):
            audit.audit(self.replace_string(audit.PACKAGE, audit.PACKAGE[:-1]+'b'))

    def test_wrong_plugin_class(self):
        with self.assertRaisesRegex(ValueError, 'Wrong plugin registration'):
            audit.audit(self.replace_string(audit.CLASS, audit.CLASS[:-1]+'x'))

    def test_missing_plugin_name(self):
        with self.assertRaisesRegex(ValueError, 'Wrong plugin registration'):
            audit.audit(self.replace_string(audit.PLUGIN, audit.PLUGIN[:-1]+'x'))

    def test_invalid_chunk_and_truncation(self):
        data = bytearray(self.raw)
        struct.pack_into('<I', data, 12, 0)
        for corrupted in (data, self.raw[:-1]):
            with self.assertRaises(ValueError):
                audit.audit(corrupted)

    def test_permission_and_duplicate_registration_policy(self):
        nodes = audit.parse(self.raw)
        app_path = ((None, 'manifest'), (None, 'application'))
        plugin = next(node for node in nodes if node[0] == app_path and node[2].get((audit.ANDROID, 'name')) == audit.PLUGIN)
        for extra, reason in [(((None, 'manifest'),), 'Unexpected permission'), (plugin, 'Wrong plugin registration')]:
            if reason == 'Unexpected permission':
                extra = (extra, (None, 'uses-permission'), {(audit.ANDROID, 'name'): 'android.permission.INTERNET'})
            with patch.object(audit, 'parse', return_value=nodes+[extra]):
                with self.assertRaisesRegex(ValueError, reason):
                    audit.audit(self.raw)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk', type=Path)
    args = p.parse_args()
    with zipfile.ZipFile(args.apk) as z:
        ManifestTests.raw = z.read('AndroidManifest.xml')
    unittest.main(argv=[__file__], verbosity=2)
