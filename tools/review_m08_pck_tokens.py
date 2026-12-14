"""Compare exact Godot 4.3 WebGL exports; never modify PCK bytes.

Godot issue https://github.com/godotengine/godot/issues/96854 documents the
four uninitialized bytes at decompressed GDSC header offsets 12..15.
Only those bytes are masked, for comparison only, in tokenizer version 100.
This is not source reconstruction, whole-game equivalence or runtime testing.
"""
import ctypes as c
import ctypes.util
import json
import struct
import sys
from pathlib import Path
from review_m08_isolated import archive, inventory, need, sha

MAX_SCRIPT = 16 * 1024 * 1024
ART = '406a575b7578c67d663230bacaa02e517ef2c33576e24faba0b88c59d0a41803'
HOST = 'CampUnifiedStudioAdapterV1'
STABLE = ('M08SurfaceDroneV1', 'M08StudioControlsV1', 'M08StudioFrameV1', 'M07StudioFrameV16')
SPECS = (
    ('634fbf92db61c487ddf03fe351842f009db7692f88a8bff3969f39bec16a5613', '1d1764596d2ae1c228fb87e9caf0cceaa8e5c4ae', '0f3f5e934f42473a74ca15318a11b39cf0c1a54a2f2f41b578af09f17aa6b769'),
    ('d366606d05f097b71c1270e77630cb95c88b826a042fd4f79fc20be3926fc1c0', 'c5f2e742b235210ac3ba2639ccec06016767b3f3', 'fa0bcd3165898e2820356da29d4638791abc0c7663ba8dad3267d265b4fa16f1'),
)


def zstd_library():
    name = ctypes.util.find_library('zstd')
    need(bool(name), 'libzstd unavailable')
    lib = c.CDLL(name)
    lib.ZSTD_decompress.argtypes = [c.c_void_p, c.c_size_t, c.c_void_p, c.c_size_t]
    lib.ZSTD_decompress.restype = c.c_size_t
    lib.ZSTD_isError.argtypes = [c.c_size_t]
    lib.ZSTD_isError.restype = c.c_uint
    return lib


def normalize(raw, lib):
    need(12 < len(raw) <= MAX_SCRIPT, 'GDSC size')
    magic, version, expanded = struct.unpack_from('<4sII', raw)
    need(magic == b'GDSC' and version == 100, 'unsupported GDSC version')
    if expanded:
        need(20 <= expanded <= MAX_SCRIPT, 'expanded GDSC bounds')
        dest = c.create_string_buffer(expanded)
        compressed = raw[12:]
        size = lib.ZSTD_decompress(dest, expanded, compressed, len(compressed))
        need(not lib.ZSTD_isError(size) and size == expanded, 'GDSC decompression')
        payload = dest.raw
    else:
        payload = raw[12:]
    need(len(payload) >= 20, 'GDSC payload bounds')
    return payload[:12] + b'\0'*4 + payload[16:]


def get_pack(path, spec):
    digest, commit, bundle = spec
    files = archive(path, digest)
    m = json.loads(files['studio-version.json'])
    need(m['source_commit'] == commit and m['bundle_sha256'] == bundle, 'manifest identity')
    need(m['m08_revision'] == 'V1.5' and m['m08_tactical_revision'] == 'V1.2' and m['m08_entry'] == '?unidad=m08', 'M08 revision')
    sources = m['m08_sources_sha256']
    need(set(sources) == {'scripts/ui/'+s+'.gd' for s in STABLE+(HOST,)}, 'M08 source inventory')
    need(sources['scripts/ui/M08SurfaceDroneV1.gd'] == ART, 'approved art identity')
    pack = files['index.pck']
    need(sha(pack) == bundle, 'PCK SHA256')
    entries = inventory(pack)
    return m, {name: pack[start:start+size] for name,(start,size,_) in entries.items()}


def self_test(lib):
    raw = b'GDSC'+struct.pack('<II',100,0)+bytes(range(48))
    base = normalize(raw,lib)
    changed = bytearray(raw)
    changed[24:28] = b'ABCD'
    need(normalize(changed,lib) == base, 'known padding must be ignored')
    for offset in (12,23,28,47,59):
        changed = bytearray(raw); changed[offset] ^= 1
        need(normalize(changed,lib) != base, 'non-padding byte masked')
    negatives = (b'', raw[:20], raw[:4]+struct.pack('<I',101)+raw[8:], raw[:8]+struct.pack('<I',MAX_SCRIPT+1)+raw[12:], raw[:8]+struct.pack('<I',100)+raw[12:])
    for bad in negatives:
        try:
            normalize(bad,lib)
        except ValueError:
            continue
        raise AssertionError('malformed GDSC accepted')
    return 11


def review(paths):
    lib = zstd_library()
    count = self_test(lib)
    (ma,a),(mb,b) = (get_pack(p,spec) for p,spec in zip(paths,SPECS))
    stable = {}
    for stem in STABLE+(HOST,):
        src = 'scripts/ui/'+stem+'.gd'
        key = 'res://'+src[:-3]+'.gdc'
        remap = 'res://'+src+'.remap'
        expected = ('[remap]\n\npath="'+key+'"\n').encode()
        need(a[remap] == b[remap] == expected, 'remap differs: '+stem)
        x,y = normalize(a[key],lib),normalize(b[key],lib)
        if stem != HOST:
            need(ma['m08_sources_sha256'][src] == mb['m08_sources_sha256'][src], 'source differs: '+stem)
            need(x == y, 'token buffer differs: '+stem)
        else:
            need(ma['m08_sources_sha256'][src] != mb['m08_sources_sha256'][src] and x != y, 'expected shared host composition difference absent')
        stable[stem] = {'raw_equal':a[key]==b[key], 'normalized_equal':x==y, 'baseline_token_sha256':sha(x), 'combined_token_sha256':sha(y)}
    common = a.keys() & b.keys()
    changed = [k for k in common if a[k] != b[k]]
    normalized = [k for k in changed if k.endswith('.gdc') and normalize(a[k],lib)==normalize(b[k],lib)]
    return {'scope':'two exact archived Godot 4.3 PCKs, not whole-game equivalence or execution', 'resources':[len(a),len(b)], 'added':len(b.keys()-a.keys()), 'removed':len(a.keys()-b.keys()), 'raw_equal':len(common)-len(changed), 'raw_changed':len(changed), 'token_padding_or_compression_only':len(normalized), 'other_changed':len(changed)-len(normalized), 'm08_modules':stable, 'fixture_checks':count}


if __name__ == '__main__':
    need(len(sys.argv)==3, 'usage: python review_m08_pck_tokens.py BASELINE_ZIP COMBINED_ZIP')
    print(json.dumps(review([Path(p) for p in sys.argv[1:]]),indent=2))
