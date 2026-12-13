"""Offline package contract for the unpublished M07 V1.6 inspection preview.

Run against the exact assembled Studio source tree, not a different branch.
This checks source receipts and compiled resource presence/integrity, not
source-to-bytecode equivalence, rendered quality or a successful deployment.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import tarfile
from zipfile import ZipFile

PREFIX = 'scripts/ui/'
BASE = ('M07LandingShipV1', 'M07StudioControlsV1', 'CampUnifiedStudioAdapterV1')
FINISH = ('M07InspectionFinishV16', 'M07InspectionDamageV16',
          'M07InspectionMechanismsV16', 'M07InspectionSurfaceV16', 'M07StudioFrameV16')
SOURCES = tuple(PREFIX + stem + '.gd' for stem in BASE + FINISH)
MAX_PACK = 128 * 1024 * 1024
MAX_ARCHIVE = 256 * 1024 * 1024


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def unique_json(data):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'duplicate JSON key: ' + key)
            result[key] = value
        return result
    def reject_constant(value):
        raise ValueError('nonfinite JSON constant: ' + value)
    result = json.loads(data, object_pairs_hook=pairs, parse_constant=reject_constant)
    need(isinstance(result, dict), 'manifest must be a JSON object')
    return result


def identity(root):
    root = Path(root)
    files = {p: (root / p).read_bytes() for p in SOURCES}
    need(all(files.values()), 'empty source')
    for stem in ('M07InspectionFinishV16', 'M07StudioFrameV16'):
        need(('res://' + PREFIX + stem + '.gd').encode() in files[SOURCES[2]], 'preview host missing dependency: ' + stem)
    for stem in FINISH[1:4]:
        need(('res://' + PREFIX + stem + '.gd').encode() in files[SOURCES[3]], 'finish missing dependency: ' + stem)
    need(b'root.set_meta("m07_art_revision","1.5")' in files[SOURCES[0]], 'base revision changed; review contract')
    return {'m07_inspection_revision': 'V1.6', 'm07_inspection_status': 'EN REVISION',
            'm07_inspection_sources_sha256': {p: sha(data) for p, data in files.items()}}


def read_pages(path, expected_sha):
    path = Path(path)
    need(path.stat().st_size <= MAX_ARCHIVE, 'oversized ZIP')
    need(re.fullmatch('[a-f0-9]{64}', expected_sha) and sha(path.read_bytes()) == expected_sha, 'ZIP SHA mismatch')
    with ZipFile(path) as z:
        infos = [x for x in z.infolist() if not x.is_dir()]
        names = {x.filename for x in infos}
        need(len(infos) == len(names) and 'artifact.tar' in names and
             names <= {'artifact.tar', 'mobile-independent.json', 'studio-version.json', 'tar-sha256.txt'}, 'unexpected ZIP inventory')
        need(sum(x.file_size for x in infos) <= MAX_ARCHIVE, 'oversized ZIP contents')
        payload = z.read('artifact.tar')
        if 'tar-sha256.txt' in names:
            tokens = z.read('tar-sha256.txt').decode().split()
            need(tokens and tokens[0] == sha(payload), 'tar SHA mismatch')
        resources = {}
        seen = set()
        count = total = 0
        import io
        with tarfile.open(fileobj=io.BytesIO(payload), mode='r:*') as tar:
            for member in tar:
                count += 1
                total += member.size
                need(count <= 20000 and total <= MAX_ARCHIVE, 'oversized tar')
                name = member.name.removeprefix('./')
                # GNU tar may include a root directory entry; other names
                # must identify exactly one ordinary file or directory.
                if name in ('', '.') and member.isdir():
                    continue
                need(canonical_relative(name) and name not in seen and
                     (member.isfile() or member.isdir()), 'invalid/duplicate tar path: ' + member.name)
                seen.add(name)
                if name not in ('index.pck', 'studio-version.json'):
                    continue
                limit = MAX_PACK if name == 'index.pck' else 65536
                need(member.isfile() and name not in resources and 0 < member.size <= limit, 'invalid tar member: ' + name)
                resources[name] = tar.extractfile(member).read()
        need(set(resources) == {'index.pck', 'studio-version.json'}, 'missing PCK/manifest')
        if 'studio-version.json' in names:
            need(z.read('studio-version.json') == resources['studio-version.json'], 'outer/inner manifest mismatch')
        manifest = unique_json(resources['studio-version.json'])
        pack = resources['index.pck']
        need(manifest.get('bundle_sha256') == sha(pack), 'PCK SHA mismatch')
        return pack, manifest


def canonical_relative(path):
    return bool(path) and '\\' not in path and all(ord(c) >= 32 and ord(c) != 127 for c in path) and all(
        part not in ('', '.', '..') for part in path.split('/'))


def inventory(pack):
    need(100 <= len(pack) <= MAX_PACK, 'invalid PCK size')
    magic, version, major, minor, patch, flags, base = struct.unpack_from('<4sIIIIIQ', pack)
    need((magic, version, major, minor, patch, flags) == (b'GDPC', 2, 4, 3, 0, 0), 'unsupported PCK')
    count, = struct.unpack_from('<I', pack, 96)
    need(100 <= base <= len(pack) and 0 < count <= 20000, 'invalid PCK index bounds')
    pos = 100
    entries = {}
    checksums = {}
    for _ in range(count):
        need(pos + 4 <= base, 'truncated path length')
        length, = struct.unpack_from('<I', pack, pos)
        pos += 4
        need(0 < length <= 4096 and length % 4 == 0 and pos + length + 36 <= base, 'invalid path length')
        raw = pack[pos:pos + length]
        pos += length
        path = raw.rstrip(b'\0').decode('utf-8')
        need(path.startswith('res://') and canonical_relative(path[6:]) and path not in entries,
             'invalid/duplicate PCK path')
        offset, size, checksum, entry_flags = struct.unpack_from('<QQ16sI', pack, pos)
        pos += 36
        start = base + offset
        need(entry_flags == 0 and start <= len(pack) and size <= len(pack) - start, 'invalid PCK entry: ' + path)
        entries[path] = (start, size)
        checksums[path] = checksum
    need(pos <= base, 'index overlaps data')
    # The Godot export contract uses disjoint resource payloads. Validate
    # all ranges before hashing to prevent overlapping entries from
    # repeatedly scanning the same large byte ranges. Empty entries are OK.
    previous_end = base
    for start, size, path in sorted((start, size, path) for path, (start, size) in entries.items() if size):
        need(start >= previous_end, 'overlapping PCK entries: ' + path)
        previous_end = start + size
    view = memoryview(pack)
    for path, (start, size) in entries.items():
        need(hashlib.md5(view[start:start + size]).digest() == checksums[path], 'PCK MD5 mismatch: ' + path)
    return entries


def compiled_receipts(pack, entries, stems):
    receipts = {}
    for stem in stems:
        remap = 'res://' + PREFIX + stem + '.gd.remap'
        compiled = 'res://' + PREFIX + stem + '.gdc'
        for path in (remap, compiled):
            need(path in entries, 'missing compiled resource: ' + path)
            start, size = entries[path]
            data = pack[start:start + size]
            if path == remap:
                need(data == ('[remap]\n\npath="' + compiled + '"\n').encode(), 'wrong remap: ' + path)
            else:
                need(len(data) > 12 and data[:4] == b'GDSC', 'invalid GDScript header: ' + path)
            receipts[path] = {'bytes': size, 'sha256': sha(data)}
    return receipts


def verify_candidate(pack, manifest, expected, source_commit):
    need(re.fullmatch('[a-f0-9]{40}', source_commit) and manifest.get('source_commit') == source_commit, 'source commit mismatch')
    need(manifest.get('m07') == 'V1.5' and manifest.get('m07_status') == 'EN REVISION', 'base identity mismatch')
    need(manifest.get('m07_entry') == '?unidad=m07', 'entry mismatch')
    need(manifest.get('bundle_sha256') == sha(pack), 'PCK SHA mismatch')
    need(all(manifest.get(k) == v for k, v in expected.items()), 'inspection identity mismatch')
    sources = expected['m07_inspection_sources_sha256']
    need(set(sources) == set(SOURCES) and all(re.fullmatch('[a-f0-9]{64}', v) for v in sources.values()), 'source inventory mismatch')
    need(manifest.get('m07_source_sha256') == sources[SOURCES[0]] and manifest.get('m07_controls_sha256') == sources[SOURCES[1]], 'base source mismatch')
    entries = inventory(pack)
    return {'source_commit': source_commit, 'bundle_sha256': sha(pack), 'entry_count': len(entries),
            'inspection': expected, 'compiled': compiled_receipts(pack, entries, BASE + FINISH),
            'scope': 'offline resource integrity, not native rendering or publication approval'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest='mode', required=True)
    i = sub.add_parser('identity')
    i.add_argument('source_root', type=Path)
    for mode in ('inspect-legacy', 'verify'):
        q = sub.add_parser(mode)
        q.add_argument('archive', type=Path)
        q.add_argument('--sha256', required=True)
        if mode == 'verify':
            q.add_argument('--source-root', required=True, type=Path)
            q.add_argument('--source-commit', required=True)
    a = p.parse_args()
    if a.mode == 'identity':
        result = identity(a.source_root)
    else:
        pack, manifest = read_pages(a.archive, a.sha256)
        if a.mode == 'verify':
            result = verify_candidate(pack, manifest, identity(a.source_root), a.source_commit)
        else:
            entries = inventory(pack)
            result = {'entry_count': len(entries), 'base_revision': manifest.get('m07'),
                      'bundle_sha256': sha(pack), 'compiled_base': compiled_receipts(pack, entries, BASE),
                      'missing_finish': [s for s in FINISH if 'res://' + PREFIX + s + '.gdc' not in entries],
                      'candidate_verified': False, 'scope': 'legacy package inspection only'}
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == '__main__':
    main()
