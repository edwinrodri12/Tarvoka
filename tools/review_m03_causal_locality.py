"""Independently audit M03 bidirectional same-instance material evidence.

Do not confuse a cross-instance raster difference with a material effect.
A nonzero outside residual is accepted only when its exact pixel positions
and signed RGB differences are reproduced by both equivalent-finish controls.
This is a fixed-camera raster contract, not a global artistic certification.
"""
import argparse
import json
from pathlib import Path

from review_m03_cross_proof import commit, digest, need, read_zip, sha
from review_m03_material_delta import native_frame_rgb, receipts

WIDTH, HEIGHT = 900, 650
ART = 'scripts/ui/M03CorvetteV1.gd'
MODES = ('baseline', 'baseline_uv', 'baseline_restored', 'candidate',
         'candidate_original', 'candidate_restored')
CASES = {(faction, angle) for faction in range(-1, 8)
         for angle in range(3 if faction in (-1, 0) else 1)}
DEFAULT_PREFIX = 'build/qa/m03-turret-faction-parity/'


def rectangle(value, width, height):
    need(isinstance(value, list) and len(value) == 4
         and all(type(v) is int for v in value), 'invalid projected rectangle')
    x, y, w, h = value
    need(x >= 0 and y >= 0 and w > 0 and h > 0
         and x+w <= width and y+h <= height, 'projected rectangle outside raster')
    return x, y, x+w, y+h


def metrics(before, after, region, width=WIDTH, height=HEIGHT):
    need(width > 0 and height > 0 and len(before) == len(after) == width*height*3,
         'invalid RGB buffers')
    x0, y0, x1, y1 = rectangle(region, width, height)
    full = {'changed': 0, 'over_3': 0, 'max_delta': 0, 'exact': before == after}
    outside = {'changed': 0, 'over_3': 0, 'max_delta': 0}
    residual = {}
    if full['exact']:
        return full, outside, residual
    stride = width*3
    for y in range(height):
        start = y*stride
        left, right = before[start:start+stride], after[start:start+stride]
        if left == right:
            continue
        for i in range(0, stride, 3):
            r, g, b = right[i]-left[i], right[i+1]-left[i+1], right[i+2]-left[i+2]
            d = max(abs(r), abs(g), abs(b))
            if not d:
                continue
            x = i//3
            full['changed'] += 1
            full['over_3'] += int(d > 3)
            full['max_delta'] = max(full['max_delta'], d)
            if not (x0 <= x < x1 and y0 <= y < y1):
                outside['changed'] += 1
                outside['over_3'] += int(d > 3)
                outside['max_delta'] = max(outside['max_delta'], d)
                if d > 3:
                    residual[(x, y)] = (r, g, b)
    return full, outside, residual


def verify_case(row, frames, width=WIDTH, height=HEIGHT):
    need(set(frames) == set(MODES), 'incomplete intervention frames')
    region = row['region']
    first, uv, restored, revised, original, candidate_restored = (frames[m] for m in MODES)
    cross, outside, residual = metrics(first, revised, region, width, height)
    forward, forward_outside, _ = metrics(first, uv, region, width, height)
    backward, backward_outside, _ = metrics(revised, original, region, width, height)
    repair, _, _ = metrics(first, restored, region, width, height)
    candidate_repair, _, _ = metrics(revised, candidate_restored, region, width, height)
    _, old_control, old_residual = metrics(first, original, region, width, height)
    _, new_control, new_residual = metrics(uv, revised, region, width, height)
    declared = {'full_delta': cross, 'outside_delta': outside,
                'forward_outside': forward_outside, 'reverse_outside': backward_outside,
                'restoration': repair, 'candidate_restoration': candidate_repair,
                'old_finish_cross_instance_outside': old_control,
                'new_finish_cross_instance_outside': new_control}
    for key, actual in declared.items():
        need(row.get(key) == actual, 'pixel receipt differs: '+key)
    need(row.get('cross_instance_zero_outside') is (outside['over_3'] == 0),
         'cross-instance receipt differs')
    need(forward['over_3'] > 0 and backward['over_3'] > 0, 'invisible intervention')
    need(forward_outside['over_3'] == backward_outside['over_3'] == 0,
         'material changed pixels outside projected region')
    need(repair['exact'] and candidate_repair['exact'], 'inexact restoration')
    need(residual == old_residual == new_residual,
         'unexplained external cross-instance residual')
    return {'faction': row['faction'], 'angle': row['angle'],
            'cross_instance_over_3': outside['over_3'],
            'external_residuals': [{'x': x, 'y': y, 'rgb_delta': list(rgb)}
                                   for (x, y), rgb in sorted(residual.items())]}


def audit(path, expected, checkout, baseline_sha, art_sha, test_sha, *,
          baseline_path='/tmp/m03-v135.gd',
          test_path='tests/test_m03_turret_faction_parity.gd',
          prefix=DEFAULT_PREFIX):
    need(commit(checkout) and all(digest(h) for h in
         (expected, baseline_sha, art_sha, test_sha)), 'invalid evidence identity')
    need(sha(path.read_bytes()) == expected, 'causal ZIP hash')
    archive = read_zip(path)
    need(archive['checkout.txt'].decode().strip() == checkout, 'checkout differs')
    need(receipts(archive['source-sha256.txt']) ==
         {baseline_path: baseline_sha, ART: art_sha, test_path: test_sha},
         'causal source identities differ')
    need(baseline_sha != art_sha, 'identical art inputs')
    report = json.loads(archive['stability.json'])
    rows = report['records']
    need(report['threshold_rgb'] == 3 and len(rows) == len(CASES), 'causal inventory')
    need(all(type(r['faction']) is int and type(r['angle']) is int for r in rows),
         'invalid case identity')
    need({(r['faction'], r['angle']) for r in rows} == CASES, 'causal cases differ')
    names = {f'{f}_{a}_{m}.png' for f, a in CASES for m in MODES}
    hashes = receipts(archive['raster-sha256.txt'])
    need(set(hashes) == {prefix+n for n in names|{'stability.json'}}, 'receipt inventory')
    need({n for n in archive if n.endswith('.png')} == names, 'PNG inventory')
    need(all(sha(archive[n]) == hashes[prefix+n] for n in names|{'stability.json'}),
         'causal raster or report SHA')
    cases = []
    for row in rows:
        stem = f"{row['faction']}_{row['angle']}_"
        need(row['prefix'] == stem, 'frame prefix differs')
        frames = {m: native_frame_rgb(stem+m+'.png', archive[stem+m+'.png']) for m in MODES}
        cases.append(verify_case(row, frames))
    return {'checkout': checkout, 'archive_sha256': expected, 'baseline_sha256': baseline_sha,
            'art_sha256': art_sha, 'test_sha256': test_sha, 'frames': len(names),
            'cases': len(cases), 'same_instance_checks': 2*len(cases),
            'exact_restorations': 2*len(cases),
            'external_cross_instance_pixels': sum(c['cross_instance_over_3'] for c in cases),
            'residuals': cases}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('sha256')
    p.add_argument('checkout')
    p.add_argument('baseline_sha256')
    p.add_argument('art_sha256')
    p.add_argument('test_sha256')
    p.add_argument('--baseline-path', default='/tmp/m03-v135.gd')
    p.add_argument('--test-path', default='tests/test_m03_turret_faction_parity.gd')
    p.add_argument('--prefix', default=DEFAULT_PREFIX)
    p.add_argument('--output', type=Path)
    a = p.parse_args()
    try:
        result = audit(a.archive, a.sha256, a.checkout, a.baseline_sha256, a.art_sha256,
                       a.test_sha256, baseline_path=a.baseline_path, test_path=a.test_path,
                       prefix=a.prefix)
    except (ValueError, OSError, KeyError, TypeError) as error:
        p.exit(1, f'causal audit failed: {error}\n')
    encoded = json.dumps(result, sort_keys=True, indent=2)
    if a.output:
        a.output.write_text(encoded+'\n')
    print('PASS independent M03 causal locality: '+json.dumps(result, sort_keys=True))


if __name__ == '__main__':
    main()
