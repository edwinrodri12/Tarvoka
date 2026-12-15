#!/usr/bin/env python3
"""Independently replay the exact December 15 ARM64 bridge evidence offline.
Static binary/asset provenance only; never authorizes release or device runtime.
"""
import argparse
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path

EVIDENCE_SHA = '317fc6b04d38480044a20bbf72c9be9e81b99a536782086d4fd71e78022bcb3d'
PACKAGE_SHA = 'b8f501ddd30091c38fff1a5a3564cc34683b378463d81c6a5559ed83c2092d64'
SOURCE = 'c0c0811cc5f4b7cab3e60a9affaf8a56aac35f51'
TREE = '36c6d2fc1b691fa4116bb25c56aa0e14b6b6c7d8'
PAGE = 16384
LIBS = {'lib/arm64-v8a/libc++_shared.so', 'lib/arm64-v8a/libgodot_android.so'}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def archive(data, label):
    z = zipfile.ZipFile(io.BytesIO(data))
    names = z.namelist()
    require(len(names) == len(set(names)), label + ': duplicate entries')
    require(z.testzip() is None, label + ': CRC failure')
    return z


def receipt(z, path):
    r = json.loads(z.read(path))
    require(r['status'] == 'PASS', path + ': nonpassing receipt')
    return r


def aligned_segments(data):
    require(data[:6] == b'\x7fELF\x02\x01', 'not little-endian ELF64')
    require(struct.unpack_from('<H', data, 18)[0] == 183, 'not AArch64')
    off = struct.unpack_from('<Q', data, 32)[0]
    size, count = struct.unpack_from('<HH', data, 54)
    require(size == 56 and count > 0 and off + size * count <= len(data), 'bad ELF program table')
    rows = []
    for i in range(count):
        typ, flags, pos, va, pa, fs, ms, align = struct.unpack_from('<IIQQQQQQ', data, off + i * size)
        if typ == 1:
            require(align >= PAGE and align & (align - 1) == 0 and pos % align == va % align and fs <= ms and pos + fs <= len(data), 'unaligned or invalid PT_LOAD')
            rows.append(dict(index=i, offset=pos, vaddr=va, file_size=fs, memory_size=ms, alignment=align, aligned=True))
    require(bool(rows), 'missing PT_LOAD')
    return rows


def audit(evidence, packages):
    require(sha(evidence) == EVIDENCE_SHA and sha(packages) == PACKAGE_SHA, 'wrong immutable artifact')
    e, p = archive(evidence, 'evidence'), archive(packages, 'packages')
    require(e.read('source-commit.txt').decode().strip() == SOURCE and e.read('game-tree.txt').decode().strip() == TREE, 'source identity')
    aab = p.read('TARVOKA-api36-release-qa.aab')
    apk = p.read('universal.apk')
    a, k, splits = archive(aab, 'AAB'), archive(apk, 'APK'), archive(p.read('TARVOKA-api36-universal-qa.apks'), 'APKS')
    require(set(splits.namelist()) == {'toc.pb', 'universal.apk'} and splits.read('universal.apk') == apk, 'APKS/APK identity')
    sign = receipt(e, 'aab-signature-receipt.json')
    alignment = receipt(e, 'universal-alignment.json')
    assets = receipt(e, 'universal-asset-receipt.json')
    dex = receipt(e, 'dex-delivery-receipt.json')
    require(sign['aab_sha256'] == sha(aab) and alignment['apk_sha256'] == assets['apk_sha256'] == sha(apk), 'package hash mismatch')
    require(sha(e.read('bundle-cert.der')) == sign['upload_certificate_sha256'], 'certificate receipt mismatch')
    require(alignment['page_size'] == PAGE and set(alignment['libraries']) == LIBS, 'library roster')
    require({n for n in k.namelist() if n.startswith('lib/') and n.endswith('.so')} == LIBS, 'unexpected APK libraries')
    native = json.loads(e.read('verified-native-inputs.json'))
    segments = 0
    for n in sorted(LIBS):
        raw = k.read(n)
        require(raw == a.read('base/' + n) and sha(raw) == native[n.rsplit('/', 1)[1]], 'native input mismatch: ' + n)
        row = alignment['libraries'][n]
        loads = aligned_segments(raw)
        require(loads == row['segments'], 'ELF receipt mismatch: ' + n)
        info = k.getinfo(n)
        require(apk[info.header_offset:info.header_offset+4] == b'PK\x03\x04', 'bad local ZIP header')
        name_len, extra_len = struct.unpack_from('<HH', apk, info.header_offset + 26)
        data_offset = info.header_offset + 30 + name_len + extra_len
        require(info.compress_type == zipfile.ZIP_STORED and data_offset % PAGE == 0 and data_offset == row['zip_data_offset'], 'APK direct-map alignment')
        segments += len(loads)
    require(set(dex['dex']) == {n for n in k.namelist() if n.endswith('.dex')}, 'DEX roster')
    for n, row in dex['dex'].items():
        raw = k.read(n)
        require(raw == a.read('base/dex/' + n) and sha(raw) == row['sha256'] and len(raw) == row['bytes'], 'DEX mismatch: ' + n)
    require(len(assets['asset_sha256']) == assets['asset_entries'] == 1314 and len(assets['generated_profile_sha256']) == assets['generated_profile_entries'] == 2, 'asset inventory')
    expected = assets['asset_sha256'] | assets['generated_profile_sha256']
    require(set(expected) == {n for n in k.namelist() if n.startswith('assets/') and not n.endswith('/')}, 'APK asset roster mismatch')
    for n, digest in expected.items():
        raw = k.read(n)
        require(sha(raw) == digest, 'asset hash mismatch: ' + n)
        if n in assets['asset_sha256']:
            require(raw == a.read('installTime/' + n), 'AAB/APK asset mismatch: ' + n)
    require({n.removeprefix('installTime/') for n in a.namelist() if n.startswith('installTime/assets/') and not n.endswith('/')} == set(assets['asset_sha256']), 'AAB game asset roster mismatch')
    return dict(status='PASS', source=SOURCE, tree=TREE, apk_sha256=sha(apk), aab_sha256=sha(aab), libraries=len(LIBS), load_segments=segments, dex=len(dex['dex']), game_assets=1314, generated_profiles=2, runtime_certified=False, production_approved=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('evidence', type=Path)
    parser.add_argument('packages', type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.evidence.read_bytes(), args.packages.read_bytes()), sort_keys=True))
