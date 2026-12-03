"""Validate native V93 -> V95 sniper-only art evidence (requires Pillow)."""
import argparse
import hashlib
import io
from itertools import combinations
import json
import zipfile
from pathlib import Path

from PIL import Image, ImageChops

BASE_SHA = '53bd841f9ae516d36ebb113b393dde1dfdf8d00d63ca79a558d1a0dfc1da9591'
ROLES = ('line', 'scout', 'infantry_urban', 'infantry_defense', 'infantry_antitank',
         'infantry_engineer', 'infantry_sniper', 'infantry_logistic', 'infantry_medic', 'infantry_commando')
KEYS = {f'{role}:{faction}:{lod}' for role in ROLES for faction in range(8) for lod in (8, 13)}
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces', 'active_material_resources',
          'active_albedo_normal_textures', 'decoded_texture_bytes')
DELTA = (96, 1, 1, 1, 0, 0)
PHASES = {f'v95_sniper_optics_{view}.png' for view in ('0', '-1', '1', 'd3')}
TACTICAL = {f'v3_tactical_{role}_f0.png' for role in ROLES}
LINEUPS = {'v15_six_official_front.png', 'v15_six_official_rear.png'}
LINEUP_ROI = (325, 250, 390, 310)
V1_NAMES = {f'infantry_{role}_f0.png' for role in ROLES} | {f'infantry_line_f{i}.png' for i in range(1, 8)}
V1_SNIPER = 'infantry_infantry_sniper_f0.png'
V1_HEAD_ROI = (345, 115, 455, 213)


def need(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def strict_json(data):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'duplicate JSON key: ' + key)
            result[key] = value
        return result
    def bad_constant(value):
        raise ValueError('invalid JSON number: ' + value)
    return json.loads(data, object_pairs_hook=pairs, parse_constant=bad_constant)


def png(data, dimensions):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format == 'PNG' and im.size == dimensions and im.mode in ('RGB', 'RGBA'),
             'wrong native PNG format/dimensions')
        im.verify()
    with Image.open(io.BytesIO(data)) as im:
        im.load()
        if im.mode == 'RGBA':
            need(im.getchannel('A').getextrema() == (255, 255), 'transparent native PNG')
        return im.convert('RGB')


def pixel_changes(before, after):
    r, g, b = ImageChops.difference(before, after).split()
    return before.width*before.height-ImageChops.lighter(ImageChops.lighter(r,g),b).histogram()[0]


def check_macros(macros):
    need(set(macros) == PHASES, 'wrong V95 macro set')
    for (name,a), (other,b) in combinations(sorted(macros.items()), 2):
        need(pixel_changes(a,b)>=500, f'insufficient independent macro change: {name} / {other}')


def isolated(before, after, roi, context):
    box = ImageChops.difference(before, after).getbbox()
    if box is None:
        return False
    need(all((box[0] >= roi[0], box[1] >= roi[1], box[2] <= roi[2], box[3] <= roi[3])),
         f'{context}: pixels outside permitted head region: {box}')
    return True


def names(z, prefix):
    entries = [i.filename for i in z.infolist()]
    need(len(entries) == len(set(entries)), 'duplicate ZIP entries')
    result = {n[len(prefix):] for n in entries if n.startswith(prefix) and n.endswith('.png')}
    need(all('/' not in n for n in result), 'nested PNG entry')
    return result


def read(z, name, limit=16*1024*1024):
    info = z.getinfo(name)
    need(0 < info.file_size <= limit, 'invalid ZIP entry size: ' + name)
    return z.read(info)


def resources(z):
    report = strict_json(read(z, 'infantry-v2/family-performance.json', 4*1024*1024))
    need(type(report.get('schema')) is int and report['schema'] == 1 and
         type(report.get('configurations')) is int and report['configurations'] == 160,
         'wrong native resource schema')
    rows = report.get('models')
    need(isinstance(rows, dict) and set(rows) == KEYS, 'wrong model identities')
    result = {}
    for key, row in rows.items():
        role, faction, lod = key.split(':')
        need(row.get('role') == role and type(row.get('faction')) is int and row['faction'] == int(faction)
             and type(row.get('lod')) is int and row['lod'] == int(lod), 'wrong identity: ' + key)
        need(all(type(row.get(k)) is int and row[k] >= 0 for k in FIELDS)
             and all(row[k] > 0 for k in FIELDS[:4]), 'invalid resource values: ' + key)
        result[key] = tuple(row[k] for k in FIELDS)
    return result


def compare_resources(old, new):
    need(set(old) == set(new) == KEYS, 'wrong model identities')
    for key in sorted(KEYS):
        expected = DELTA if key.startswith('infantry_sniper:') and key.endswith(':13') else (0,)*6
        delta = tuple(b-a for a, b in zip(old[key], new[key], strict=True))
        need(delta == expected, f'wrong resource delta {key}: {delta}, expected {expected}')
    return {'configurations': len(KEYS), 'unchanged_configurations': 152,
            'sniper_lod13_delta': dict(zip(FIELDS, DELTA))}


def compare_v1(old, new):
    need(names(old, 'infantry-v1/') == names(new, 'infantry-v1/') == V1_NAMES,
         'wrong V1-named harness frame set')
    changed = False
    for n in sorted(V1_NAMES):
        a, b = (read(z, 'infantry-v1/'+n) for z in (old, new))
        left, right = (png(v, (800, 640)) for v in (a,b))
        if n == V1_SNIPER:
            changed = isolated(left, right, V1_HEAD_ROI, n)
            need(a == b or changed, 'recompressed V1-named sniper PNG')
        else:
            need(a == b, 'non-sniper V1-named harness PNG changed: '+n)
    # The harness camera may look at the rear, so unchanged sniper is valid.
    return {'frames': 17, 'sniper_head_changed': changed, 'historic_v1_viewer_certified': False}


def compare_frames(old, new):
    a, b = (names(z, 'infantry-v2/') for z in (old,new))
    need(len(a) == 321 and len(b) == 325 and a <= b and b-a == PHASES,
         'historical frames missing or V95 phase set incorrect')
    need(TACTICAL | LINEUPS <= a, 'missing tactical/formation PNGs')
    historical, changed, formations = set(), [], []
    for n in sorted(a):
        x, y = (read(z, 'infantry-v2/'+n) for z in (old,new))
        left, right = (png(v, (840, 700)) for v in (x,y))
        historical.add(sha(left.tobytes()))
        historical.add(sha(right.tobytes()))
        if x == y:
            continue
        need(n not in TACTICAL, 'tactical LOD8 PNG changed: '+n)
        if n in LINEUPS:
            need(isolated(left, right, LINEUP_ROI, n), 'recompressed formation: '+n)
            formations.append(n)
        else:
            need('infantry_sniper' in n, 'non-sniper PNG changed: '+n)
            need(ImageChops.difference(left,right).getbbox() is not None, 'recompressed sniper PNG: '+n)
            if n in ('v18_infantry_sniper_optic_d0.png','v18_infantry_sniper_optic_d3.png'):
                need(pixel_changes(left,right)>=50, 'insufficient visible historical optics change: '+n)
            changed.append(n)
    need('v18_infantry_sniper_optic_d0.png' in changed and 'v18_infantry_sniper_optic_d3.png' in changed,
         'historical pristine/worn sniper optics unchanged')
    phase_hashes, macros = set(), {}
    for n in sorted(PHASES):
        im = png(read(new,'infantry-v2/'+n), (840,700))
        digest = sha(im.tobytes())
        need(digest not in historical and digest not in phase_hashes, 'reused decoded macro: '+n)
        phase_hashes.add(digest)
        macros[n] = im
    check_macros(macros)
    return {'baseline_frames':len(a), 'candidate_frames':len(b), 'identical_tactical_pngs':10,
            'changed_sniper_frames':changed, 'changed_formations':formations,
            'new_macros':sorted(PHASES), 'all_frames_decoded_opaque':True}


def audit(baseline, candidate, candidate_sha):
    for path, expected in ((baseline, BASE_SHA), (candidate, candidate_sha)):
        with open(path,'rb') as f:
            need(hashlib.file_digest(f,'sha256').hexdigest()==expected, 'ZIP digest mismatch: '+str(path))
    with zipfile.ZipFile(baseline) as old, zipfile.ZipFile(candidate) as new:
        return {'baseline_sha256':BASE_SHA,'candidate_sha256':candidate_sha,
                'resources':compare_resources(resources(old),resources(new)),
                'native_frames':compare_frames(old,new),'v1_named_harness':compare_v1(old,new),
                'timing_compared':False,'art_approved':False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline',type=Path)
    p.add_argument('candidate',type=Path)
    p.add_argument('--candidate-sha256',required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.baseline,a.candidate,a.candidate_sha256),indent=2,allow_nan=False))


if __name__=='__main__':
    main()
