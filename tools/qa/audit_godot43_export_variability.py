#!/usr/bin/env python3
"""Classify the exact two archived Godot 4.3 ARM64 exports.
Not general bytecode equivalence, reproducible-build or runtime certification.
The only ignored fields are specific to the pinned 4.3 binary formats.
No APK is rewritten. Requires libzstd and the existing QA signature auditor.
"""
import argparse
import ctypes
import ctypes.util
import hashlib
import io
import json
import re
import struct
import zipfile
from pathlib import Path

from audit_qa_apk_signatures import audit_apk

PINS = (
    '61948a7cc3651b7aeb68401a7052e9a579ad4102f083312bf79d3ab707c79929',
    '866386f3ec2a9a0653a302e6c68e69eac75fe45ca22e24a366af02a23e24eaed',
)
CERTS = (
    'ba1235b9f71e9b11ecba832e695d89c8756478940706913c4831b1413e652bf9',
    '04511dc9f29be4b240a6507ad1b542332879ae0cded696b51901b2e35400a7b9',
)
SIGNATURES = {'META-INF/MANIFEST.MF', 'META-INF/ANDROIDD.SF', 'META-INF/ANDROIDD.RSA'}
UID_CACHE = 'assets/.godot/uid_cache.bin'
MAX_ENTRY = 64 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def gdc(raw):
    need(len(raw) >= 12 and raw[:8] == b'GDSC\x64\0\0\0', 'Unexpected tokenizer version')
    size = struct.unpack_from('<I', raw, 8)[0]
    need(size <= MAX_ENTRY and len(raw) <= MAX_ENTRY, 'Tokenizer size limit')
    if size:
        lib = ctypes.util.find_library('zstd')
        need(bool(lib), 'libzstd is required')
        z = ctypes.CDLL(lib)
        z.ZSTD_findFrameCompressedSize.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
        z.ZSTD_findFrameCompressedSize.restype = ctypes.c_size_t
        z.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
        z.ZSTD_decompress.restype = ctypes.c_size_t
        data = raw[12:]
        need(z.ZSTD_findFrameCompressedSize(data, len(data)) == len(data), 'Invalid Zstd frame extent')
        out = ctypes.create_string_buffer(size)
        need(z.ZSTD_decompress(out, size, data, len(data)) == size, 'Tokenizer decompression failed')
        data = out.raw
    else:
        data = raw[12:]
    need(len(data) >= 20, 'Truncated tokenizer contents')
    # Godot 4.3 tokenizer writes/reads uint32 counts at offsets 0,4,8,16,
    # never offset 12. Compare all other bytes, including tokens/constants.
    return data[:12] + b'\0'*4 + data[16:], data[12:16]


class Reader:
    def __init__(self, raw, at=0):
        self.raw, self.at = raw, at

    def take(self, count):
        need(type(count) is int and 0 <= count <= len(self.raw)-self.at, 'Truncated resource table')
        start = self.at
        self.at += count
        return self.raw[start:self.at]

    def u32(self):
        return struct.unpack('<I', self.take(4))[0]

    def u64(self):
        return struct.unpack('<Q', self.take(8))[0]

    def string(self):
        n = self.u32()
        need(0 < n <= 4096, 'Unexpected resource string length')
        raw = self.take(n)
        need(raw.endswith(b'\0') and b'\0' not in raw[:-1], 'Invalid resource string')
        return raw[:-1].decode('utf-8')


def scene(raw):
    # Restrict to the observed Godot 4.3 RSRC format 6, single PackedScene
    # internal resource and one external script with no UID indirection.
    need(raw[:24] == b'RSRC'+struct.pack('<5I',0,0,4,3,6) and raw[-4:] == b'RSRC', 'Unsupported scene header')
    r = Reader(raw, 24)
    need(r.string() == 'PackedScene' and r.u64() == 0 and r.u32() == 3 and r.u64() == 2**64-1, 'Unexpected PackedScene flags')
    need(r.take(44) == b'\0'*44, 'Unexpected scene reserved fields')
    count = r.u32()
    need(0 < count <= 10000, 'Unexpected string table count')
    for _ in range(count):
        r.string()
    need(r.u32() == 1 and r.string() == 'Script', 'Unexpected external scene resources')
    script = r.string()
    need(script.startswith('res://scripts/') and script.endswith('.gd') and r.u64() == 2**64-1, 'Unexpected scene script reference')
    need(r.u32() == 1, 'Expected sole internal scene resource')
    start = r.at+4
    local = r.string()
    need(re.fullmatch(r'local://PackedScene_[a-z0-9]{5}', local) is not None, 'Unexpected local scene identity')
    suffix = start+len('local://PackedScene_')
    offset = r.u64()
    need(offset == r.at and r.string() == 'PackedScene', 'Unexpected internal resource offset/type')
    return raw[:suffix]+b'00000'+raw[suffix+5:], script, local


def uid_text(uid):
    need(type(uid) is int and 0 < uid < 2**63, 'Invalid resource UID')
    alphabet = 'abcdefghijklmnopqrstuvwxy012345678'
    out = ''
    while uid:
        uid, digit = divmod(uid, len(alphabet))
        out = alphabet[digit]+out
    return 'uid://'+out


def uid_cache(raw):
    r = Reader(raw)
    count = r.u32()
    need(0 < count <= 10000, 'Unexpected UID cache count')
    rows = {}
    used = set()
    for _ in range(count):
        uid, n = r.u64(), r.u32()
        need(0 < n <= 4096, 'Invalid UID path length')
        path = r.take(n).decode('utf-8')
        name = uid_text(uid)
        need(path.startswith('res://assets/') and path not in rows and name not in used, 'Ambiguous UID cache')
        rows[path] = name
        used.add(name)
    need(r.at == len(raw), 'Trailing UID cache bytes')
    return rows


def imported(raw):
    # Only the single UID field may vary; verify the imported texture target.
    uid = re.findall(rb'^uid="(uid://[a-y0-8]+)"$', raw, re.M)
    path = re.findall(rb'^path="(res://\.godot/imported/[^"\r\n]+\.ctex)"$', raw, re.M)
    need(len(uid) == len(path) == 1 and raw.startswith(b'[remap]\n') and b'type="CompressedTexture2D"' in raw, 'Unexpected texture import metadata')
    return raw.replace(b'uid="'+uid[0]+b'"', b'uid="<normalized>"', 1), uid[0].decode(), path[0].decode()


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid APK ZIP')
    need(all(n and not n.startswith('/') and '\\' not in n and '\0' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe APK path')
    need({n for n in names if n.startswith('META-INF/')} == SIGNATURES, 'Unexpected signature metadata')
    need(all(0 <= x.file_size <= MAX_ENTRY for x in z.infolist()), 'APK entry size limit')
    return set(names)


def compare(a, b):
    names = inventory(a)
    need(names == inventory(b), 'APK entry inventory differs')
    caches = [uid_cache(z.read(UID_CACHE)) for z in (a,b)]
    need(caches[0].keys() == caches[1].keys(), 'UID cache path inventory differs')
    used = set()
    rows = []
    same = 0
    for name in sorted(names):
        x,y = a.read(name),b.read(name)
        if name in SIGNATURES:
            category = 'signature_metadata'
        elif name == UID_CACHE:
            category = 'uid_cache' if x != y else 'identical'
        elif name.endswith('.import'):
            l,uid1,target1 = imported(x)
            r,uid2,target2 = imported(y)
            path = 'res://'+name.removeprefix('assets/').removesuffix('.import')
            need(name.startswith('assets/') and path in caches[0] and uid1 == caches[0][path] and uid2 == caches[1][path], 'Import UID/cache mismatch: '+name)
            need(l == r and target1 == target2 and 'assets/'+target1.removeprefix('res://') in names, 'Texture import mapping changed: '+name)
            used.add(path)
            category = 'texture_uid' if x != y else 'identical'
        elif x == y:
            same += 1
            continue
        elif name.endswith('.gdc'):
            l,word1 = gdc(x)
            r,word2 = gdc(y)
            need(l == r and word1 != word2, 'Unexpected tokenizer content change: '+name)
            category = 'tokenizer_unused_word'
        elif name.endswith('.scn'):
            l,script1,local1 = scene(x)
            r,script2,local2 = scene(y)
            need(l == r and script1 == script2 and local1 != local2 and 'assets/'+script1.removeprefix('res://')+'.remap' in names, 'Unexpected scene content change: '+name)
            category = 'sole_internal_scene_name'
        else:
            raise ValueError('Unclassified changed entry: '+name)
        if x == y:
            same += 1
            continue
        rows.append(dict(name=name, category=category, old_sha256=sha(x), new_sha256=sha(y)))
    need(used == set(caches[0]), 'Unaccounted UID cache path')
    categories = {}
    for row in rows:
        categories[row['category']] = categories.get(row['category'],0)+1
    return dict(entries=len(names), identical_entries=same, changed_entries=len(rows), categories=categories, changed=rows)


def audit(first, second):
    raw = [Path(p).read_bytes() for p in (first,second)]
    need(tuple(map(sha,raw)) == PINS, 'Unexpected historical APK pins')
    signatures = [audit_apk(data) for data in raw]
    need(tuple(s['v2']['certificate_sha256'] for s in signatures) == CERTS, 'Unexpected historical signer')
    with zipfile.ZipFile(io.BytesIO(raw[0])) as a, zipfile.ZipFile(io.BytesIO(raw[1])) as b:
        row = compare(a,b)
    row.update(schema=1,status='PASS',apk_sha256=PINS,signatures=signatures,
               scope='Exact archived pair; classified differences only, no runtime or general equivalence proof')
    return row


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('first',type=Path)
    p.add_argument('second',type=Path)
    a = p.parse_args()
    try:
        print(json.dumps(audit(a.first,a.second),indent=2))
    except (OSError,ValueError,KeyError,struct.error,zipfile.BadZipFile) as exc:
        p.exit(1,'Export comparison failed: '+str(exc)+'\n')


if __name__ == '__main__':
    main()
