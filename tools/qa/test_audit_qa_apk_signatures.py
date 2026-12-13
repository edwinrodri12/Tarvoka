"""Synthetic RSA fixtures; optionally replay actual archive files separately."""
import datetime
import io
import struct
import unittest
import zipfile

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.x509.oid import NameOID

import audit_qa_apk_signatures as qa


def lp(data):
    return struct.pack("<I", len(data)) + data


def record(key, data):
    return struct.pack("<QI", len(data) + 4, key) + data


class SignatureTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Synthetic QA")])
        now = datetime.datetime.now(datetime.timezone.utc)
        cls.cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
                    .public_key(cls.key.public_key()).serial_number(1)
                    .not_valid_before(now).not_valid_after(now + datetime.timedelta(days=1))
                    .sign(cls.key, hashes.SHA256()).public_bytes(serialization.Encoding.DER))
        cls.public = cls.key.public_key().public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo)

    def fixture(self, *, bad_sig=False, wrong_digest=False, wrong_key=False, wrong_sdk=False, extra=False, duplicate=False):
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as z:
            z.writestr("assets/game", b"payload123")
        raw = stream.getvalue(); e = raw.rfind(b"PK\x05\x06"); cd = struct.unpack_from("<I", raw, e + 16)[0]
        digest = qa.content_digest((raw[:cd], raw[cd:e], raw[e:]))
        if wrong_digest:
            digest = b"\x00" * 32
        alg = struct.pack("<I", qa.RSA256)
        sdk = struct.pack("<II", 24, 2147483647)
        def scheme(v3):
            signed = lp(lp(alg + lp(digest))) + lp(lp(self.cert))
            if v3:
                signed += sdk + lp(b"")
            else:
                signed += lp(bytes.fromhex("080000000df0efbe03000000")) + b"\0" * 4
            sig = self.key.sign(signed, padding.PKCS1v15(), hashes.SHA256())
            if bad_sig and v3:
                sig = bytes([sig[0] ^ 1]) + sig[1:]
            outer = struct.pack("<II", 25, 2147483647) if wrong_sdk and v3 else sdk
            return lp(lp(lp(signed) + (outer if v3 else b"") + lp(lp(alg + lp(sig))) + lp(b"wrong" if wrong_key else self.public)))
        pairs = record(qa.V2, scheme(False)) + record(qa.V3, scheme(True))
        if extra:
            pairs += record(99, b"unknown")
        if duplicate:
            pairs += record(qa.V2, scheme(False))
        size = struct.pack("<Q", len(pairs) + 24)
        block = size + pairs + size + b"APK Sig Block 42"
        tail = bytearray(raw[e:]); struct.pack_into("<I", tail, 16, cd + len(block))
        return raw[:cd] + block + raw[cd:e] + tail

    def test_success(self):
        row = qa.audit_apk(self.fixture())
        self.assertEqual(row["v2"]["certificate_sha256"], qa.sha(self.cert))
        self.assertEqual(row["v3"]["sdk_range"], (24, 2147483647))

    def test_mutated_payload(self):
        with self.assertRaisesRegex(ValueError, "content digest mismatch"):
            qa.audit_apk(self.fixture().replace(b"payload123", b"payload124"))

    def test_negative_cases(self):
        for flag, error in (("bad_sig", "Invalid signer signature"), ("wrong_digest", "content digest mismatch"),
                            ("wrong_key", "public key mismatch"), ("wrong_sdk", "SDK range mismatch"),
                            ("extra", "inventory"), ("duplicate", "duplicate signing pair")):
            with self.subTest(flag=flag), self.assertRaisesRegex(ValueError, error):
                qa.audit_apk(self.fixture(**{flag: True}))

    def test_truncated(self):
        with self.assertRaisesRegex(ValueError, "EOCD"):
            qa.audit_apk(self.fixture()[:-22])

    def test_chunk_boundaries(self):
        import hashlib
        payload = b"a" * (qa.CHUNK + 1)
        chunks = [payload[:-1], payload[-1:], b"b"]
        expected = hashlib.sha256(b"\x5a\x03\0\0\0" + b"".join(hashlib.sha256(b"\xa5" + struct.pack("<I", len(c)) + c).digest() for c in chunks)).digest()
        self.assertEqual(qa.content_digest([payload, b"b"]), expected)


if __name__ == "__main__":
    unittest.main()
