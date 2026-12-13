#!/usr/bin/env python3
"""Offline, narrow RSA/SHA-256 APK v2/v3 evidence check for archived QA builds.
Not an Android platform verifier: rejects unsupported layouts and algorithms.
Does not certify v1, signer trust, rotation, installability or release signing.
"""
import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from cryptography.exceptions import InvalidSignature

V2, V3, PAD, RSA256 = 0x7109871A, 0xF05368C0, 0x42726577, 0x0103
CHUNK = 1024 * 1024
APK = "TARVOKA-playable-emulator-qa.apk"


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def lp(raw, at=0):
    need(at + 4 <= len(raw), "Truncated length")
    size = struct.unpack_from("<I", raw, at)[0]
    end = at + 4 + size
    need(end <= len(raw), "Truncated value")
    return raw[at + 4:end], end


def one(raw):
    value, end = lp(raw)
    need(end == len(raw), "Expected exactly one record")
    return value


def block(raw):
    e = raw.rfind(b"PK\x05\x06", max(0, len(raw) - 65557))
    need(e >= 0 and e + 22 <= len(raw), "Missing EOCD")
    disk, cd_disk, disk_n, n, cd_size, cd, comment = struct.unpack_from("<4H2IH", raw, e + 4)
    need(disk == cd_disk == 0 and disk_n == n and n != 65535 and e + 22 + comment == len(raw)
         and cd + cd_size == e and cd >= 32, "Unsupported ZIP layout")
    need(raw[cd - 16:cd] == b"APK Sig Block 42", "Missing APK signing block")
    size = struct.unpack_from("<Q", raw, cd - 24)[0]
    start = cd - size - 8
    need(size >= 24 and start >= 0 and struct.unpack_from("<Q", raw, start)[0] == size, "Signing block size mismatch")
    at, pairs = start + 8, {}
    while at < cd - 24:
        need(at + 12 <= cd - 24, "Truncated signing pair")
        length, key = struct.unpack_from("<QI", raw, at)
        end = at + 8 + length
        need(length >= 4 and end <= cd - 24 and key not in pairs, "Invalid or duplicate signing pair")
        pairs[key] = raw[at + 12:end]
        at = end
    need(at == cd - 24 and set(pairs) <= {V2, V3, PAD} and V2 in pairs and V3 in pairs, "Unsupported signing block inventory")
    if PAD in pairs:
        need(not any(pairs[PAD]), "Nonzero padding")
    tail = bytearray(raw[e:]); struct.pack_into("<I", tail, 16, start)
    return pairs, (memoryview(raw)[:start], memoryview(raw)[cd:e], tail)


def content_digest(parts):
    chunks = []
    for part in parts:
        for at in range(0, len(part), CHUNK):
            chunk = part[at:at + CHUNK]
            digest = hashlib.sha256(b"\xa5" + struct.pack("<I", len(chunk)))
            digest.update(chunk); chunks.append(digest.digest())
    return hashlib.sha256(b"\x5a" + struct.pack("<I", len(chunks)) + b"".join(chunks)).digest()


def algorithm(raw):
    record = one(raw)
    need(len(record) >= 4 and struct.unpack_from("<I", record)[0] == RSA256, "Unsupported signature algorithm")
    return one(record[4:])


def signer(value, scheme, digest):
    raw = one(one(value))
    signed, at = lp(raw)
    sdk = None
    if scheme == V3:
        need(at + 8 <= len(raw), "Missing outer SDK range")
        sdk = struct.unpack_from("<II", raw, at); at += 8
        need(24 <= sdk[0] <= sdk[1], "Unsupported SDK range")
    signatures, at = lp(raw, at); public, at = lp(raw, at)
    need(at == len(raw), "Trailing signer data")
    digests, at = lp(signed); certs, at = lp(signed, at)
    if sdk:
        need(at + 8 <= len(signed) and struct.unpack_from("<II", signed, at) == sdk, "SDK range mismatch")
        at += 8
    attrs, at = lp(signed, at)
    if scheme == V2:
        # The archived apksig output has a zero-length trailing field.
        need(signed[at:] in (b"", b"\0" * 4) and attrs == bytes.fromhex("080000000df0efbe03000000"), "Unsupported v2 attributes")
    else:
        need(at == len(signed) and not attrs, "Unsupported v3 attributes or rotation")
    der = one(certs); cert = x509.load_der_x509_certificate(der)
    key = cert.public_key()
    need(isinstance(key, rsa.RSAPublicKey) and key.key_size >= 2048, "Unsupported RSA key")
    need(key.public_bytes(serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo) == public, "Certificate/public key mismatch")
    try:
        key.verify(algorithm(signatures), signed, padding.PKCS1v15(), hashes.SHA256())
    except InvalidSignature as exc:
        raise ValueError("Invalid signer signature") from exc
    need(algorithm(digests) == digest, "APK content digest mismatch")
    return {"certificate_sha256": sha(der), "rsa_bits": key.key_size, "sdk_range": sdk}


def audit_apk(raw):
    pairs, parts = block(raw); digest = content_digest(parts)
    v2, v3 = (signer(pairs[s], s, digest) for s in (V2, V3))
    need(v2["certificate_sha256"] == v3["certificate_sha256"], "v2/v3 signer differs")
    return dict(apk_sha256=sha(raw), content_sha256=digest.hex(), v2=v2, v3=v3)


def audit_archive(path):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, "Invalid archive")
        raw = z.read(APK)
        need(z.read("apk.sha256").decode("ascii").split() == [sha(raw), APK], "Declared APK digest mismatch")
    return audit_apk(raw)


def main():
    p = argparse.ArgumentParser(description=__doc__); p.add_argument("archives", nargs="+", type=Path)
    args = p.parse_args()
    try:
        print(json.dumps([dict(archive=x.name, **audit_archive(x)) for x in args.archives], indent=2))
    except (ValueError, OSError, KeyError, struct.error, zipfile.BadZipFile) as exc:
        p.exit(1, "APK evidence verification failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
