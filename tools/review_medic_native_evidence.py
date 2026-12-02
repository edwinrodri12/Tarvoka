"""Compare V86 and V87 native family evidence; not an artistic approval."""
import argparse
import hashlib
import json
import zipfile
from pathlib import Path

from review_medic_evidence import need, parse
from review_m01_evidence import png_size

PREFIX = 'infantry-v2/'
PHASES = {f'v87_medic_service_{p}.png' for p in (15, 50, 85)}
ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces',
          'active_material_resources', 'active_albedo_normal_textures',
          'decoded_texture_bytes')
KEYS = {f'{r}:{f}:{lod}' for r in ROLES for f in range(8) for lod in (8, 13)}


def archive(path, count):
    with zipfile.ZipFile(path) as z:
        names = [i.filename for i in z.infolist()]
        need(len(names) == len(set(names)), 'duplicate ZIP entries')
        frames = {}
        for info in z.infolist():
            if not info.filename.startswith(PREFIX) or not info.filename.endswith('.png'):
                continue
            name = info.filename[len(PREFIX):]
            need('/' not in name and 0 < info.file_size <= 16*1024*1024, 'invalid native PNG entry')
            data = z.read(info)
            need(png_size(data) == (840, 700), f'wrong native PNG dimensions: {name}')
            frames[name] = hashlib.sha256(data).hexdigest()
        need(len(frames) == count, f'expected {count} native family PNGs, found {len(frames)}')
        info = z.getinfo(PREFIX+'family-performance.json')
        need(0 < info.file_size <= 4*1024*1024, 'invalid resource report size')
        report = parse(z.read(info))
        need(type(report.get('schema')) is int and report['schema'] == 1 and
             type(report.get('configurations')) is int and report['configurations'] == 160,
             'wrong resource report schema or configuration count')
        rows = report['models']
        need(isinstance(rows, dict) and set(rows) == KEYS, 'wrong role/faction/LOD set')
        states = {}
        for key, row in rows.items():
            role, f, lod = key.split(':')
            need(row.get('role') == role and type(row.get('faction')) is int and row['faction'] == int(f) and
                 type(row.get('lod')) is int and row['lod'] == int(lod), f'wrong model identity: {key}')
            need(all(type(row.get(k)) is int and row[k] >= 0 for k in FIELDS), f'invalid resource values: {key}')
            need(all(row[k] > 0 for k in FIELDS[:4]), f'empty model resources: {key}')
            states[key] = tuple(row[k] for k in FIELDS)
        return frames, states


def compare(old, new):
    a, states_a = old
    b, states_b = new
    need(len(a) == 300 and len(b) == 303 and set(b)-set(a) == PHASES and set(a) <= set(b),
         'historical frames missing or V87 phase set incorrect')
    need(len({b[n] for n in PHASES}) == 3 and not any(b[n] in a.values() for n in PHASES),
         'duplicate V87 phase or reused historical frame')
    need(set(states_a) == set(states_b) == KEYS, 'wrong configuration set')
    need(states_a == states_b, 'native resource regression')
    changed = sorted(n for n in a if a[n] != b[n])
    need(changed and all('medic' in n for n in changed), 'unchanged medical pose or non-medical PNG changed')
    return {'baseline_frames':len(a), 'candidate_frames':len(b), 'retained_names':len(a),
            'added_phases':sorted(PHASES), 'changed_medical_pngs':changed,
            'configurations':len(states_a), 'equal_resource_values':len(states_a)*len(FIELDS),
            'timing_compared':False, 'art_approved':False}


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('v86', type=Path)
    ap.add_argument('v87', type=Path)
    a = ap.parse_args()
    print(json.dumps(compare(archive(a.v86, 300), archive(a.v87, 303)), indent=2, allow_nan=False))


if __name__ == '__main__':
    main()
