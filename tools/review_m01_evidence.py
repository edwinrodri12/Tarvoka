"""Verify TARVOKA M01 native evidence ZIPs and strict resource parity.

Uses only the Python standard library. A passing result verifies archive,
manifest, view dimensions and resource counts; not artistic approval or FPS.
"""
import argparse
import hashlib
import json
import struct
import zipfile
from pathlib import Path, PurePosixPath

HISTORICAL = {f'patrol_{i}.png' for i in range(16)} | {f'patrol_sink_{i}.png' for i in range(4)}
ROOF = {f'patrol_v18_roof_lod{lod}.png' for lod in (8, 13)}
DAMAGE = {f'patrol_v19_damage_D{stage}.png' for stage in (0, 2, 3)}
VIEWS = {'1.7': HISTORICAL, '1.8': HISTORICAL | ROOF, '1.9': HISTORICAL | ROOF | DAMAGE}
WORKLOAD = ('workload.json', 'workload_lod6.json')
FIELDS = {'faction', 'lod', 'damage', 'allocated_meshes', 'visible_meshes', 'visible_triangles'}


def need(condition, message):
    if not condition:
        raise ValueError(message)


def png_size(data):
    need(len(data) >= 33 and data[:8] == b'\x89PNG\r\n\x1a\n' and data[8:16] == b'\x00\x00\x00\rIHDR', 'invalid PNG header')
    return struct.unpack('>II', data[16:24])


def archive(path, revision, expected_sha=None):
    path = Path(path)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    need(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'archive SHA-256 mismatch')
    with zipfile.ZipFile(path) as z:
        files = {}
        for info in z.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            need(name not in files, f'duplicate ZIP basename: {name}')
            files[name] = info
        expected = VIEWS[revision]
        need(set(files) == expected | {'evidence.json', *WORKLOAD}, 'missing or unexpected ZIP entries')
        def read(name):
            return z.read(files[name])
        manifest = json.loads(read('evidence.json'))
        need(isinstance(manifest, dict) and set(manifest) == expected, 'manifest view set mismatch')
        for name, declared in manifest.items():
            data = read(name)
            need(hashlib.sha256(data).hexdigest() == declared, f'PNG hash mismatch: {name}')
            need(png_size(data) == (900, 650), f'PNG dimensions changed: {name}')
        states = {}
        for file, lods in zip(WORKLOAD, ((8, 13), (6,))):
            rows = json.loads(read(file))
            keys = {(f, lod, d) for f in range(-1, 8) for lod in lods for d in range(5)}
            need(isinstance(rows, list) and len(rows) == len(keys), f'wrong row count: {file}')
            seen = set()
            for row in rows:
                need(isinstance(row, dict) and set(row) == FIELDS and all(type(v) is int for v in row.values()), f'invalid state fields: {file}')
                key = (row['faction'], row['lod'], row['damage'])
                need(key in keys and key not in seen, f'duplicate/invalid state: {key}')
                need(0 < row['visible_meshes'] <= row['allocated_meshes'] and row['visible_triangles'] > 0, f'invalid resource count: {key}')
                states[key] = (row['allocated_meshes'], row['visible_meshes'], row['visible_triangles'])
                seen.add(key)
            need(seen == keys, f'missing states: {file}')
        for f in range(-1, 8):
            for d in range(5):
                low, mid, high = [states[f, lod, d] for lod in (6, 8, 13)]
                need(all(a <= b for a, b in zip(low, mid)) and all(a <= b for a, b in zip(mid, high)), f'LOD resource order invalid: {(f, d)}')
            need(states[f, 6, 0][2] < states[f, 8, 0][2] < states[f, 13, 0][2], f'LOD D0 reduction absent: {f}')
    return {'revision': revision, 'sha256': digest, 'manifest': manifest, 'states': states}


def compare(old, new):
    need(old['states'].keys() == new['states'].keys(), 'state set changed')
    changes = [k for k in old['states'] if old['states'][k] != new['states'][k]]
    need(not changes, f'resource regression: {changes[:5]}')
    a, b = old['manifest'], new['manifest']
    need(set(a) <= set(b), 'historical views removed')
    return {'before': old['revision'], 'after': new['revision'], 'before_sha256': old['sha256'], 'after_sha256': new['sha256'], 'matched_views': len(a), 'identical_pngs': sum(a[n] == b[n] for n in a), 'added_views': sorted(set(b) - set(a)), 'equal_resource_states': len(old['states']), 'peak_triangles': {str(lod): max(v[2] for k, v in new['states'].items() if k[1] == lod) for lod in (6, 8, 13)}}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('before', type=Path)
    parser.add_argument('after', type=Path)
    parser.add_argument('--before-revision', choices=VIEWS, required=True)
    parser.add_argument('--after-revision', choices=VIEWS, required=True)
    parser.add_argument('--before-sha256')
    parser.add_argument('--after-sha256')
    args = parser.parse_args(argv)
    try:
        old = archive(args.before, args.before_revision, args.before_sha256)
        new = archive(args.after, args.after_revision, args.after_sha256)
        print(json.dumps(compare(old, new), indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, TypeError, KeyError, AttributeError, zipfile.BadZipFile) as error:
        print(f'FAIL: {error}')
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
