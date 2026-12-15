#!/usr/bin/env python3
"""Tamper controls for the real archived APK and its detached signature."""
import argparse
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import audit_m06_idsig as audit


class IdsigTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with zipfile.ZipFile(cls.archive) as z:
            cls.apk = z.read(audit.APK)
            cls.idsig = z.read(audit.APK+'.idsig')
        hashing, cls.signing_length_at = audit.lp(cls.idsig, 4)
        signing, cls.tree_length_at = audit.lp(cls.idsig, cls.signing_length_at)
        cls.signing_at = cls.signing_length_at+4
        cls.tree_at = cls.tree_length_at+4
        pos = 0
        for _ in range(3):
            _, pos = audit.lp(signing, pos)
        cls.public_at = cls.signing_at+pos+4
        _, pos = audit.lp(signing, pos)
        cls.algorithm_at = cls.signing_at+pos
        cls.signature_at = cls.algorithm_at+8

    @staticmethod
    def flip(raw, at):
        changed = bytearray(raw)
        changed[at] ^= 1
        return bytes(changed)

    def test_exact_archive(self):
        r = audit.audit(self.archive)
        self.assertEqual(r['schemes_verified'], [2,3,4])
        self.assertEqual(r['merkle_level_blocks_leaf_first'], [72,1])
        self.assertEqual(r['merkle_bytes'], 299008)
        self.assertFalse(r['runtime_certified'])
        self.assertFalse(r['production_approved'])

    def test_wrong_archive(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'wrong.zip'
            path.write_bytes(b'not the archive')
            with self.assertRaisesRegex(ValueError, 'Unexpected exact archive'):
                audit.audit(path)

    def test_modified_apk_first_middle_last(self):
        for at in (100, len(self.apk)//2, len(self.apk)-1):
            with self.subTest(at=at), self.assertRaisesRegex(ValueError, 'V4 Merkle root mismatch'):
                audit.verify(self.flip(self.apk, at), self.idsig)

    def test_size_change(self):
        with self.assertRaisesRegex(ValueError, 'Invalid v4 signature'):
            audit.verify(self.apk+b'\0', self.idsig)

    def test_tree_top_leaf_and_padding(self):
        for at in (self.tree_at, self.tree_at+4096, len(self.idsig)-1):
            with self.subTest(at=at), self.assertRaisesRegex(ValueError, 'V4 Merkle tree mismatch'):
                audit.verify(self.apk, self.flip(self.idsig, at))

    def test_signed_root(self):
        with self.assertRaisesRegex(ValueError, 'Invalid v4 signature'):
            audit.verify(self.apk, self.flip(self.idsig, 8+13))

    def test_signed_digest(self):
        with self.assertRaisesRegex(ValueError, 'Invalid v4 signature'):
            audit.verify(self.apk, self.flip(self.idsig, self.signing_at+4))

    def test_signature_bytes(self):
        with self.assertRaisesRegex(ValueError, 'Invalid v4 signature'):
            audit.verify(self.apk, self.flip(self.idsig, self.signature_at))

    def test_public_key_binding(self):
        with self.assertRaisesRegex(ValueError, 'certificate/public key mismatch'):
            audit.verify(self.apk, self.flip(self.idsig, self.public_at))

    def test_unsupported_algorithm(self):
        with self.assertRaisesRegex(ValueError, 'Unsupported v4 signature algorithm'):
            audit.verify(self.apk, self.flip(self.idsig, self.algorithm_at))

    def test_unsupported_version_and_block(self):
        for at, msg in ((0,'Unsupported v4 version'), (12,'Unsupported v4 hash or block size')):
            with self.subTest(at=at), self.assertRaisesRegex(ValueError, msg):
                audit.verify(self.apk, self.flip(self.idsig, at))

    def test_truncated_and_trailing(self):
        for raw in (self.idsig[:-1], self.idsig+b'\0', self.idsig[:self.tree_length_at]+struct.pack('<I',0)):
            with self.subTest(size=len(raw)), self.assertRaises(ValueError):
                audit.verify(self.apk, raw)

    def test_embedded_linkage_guards(self):
        verified = audit.audit_apk(self.apk)
        with patch.object(audit, 'audit_apk', return_value={**verified, 'content_sha256':'0'*64}):
            with self.assertRaisesRegex(ValueError, 'V4 embedded APK digest mismatch'):
                audit.verify(self.apk, self.idsig)
        with patch.object(audit, 'audit_apk', return_value={**verified, 'v3':{**verified['v3'], 'certificate_sha256':'0'*64}}):
            with self.assertRaisesRegex(ValueError, 'V4 embedded signer mismatch'):
                audit.verify(self.apk, self.idsig)


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    IdsigTests.archive = p.parse_args().archive
    unittest.main(argv=[__file__], verbosity=2)
