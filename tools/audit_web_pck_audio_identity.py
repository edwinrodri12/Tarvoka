#!/usr/bin/env python3
"""Independent actual Web PCK audio identity audit; never modifies the package.
Strict Godot 4.3 unencrypted, uncompressed pack index as shipped by TARVOKA.
"""
import argparse
import hashlib
import json
import re
import struct
from pathlib import Path
from audit_native_audio_pcm import pcm_resource, require, sha
from audit_packaged_audio_loop_contract import LOOP_CUES

PREFIX = 'res://assets/generated/sfx_pcm_v32/'


def index(pack):
    end = pack.seek(0, 2)
    pack.seek(0)
    header = pack.read(100)
    require(len(header) == 100, 'truncated PCK header')
    magic, version, major, minor, patch, flags, base = struct.unpack_from('<4sIIIIIQ', header)
    count, = struct.unpack_from('<I', header, 96)
    require((magic, version, major, minor, patch, flags) == (b'GDPC', 2, 4, 3, 0, 0), 'unsupported PCK header')
    require(100 <= base <= end and 0 < count <= 100000, 'invalid PCK index bounds')
    rows = {}
    for _ in range(count):
        raw = pack.read(4)
        require(len(raw) == 4, 'truncated PCK path length')
        n, = struct.unpack('<I', raw)
        require(0 < n <= 4096 and n % 4 == 0 and pack.tell() + n + 36 <= base, 'invalid PCK entry bounds')
        name = pack.read(n).rstrip(b'\0').decode('utf-8')
        require(name.startswith('res://') and '\0' not in name and '\\' not in name and all(p not in ('', '.', '..') for p in name[6:].split('/')) and name not in rows, 'invalid or duplicate PCK path')
        off, size, md5, flags = struct.unpack('<QQ16sI', pack.read(36))
        require(flags == 0 and base + off <= end and size <= end - base - off, 'invalid PCK data bounds or flags')
        rows[name] = (base + off, size, md5)
    ranges = sorted((off, off + size) for off, size, _ in rows.values() if size)
    require(all(a[1] <= b[0] for a, b in zip(ranges, ranges[1:])), 'overlapping PCK data ranges')
    return rows


def member(pack, row):
    off, size, expected = row
    pack.seek(off)
    raw = pack.read(size)
    require(len(raw) == size and hashlib.md5(raw).digest() == expected, 'PCK member checksum differs')
    return raw


def audit(path, reference, receipt=None):
    with path.open('rb') as pack:
        rows = index(pack)
        require(PREFIX + 'manifest.json' in rows, 'missing packaged audio manifest')
        manifest = json.loads(member(pack, rows[PREFIX + 'manifest.json']))
        cues = manifest['cues']
        require(manifest['schema'] == reference['schema'] == 1 and reference['sample_rate'] == 22050, 'invalid PCM reference')
        require(all(re.fullmatch('[a-z0-9_]+', n) is not None for n in cues), 'invalid audio cue name')
        expected = {PREFIX + n + '.res' for n in cues}
        require({n for n in rows if n.startswith(PREFIX) and n.endswith('.res')} == expected, 'PCK audio inventory differs')
        identity_rows, resources, loops = {}, {}, set()
        for name, expected_row in sorted(cues.items()):
            raw = member(pack, rows[PREFIX + name + '.res'])
            data = pcm_resource(raw)
            require(all(data[k] == expected_row[k] for k in ('bytes', 'pcm_sha256', 'loop')), 'actual packaged PCM or loop differs: ' + name)
            identity_rows[name] = {k: data[k] for k in ('bytes', 'pcm_sha256')}
            resources['assets/generated/sfx_pcm_v32/' + name + '.res'] = {'bytes': len(raw), 'sha256': sha(raw)}
            if data['loop']:
                loops.add(name)
        identity = sha(json.dumps(identity_rows, sort_keys=True, separators=(',', ':')).encode())
        total = sum(row['bytes'] for row in identity_rows.values())
        require(identity == reference['identity_sha256'] and len(cues) == manifest['count'] == reference['count'] == 67 and total == manifest['pcm_bytes'] == reference['pcm_bytes'], 'pinned native PCM identity differs')
        require(loops == LOOP_CUES and len(loops) == manifest['loops'] == 18, 'individual PCK loop roles differ')
        if receipt is not None:
            require(receipt['schema'] == 1 and receipt['reference_comparison'] is True and receipt['pcm_identity_sha256'] == identity and receipt['count'] == len(cues) and receipt['loops'] == len(loops) and receipt['pcm_bytes'] == total and receipt['resources'] == resources, 'build receipt differs from actual PCK')
        # Check every indexed resource, not merely the sound subset.
        for row in rows.values():
            member(pack, row)
    return {'status': 'PASS_ACTUAL_WEB_PCK_PCM_IDENTITY', 'pck_sha256': sha(path.read_bytes()), 'indexed_resources': len(rows), 'all_internal_checksums_verified': True, 'count': len(cues), 'pcm_bytes': total, 'pcm_identity_sha256': identity, 'loop_cues': sorted(loops), 'build_receipt_verified': receipt is not None, 'runtime_audio_tested': False, 'physical_audio_tested': False}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--pck', type=Path, required=True)
    p.add_argument('--reference', type=Path, required=True)
    p.add_argument('--build-receipt', type=Path)
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args()
    result = audit(a.pck, json.loads(a.reference.read_text()), json.loads(a.build_receipt.read_text()) if a.build_receipt else None)
    a.output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(json.dumps(result, indent=2))
