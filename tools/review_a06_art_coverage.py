#!/usr/bin/env python3
"""Audit supplemental native A06 art evidence, not artistic approval."""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
from PIL import Image

ANGLES = ('front', 'rear', 'left', 'right', 'top', 'bottom', 'three_quarter')
EXPECTED = {
    **{f'faction_{n}': ('transport_heli', n, 13, 'faction') for n in range(8)},
    'faction_restored': ('transport_heli', 0, 13, 'restore'),
    **{f'orbit_{n:03d}': ('transport_heli', 0, 13, 'orbit') for n in range(0, 360, 45)},
    **{f'macro_{n}': ('transport_heli', 0, 13, 'macro') for n in ('rotor', 'gear', 'nose', 'ramp')},
    **{f'lod_{n}': ('transport_heli', 0, n, 'lod') for n in (6, 8, 13)},
    **{f'a06_{n}': ('transport_heli', 0, 13, 'canonical') for n in ANGLES},
    **{f'bastion_{n}': ('apc', 0, 13, 'reference') for n in ANGLES},
}
LIMITS = {'6': 2700, '8': 3800, '13': 5800}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def audit(folder, source):
    folder = Path(folder)
    require(isinstance(source, str) and re.fullmatch('[0-9a-f]{40}', source), 'Exact commit required')
    receipt = json.loads((folder / 'receipt.json').read_text())
    require(receipt.get('source_commit') == source, 'Wrong source commit')
    require(receipt.get('review_only') is True and receipt.get('failures') == 0, 'Not a successful review-only receipt')
    frames = receipt.get('frames', {})
    require(set(frames) == set(EXPECTED), 'Missing or unexpected coverage records')
    require({p.stem for p in folder.glob('*.png')} == set(EXPECTED), 'Missing or unexpected PNGs')
    budgets = receipt.get('budgets', {})
    require(set(budgets) == set(LIMITS), 'Missing LOD budgets')
    previous = 0
    for lod, limit in LIMITS.items():
        b = budgets[lod]
        for k in ('triangles', 'meshes', 'materials'):
            require(type(b.get(k)) is int and b[k] > 0, f'Invalid {lod} {k}')
        require(previous < b['triangles'] <= limit, f'LOD {lod} budget')
        previous = b['triangles']
    hashes, cameras, dims = {}, {}, set()
    for tag, expected in EXPECTED.items():
        meta = frames[tag]
        require(tuple(meta.get(k) for k in ('role', 'faction', 'lod', 'category')) == expected, f'Wrong frame identity: {tag}')
        require(isinstance(meta.get('camera'), str) and meta['camera'] and type(meta.get('size')) in (float, int) and math.isfinite(meta['size']) and meta['size'] > 0, f'Invalid camera: {tag}')
        cameras[tag] = (meta['camera'], meta['size'])
        with Image.open(folder / (tag + '.png')) as raw:
            require(raw.format == 'PNG', f'Not a PNG: {tag}')
            image = raw.convert('RGBA')
            require(image.size == (meta.get('width'), meta.get('height')) and min(image.size) > 100, f'Invalid dimensions: {tag}')
            require(image.getcolors(32) is None, f'Blank or low-information framebuffer: {tag}')
            dims.add(image.size)
            hashes[tag] = hashlib.sha256(image.tobytes()).hexdigest()
    require(len(dims) == 1, 'Viewport changed during coverage')
    faction_tags = [f'faction_{n}' for n in range(8)]
    lod_tags = [f'lod_{n}' for n in (6, 8, 13)]
    require(len({cameras[t] for t in faction_tags + ['faction_restored']}) == 1, 'Faction camera drift')
    require(len({hashes[t] for t in faction_tags}) == 8, 'Faction frames not distinct')
    require(hashes['faction_0'] == hashes['faction_restored'], 'Exact repaint restoration failed')
    require(len({cameras[t] for t in lod_tags}) == 1, 'LOD camera drift')
    for category in ('orbit', 'macro', 'canonical', 'reference'):
        tags = [t for t, e in EXPECTED.items() if e[-1] == category]
        require(len({cameras[t] for t in tags}) == len(tags), f'Repeated {category} camera')
        require(len({hashes[t] for t in tags}) == len(tags), f'Repeated {category} image')
    return {'source_commit': source, 'review_only': True, 'frame_count': len(hashes),
            'budgets': budgets, 'rgba_sha256': hashes, 'status': 'coverage_pass',
            'artistic_approval': False, 'android_fps_measured': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--source', required=True)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    result = audit(args.folder, args.source)
    data = json.dumps(result, indent=2) + '\n'
    if args.output:
        args.output.write_text(data)
    print(data, end='')


if __name__ == '__main__':
    main()
