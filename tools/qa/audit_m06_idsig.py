#!/usr/bin/env python3
"""Offline verification of the exact M06 QA APK's complete v4 signature.

Format: https://source.android.com/docs/security/features/apksigning/v4
Only the observed single-signer RSA/SHA-256, unsalted 4096-byte layout is
supported. No platform installation, trust, signing-key or release approval.
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile

from cryptography import x509
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from audit_qa_apk_signatures import APK, audit_apk, lp, need, sha

ARCHIVE = 'b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c'
SOURCE = '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131'
APK_HASH = '4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce'
IDSIG_HASH = '5041a4715062549fb7eda10461ac8458abedbeaa4bcb533afe0a4bc0ee7a4e45'
CERT = '5979c4d0d726d2a2964f1179082fb7f21dc1d083ecc145964b2ea14bf5ab6dd0'
BLOCK = 4096


def parse(raw):
    need(raw[:4] == struct.pack('<I', 2), 'Unsupported v4 version')
    hashing, pos = lp(raw, 4)
    signing, pos = lp(raw, pos)
    tree, pos = lp(raw, pos)
    need(pos == len(raw) and bool(tree), 'Expected complete v4 signature without trailing bytes')
    need(hashing[:5] == struct.pack('<IB', 1, 12), 'Unsupported v4 hash or block size')
    salt, pos = lp(hashing, 5)
    root, pos = lp(hashing, pos)
    need(not salt and len(root) == 32 and pos == len(hashing), 'Unsupported v4 salt or root')
    digest, pos = lp(signing)
    cert, pos = lp(signing, pos)
    extra, pos = lp(signing, pos)
    public, pos = lp(signing, pos)
    need(len(digest) == 32 and not extra, 'Unsupported digest or additional data')
    need(signing[pos:pos+4] == struct.pack('<I', 0x0103), 'Unsupported v4 signature algorithm')
    signature, end = lp(signing, pos+4)
    need(end == len(signing), 'Unsupported extra v4 signer data')
    signed_fields = hashing + signing[:len(digest)+len(cert)+len(extra)+12]
    return root, tree, digest, cert, public, signature, signed_fields


def merkle(raw):
    need(len(raw) > BLOCK, 'Unsupported single-block or empty APK')
    level, levels = raw, []
    while len(level) > BLOCK:
        hashes_at_level = b''.join(hashlib.sha256(level[i:i+BLOCK].ljust(BLOCK, b'\0')).digest()
                                   for i in range(0, len(level), BLOCK))
        level = hashes_at_level.ljust((len(hashes_at_level)+BLOCK-1)//BLOCK*BLOCK, b'\0')
        levels.append(level)
    return hashlib.sha256(level).digest(), b''.join(reversed(levels)), [len(x)//BLOCK for x in levels]


def verify(apk, idsig):
    root, tree, digest, cert_der, public, signature, fields = parse(idsig)
    cert = x509.load_der_x509_certificate(cert_der)
    key = cert.public_key()
    need(isinstance(key, rsa.RSAPublicKey) and key.key_size >= 2048, 'Unsupported v4 key')
    need(key.public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo) == public,
         'V4 certificate/public key mismatch')
    signed = struct.pack('<IQ', 12+len(fields), len(apk)) + fields
    try:
        key.verify(signature, signed, padding.PKCS1v15(), hashes.SHA256())
    except InvalidSignature as exc:
        raise ValueError('Invalid v4 signature') from exc
    calculated_root, calculated_tree, levels = merkle(apk)
    need(root == calculated_root, 'V4 Merkle root mismatch')
    need(tree == calculated_tree, 'V4 Merkle tree mismatch')
    embedded = audit_apk(apk)
    need(digest.hex() == embedded['content_sha256'], 'V4 embedded APK digest mismatch')
    need(sha(cert_der) == embedded['v2']['certificate_sha256'] == embedded['v3']['certificate_sha256'],
         'V4 embedded signer mismatch')
    need(embedded['v3']['sdk_range'][0] <= 36 <= embedded['v3']['sdk_range'][1], 'Unsupported API36 signature range')
    return {'status':'PASS', **embedded, 'idsig_sha256':sha(idsig), 'v4_certificate_sha256':sha(cert_der),
            'v4_root_sha256':root.hex(), 'merkle_bytes':len(tree), 'merkle_level_blocks_leaf_first':levels,
            'apk_bytes':len(apk), 'schemes_verified':[2,3,4], 'runtime_certified':False,
            'production_approved':False}


def audit(path):
    raw = Path(path).read_bytes()
    need(sha(raw) == ARCHIVE, 'Unexpected exact archive')
    import io
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid archive')
        need(z.read('source_commit.txt').decode().strip() == SOURCE, 'Wrong source commit')
        apk, idsig = z.read(APK), z.read(APK+'.idsig')
    need(sha(apk) == APK_HASH and sha(idsig) == IDSIG_HASH, 'Wrong APK or idsig bytes')
    result = verify(apk, idsig)
    need(result['v4_certificate_sha256'] == CERT, 'Wrong exact signer')
    return {'source':SOURCE, 'archive_sha256':ARCHIVE, **result}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    print(json.dumps(audit(p.parse_args().archive), indent=2))
