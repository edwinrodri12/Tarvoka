#!/usr/bin/env python3
"""Compare authentic A01 native QA archives without extracting files.

Usage: python tools/review_a01_native_evidence.py old.zip new.zip --allow-add 'a01-v11/a01-v11-v31-close-*.png'
Resource counts must match exactly except for an explicitly authorized LOD13
triangle increment. No physical-device FPS is inferred.
PNG hashes are computed from archive contents, not a signed per-frame manifest.
"""
import argparse
import fnmatch
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
from PIL import Image, ImageChops

WORKLOAD = 'a01-v7/a01-v30-workload.json'
EXPECTED_STATES = {(f, l, d) for f in range(8) for l in (8, 13) for d in range(5)}
METRICS = ('meshes', 'triangles', 'materials')


def load(path):
    path = Path(path)
    frames = {}
    with ZipFile(path) as archive:
        names = archive.namelist()
        if len(names) != len(set(names)):
            raise ValueError('Duplicate archive entries')
        if WORKLOAD not in names:
            raise ValueError('Missing workload JSON')
        for name in names:
            parts = PurePosixPath(name).parts
            if name == WORKLOAD or name.endswith('/'):
                continue
            if len(parts) != 2 or not parts[0].startswith('a01-v') or not name.endswith('.png'):
                raise ValueError(f'Unexpected entry: {name}')
            raw = archive.read(name)
            with Image.open(io.BytesIO(raw)) as im:
                if im.format != 'PNG' or min(im.size) <= 0:
                    raise ValueError(f'Invalid PNG: {name}')
                im.verify()
            with Image.open(io.BytesIO(raw)) as im:
                rgb = im.convert('RGB')
            frames[name] = (hashlib.sha256(raw).hexdigest(), rgb)
        data = json.loads(archive.read(WORKLOAD))
    states = {}
    for row in data['states']:
        key = (row['faction'], row['lod'], row['damage'])
        g = row['geometry']
        if key not in EXPECTED_STATES or key in states or set(g) != set(METRICS):
            raise ValueError(f'Unexpected state: {key}')
        if any(type(g[k]) is not int or g[k] < 0 for k in METRICS):
            raise ValueError(f'Invalid geometry: {key}')
        states[key] = g
    if states.keys() != EXPECTED_STATES:
        raise ValueError('Expected 80 unique faction/LOD/damage states')
    fleet = data['fleet_d4']
    fleet_geometry = {k: fleet[k] for k in ('count', 'meshes', 'triangles')}
    if any(type(v) is not int or v < 0 for v in fleet_geometry.values()) or fleet_geometry['count'] != 12:
        raise ValueError('Invalid fleet geometry')
    return hashlib.sha256(path.read_bytes()).hexdigest(), frames, states, fleet_geometry


def compare(baseline, candidate, allowed_add=(), hero_triangle_delta=0):
    if type(hero_triangle_delta) is not int or hero_triangle_delta < 0:
        raise ValueError("Hero triangle delta must be a nonnegative integer")
    a_sha, a, sa, fa = load(baseline)
    b_sha, b, sb, fb = load(candidate)
    removed = sorted(a.keys() - b.keys())
    added = sorted(b.keys() - a.keys())
    extra = [n for n in added if not any(fnmatch.fnmatchcase(n, p) for p in allowed_add)]
    unused = [p for p in allowed_add if not any(fnmatch.fnmatchcase(n, p) for n in added)]
    resource_changes = [list(k) for k in sorted(sa) if sa[k] != sb[k]]
    resource_mismatches = []
    for key in sorted(sa):
        expected = dict(sa[key])
        if key[1] == 13:
            expected["triangles"] += hero_triangle_delta
        if sb[key] != expected:
            resource_mismatches.append({"state": list(key), "expected": expected, "actual": sb[key]})
    rows, dimensions = [], []
    for name in sorted(a.keys() & b.keys()):
        ha, ia = a[name]
        hb, ib = b[name]
        if ia.size != ib.size:
            dimensions.append(name)
            continue
        r, g, blue = ImageChops.difference(ia, ib).split()
        peak = ImageChops.lighter(ImageChops.lighter(r, g), blue)
        changed_fraction = sum(peak.histogram()[7:]) / (ia.width * ia.height)
        rows.append({'name': name, 'baseline_sha256': ha, 'candidate_sha256': hb,
                     'size': list(ia.size), 'identical': ha == hb,
                     'pixels_changed_over_6_fraction': changed_fraction})
    errors = []
    if removed or extra or unused or dimensions:
        errors.append('Image inventory or dimensions differ beyond allowed additions')
    if resource_mismatches or fa != fb:
        errors.append('Unexpected visible geometry/material counts')
    if not rows:
        errors.append('No comparable images')
    return {'passed': not errors, 'errors': errors, 'baseline_sha256': a_sha,
            'candidate_sha256': b_sha, 'matched_images': len(rows),
            'identical_images': sum(r['identical'] for r in rows),
            'added': added, 'removed': removed, 'unexpected_additions': extra,
            'unused_addition_patterns': unused, 'dimension_mismatches': dimensions,
            'equal_resource_states': 80 - len(resource_changes),
            'changed_resource_states': resource_changes, 'hero_triangle_delta': hero_triangle_delta,
            'expected_resource_states': 80 - len(resource_mismatches),
            'resource_mismatches': resource_mismatches, 'fleet_equal': fa == fb,
            'fleet_baseline': fa, 'fleet_candidate': fb, 'views': rows,
            'limitation': 'Not an aesthetic score, GPU memory or physical Android FPS.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--allow-add', action='append', default=[])
    parser.add_argument('--output', type=Path)
    parser.add_argument('--hero-triangle-delta', type=int, default=0)
    args = parser.parse_args()
    report = compare(args.baseline, args.candidate, args.allow_add, args.hero_triangle_delta)
    rendered = json.dumps(report, indent=2)
    if args.output:
        args.output.write_text(rendered + '\n', encoding='utf-8')
    else:
        print(rendered)
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
