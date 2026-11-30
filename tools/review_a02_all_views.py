#!/usr/bin/env python3
"""Compare authentic native A02 evidence across every matched view; no art score."""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
from PIL import Image, ImageChops, ImageDraw, ImageOps

METRICS = ('instances', 'triangles', 'unique_meshes', 'unique_materials')
EXPECTED = {(f, l, d) for f in range(8) for l in (8, 13) for d in range(5)}


def load(path):
    with ZipFile(path) as z:
        members = {}
        for name in z.namelist():
            if name.endswith('/'):
                continue
            key = PurePosixPath(name).name
            if key in members:
                raise ValueError(f'Duplicate basename: {key}')
            members[key] = name
        w = json.loads(z.read(members['a02-v10-workload.json']))
        e = json.loads(z.read(members['a02-v15-evidence.json']))
        states = {(r['faction'], r['lod'], r['damage']): r['resources'] for r in w['states']}
        if len(w['states']) != 80 or set(states) != EXPECTED or e['states'] != 80:
            raise ValueError('Incomplete resource matrix')
        for r in states.values():
            if set(r) != set(METRICS) or any(type(v) is not int or v < 0 for v in r.values()):
                raise ValueError('Invalid resource count')
        frames = {f['file']: f for f in e['frames']}
        if not len(frames) == len(e['frames']) == e['expected_frames'] == e['actual_frames']:
            raise ValueError('Invalid frame index')
        if set(frames) != {k for k in members if k.endswith('.png')}:
            raise ValueError('Frame inventory mismatch')
        required = {f'a02-f{f}-lod{l}.png' for f in range(8) for l in (8, 13)}
        required |= {f'a02-v14-orbit-{a:03d}.png' for a in range(0, 360, 30)}
        required |= {f'a02-v8-d{d}.png' for d in range(5)}
        if not required <= set(frames):
            raise ValueError('Required inspection views missing')
        images = {}
        for name, f in frames.items():
            raw = z.read(members[name])
            if hashlib.sha256(raw).hexdigest() != f['sha256']:
                raise ValueError(f'Hash mismatch: {name}')
            with Image.open(io.BytesIO(raw)) as im:
                if im.format != 'PNG' or im.size != (960, 680):
                    raise ValueError(f'Invalid PNG: {name}')
                images[name] = im.convert('RGB')
            ratio = f['visible_pixel_ratio']
            b = f['bounds']
            if not math.isfinite(ratio) or not 0 <= ratio <= 1 or len(b) != 4:
                raise ValueError(f'Invalid recorded mask: {name}')
            if not (0 <= b[0] <= b[2] <= 960 and 0 <= b[1] <= b[3] <= 680):
                raise ValueError(f'Invalid recorded bounds: {name}')
        return w['revision'], states, frames, images


def group(name):
    if name.startswith('a02-f'):
        return 'factions'
    if '-orbit-' in name:
        return 'orbit'
    if '-macro-' in name or name.startswith('a02-v2-'):
        return 'inspection'
    if name.startswith('a02-v8-'):
        return 'damage'
    return 'animation'


def compare(baseline, candidate, out):
    old, a, af, ai = load(baseline)
    new, b, bf, bi = load(candidate)
    out.mkdir(parents=True, exist_ok=True)
    matched = sorted(af.keys() & bf.keys())
    rows = []
    for n in matched:
        diff = ImageChops.difference(ai[n], bi[n])
        r, g, bl = diff.split()
        maximum = ImageChops.lighter(ImageChops.lighter(r, g), bl)
        hist = maximum.histogram()
        rows.append({'file': n, 'group': group(n), 'same_sha256': af[n]['sha256'] == bf[n]['sha256'],
                     'changed_pixel_fraction': sum(hist[7:]) / (960 * 680),
                     'same_recorded_bounds': af[n]['bounds'] == bf[n]['bounds'],
                     'recorded_coverage_delta': bf[n]['visible_pixel_ratio'] - af[n]['visible_pixel_ratio']})
    report = {'baseline': old, 'candidate': new, 'verified_frames': [len(af), len(bf)],
              'matched_frames': len(matched), 'baseline_only': sorted(af.keys() - bf.keys()),
              'candidate_only': sorted(bf.keys() - af.keys()),
              'equal_resource_states': sum(a[k] == b[k] for k in EXPECTED),
              'equal_recorded_bounds': sum(r['same_recorded_bounds'] for r in rows),
              'max_abs_recorded_coverage_delta': max(abs(r['recorded_coverage_delta']) for r in rows),
              'unchanged_png_hashes': sum(r['same_sha256'] for r in rows),
              'archive_sha256': {role: hashlib.sha256(path.read_bytes()).hexdigest() for role, path in [('baseline', baseline), ('candidate', candidate)]},
              'frames': rows, 'art_approval': 'PENDING HUMAN REVIEW; no FPS or aesthetic score'}
    for category in ('factions', 'orbit', 'inspection', 'damage', 'animation'):
        names = [n for n in matched if group(n) == category]
        if not names:
            continue
        sheet = Image.new('RGB', (1000, 42 + 370 * len(names)), '#202932')
        draw = ImageDraw.Draw(sheet)
        draw.text((10, 10), f'{old} | {new} - {category} - native evidence', fill='white')
        for i, n in enumerate(names):
            y = 42 + 370 * i
            draw.text((10, y), n, fill='white')
            for x, im in ((10, ai[n]), (505, bi[n])):
                sheet.paste(ImageOps.contain(im, (485, 344)), (x, y + 20))
        sheet.save(out / f'{category}.jpg', quality=92)
    (out / 'review.json').write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    return report


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline', type=Path)
    p.add_argument('candidate', type=Path)
    p.add_argument('--output', required=True, type=Path)
    args = p.parse_args()
    result = compare(args.baseline, args.candidate, args.output)
    print(json.dumps({k: v for k, v in result.items() if k != 'frames'}, indent=2))
