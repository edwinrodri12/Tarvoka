#!/usr/bin/env python3
"""Narrow independent APK v2/v3 verification for RSA chunked + verity SHA256.
This is not a platform verifier or production certificate trust decision.
"""
import hashlib
import struct
from cryptography import x509
from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from audit_qa_apk_signatures import V2,V3,RSA256,block,content_digest,lp,one,need,sha

VERITY_RSA256 = 0x0421
PAGE = 4096
ALGORITHMS = {RSA256,VERITY_RSA256}


def verity_digest(parts):
    """Salted APK verity Merkle root plus little-endian unsigned source size."""
    size = sum(len(x) for x in parts)
    need(0 < size <= 512*1024**2,'Unsupported verity source size')
    data = b''.join(parts)
    salt = bytes(8)
    while True:
        level = b''.join(hashlib.sha256(salt+data[i:i+PAGE].ljust(PAGE,b'\0')).digest()
                         for i in range(0,len(data),PAGE))
        level += bytes((-len(level)) % PAGE)
        if len(level) == PAGE:
            return hashlib.sha256(salt+level).digest()+struct.pack('<Q',size)
        data = level


def records(raw):
    result = {}; at = 0
    while at < len(raw):
        item,at = lp(raw,at)
        need(len(item) >= 4,'Truncated algorithm identifier')
        key = struct.unpack_from('<I',item)[0]
        need(key in ALGORITHMS and key not in result,'Unexpected or duplicate algorithm')
        result[key] = one(item[4:])
    need(set(result) == ALGORITHMS,'Missing chunked or verity record')
    return result


def signer(value,scheme,digests_expected):
    raw = one(one(value))
    signed,at = lp(raw); sdk = None
    if scheme == V3:
        need(at+8 <= len(raw),'Missing SDK range')
        sdk = struct.unpack_from('<II',raw,at); at += 8
        need(24 <= sdk[0] <= sdk[1],'Invalid SDK range')
    signatures,at = lp(raw,at); public,at = lp(raw,at)
    need(at == len(raw),'Trailing signer data')
    digests,at = lp(signed); certs,at = lp(signed,at)
    if sdk is not None:
        need(at+8 <= len(signed) and struct.unpack_from('<II',signed,at) == sdk,'SDK range mismatch')
        at += 8
    attrs,at = lp(signed,at)
    if scheme == V2:
        need(signed[at:] in (b'',bytes(4)) and attrs == bytes.fromhex('080000000df0efbe03000000'),'Unsupported v2 attributes')
    else:
        need(at == len(signed) and not attrs,'Unsupported v3 attributes')
    der = one(certs); cert = x509.load_der_x509_certificate(der); key = cert.public_key()
    need(isinstance(key,rsa.RSAPublicKey) and key.key_size >= 2048,'Unsupported signing key')
    need(key.public_bytes(serialization.Encoding.DER,serialization.PublicFormat.SubjectPublicKeyInfo) == public,'Public key mismatch')
    sigs,claimed = records(signatures),records(digests)
    need(list(sigs) == list(claimed),'Signature/digest algorithm order mismatch')
    for alg in sigs:
        try:
            key.verify(sigs[alg],signed,padding.PKCS1v15(),hashes.SHA256())
        except InvalidSignature as exc:
            raise ValueError('Invalid RSA signature') from exc
        need(claimed[alg] == digests_expected[alg],'APK content digest mismatch: '+hex(alg))
    return dict(certificate_sha256=sha(der),rsa_bits=key.key_size,sdk_range=sdk,
                algorithms=[hex(a) for a in sigs])


def audit_apk_verity(raw):
    pairs,parts = block(raw)
    signed_size = sum(len(p) for p in parts)
    need(len(parts[0]) % PAGE == 0 and (len(raw)-signed_size) % PAGE == 0,'Invalid verity signing block alignment')
    digests = {RSA256:content_digest(parts),VERITY_RSA256:verity_digest(parts)}
    v2,v3 = (signer(pairs[s],s,digests) for s in (V2,V3))
    need(v2['certificate_sha256'] == v3['certificate_sha256'],'v2/v3 certificate mismatch')
    return dict(apk_sha256=sha(raw),content_sha256=digests[RSA256].hex(),verity_sha256=digests[VERITY_RSA256][:32].hex(),verity_source_bytes=signed_size,v2=v2,v3=v3)
