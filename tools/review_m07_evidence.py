"""Independent native M07 evidence audit; standard library only.

Counts actual decoded opaque pixels and validates measured mesh budgets.
This proves neither artistic approval nor Android frame rate.
"""
import argparse
import hashlib
import itertools
import json
import re
from pathlib import Path

from review_m01_evidence import _smoke_rgb_samples, need

VIEWS = {f'm07_view_{i}.png' for i in range(4)}
DAMAGE = {f'm07_damage_{i}.png' for i in range(1, 5)}
ACTIONS = {'m07_move.png', 'm07_ramp_50.png', 'm07_ramp_100.png',
           'm07_impact_bullet.png', 'm07_impact_explosive.png'}
NAMES = VIEWS | DAMAGE | ACTIONS | {'m07_clean.png', 'm07_sunk.png', 'm07_repaired.png'}
FIELDS = ('allocated_meshes', 'allocated_triangles', 'visible_meshes', 'visible_triangles')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def changed(a, b):
    need(len(a) == len(b) and len(a) > 0, 'incompatible framebuffer samples')
    return sum(sum(abs(x-y) for x, y in zip(p, q)) >= 13 for p, q in zip(a, b))


def workload(report, revision):
    need(isinstance(report, dict) and report.get('schema') == 1
         and report.get('revision') == revision, 'wrong native workload revision')
    states = report.get('states')
    need(isinstance(states, list) and len(states) == 135, 'expected 135 workload states')
    expected = {(f, lod, stage) for f in range(-1, 8)
                for lod in (6, 8, 13) for stage in range(5)}
    indexed = {}
    for row in states:
        need(isinstance(row, dict) and all(type(row.get(k)) is int
             for k in ('faction', 'lod', 'damage', *FIELDS)), 'invalid workload row')
        key = (row['faction'], row['lod'], row['damage'])
        need(key in expected and key not in indexed, 'duplicate or unexpected workload key')
        counts = tuple(row[k] for k in FIELDS)
        am, at, vm, vt = counts
        need(0 < vm <= am and 0 < vt <= at < 4500, 'invalid geometry budget')
        indexed[key] = counts
    need(set(indexed) == expected, 'missing workload states')
    budgets = {}
    for lod in (6, 8, 13):
        rows = [indexed[-1, lod, stage] for stage in range(5)]
        need(all(row[:2] == rows[0][:2] for row in rows), 'damage allocates new geometry')
        need(all(indexed[f, lod, stage] == rows[stage] for f in range(8)
                 for stage in range(5)), 'faction geometry parity lost')
        need(all(rows[i][3] < rows[i+1][3] for i in range(3)), 'damage geometry not progressive')
        budgets[str(lod)] = {'allocated_meshes': rows[0][0], 'allocated_triangles': rows[0][1],
                             'visible_triangles_D0_D4': [r[3] for r in rows]}
    need(budgets['6']['allocated_triangles'] < budgets['8']['allocated_triangles']
         < budgets['13']['allocated_triangles'], 'LOD budget ordering lost')
    return budgets


def geometry_cache(report, budgets):
    cache = report.get('geometry_cache')
    need(isinstance(cache, dict) and set(cache) == {'unique_resources', 'mesh_instances'}
         and all(type(v) is int for v in cache.values()), 'invalid geometry cache inventory')
    expected = 9 * sum(row['allocated_meshes'] for row in budgets.values())
    unique, instances = cache['unique_resources'], cache['mesh_instances']
    need(instances == expected, 'cache mesh instance total differs from workload')
    need(0 < unique and unique * 3 < instances, 'insufficient geometry resource reuse')
    return cache


def silhouette(samples, background, label, require_frame=True):
    """Measure sampled foreground relative to the actual empty framebuffer."""
    width, height = 450, 325
    need(len(samples) == width * height, 'invalid silhouette sample dimensions')
    corners = (samples[0], samples[width-1], samples[-width], samples[-1])
    need(all(sum(abs(x-y) for x, y in zip(p, background)) < 13 for p in corners),
         'background mismatch: '+label)
    count = 0
    left, top, right, bottom = width, height, -1, -1
    for i, pixel in enumerate(samples):
        if sum(abs(x-y) for x, y in zip(pixel, background)) < 13:
            continue
        y, x = divmod(i, width)
        count += 1
        left, top = min(left, x), min(top, y)
        right, bottom = max(right, x), max(bottom, y)
    coverage = count / len(samples)
    if require_frame:
        need(0.05 <= coverage <= 0.65, 'empty or oversized silhouette: '+label)
        need(left >= 4 and top >= 4 and right < width-4 and bottom < height-4,
             'clipped silhouette: '+label)
    return {'foreground_samples': count, 'coverage': round(coverage, 6),
            'bounds_sampled': [left, top, right, bottom] if count else None}


def audit(root, revision, checkout, head, art, controls):
    root, art, controls = Path(root), Path(art), Path(controls)
    need(bool(re.fullmatch(r'\d+\.\d+', revision)), 'invalid revision')
    for identity in (checkout, head):
        need(bool(re.fullmatch('[a-f0-9]{40}', identity)), 'invalid commit identity')
    art_bytes, controls_bytes = art.read_bytes(), controls.read_bytes()
    versions = re.findall(rb'root\.set_meta\("m07_art_revision","([0-9.]+)"\)', art_bytes)
    need(versions == [revision.encode()], 'native source revision mismatch')
    need(bool(controls_bytes), 'empty controls source')
    need({p.name for p in root.glob('*.png')} == NAMES, 'unexpected native PNG inventory')
    hashes, samples = {}, {}
    for name in sorted(NAMES):
        data = (root/name).read_bytes()
        hashes[name] = sha(data)
        samples[name] = _smoke_rgb_samples(data, step=2)
    need(len({hashes[n] for n in VIEWS}) == 4, 'duplicate inspection views')
    # Re-encoding the same viewpoint changes its PNG hash, not its pixels.
    for first, second in itertools.combinations(sorted(VIEWS), 2):
        need(changed(samples[first], samples[second]) > 8,
             'duplicate decoded inspection views: '+first+' and '+second)
    reference = samples['m07_clean.png']
    comparisons = {n: changed(reference, samples[n]) for n in sorted(ACTIONS | DAMAGE |
                    {'m07_sunk.png', 'm07_repaired.png'})}
    need(all(comparisons[n] > 8 for n in ACTIONS | DAMAGE), 'action or damage has no actual visual change')
    need(comparisons['m07_sunk.png'] > 100, 'complete sinking not visible')
    need(comparisons['m07_repaired.png'] <= 8, 'repair differs from healthy reference')
    need(changed(samples['m07_ramp_50.png'], samples['m07_ramp_100.png']) > 8,
         'ramp phases visually identical')
    need(changed(samples['m07_damage_2.png'], samples['m07_damage_3.png']) > 8,
         'D2 and D3 visually identical')
    sunk = samples['m07_sunk.png']
    need(sum(p == sunk[0] for p in sunk) / len(sunk) >= 0.995, 'sunk viewport still contains geometry')
    silhouettes = {name: silhouette(samples[name], sunk[0], name,
                   require_frame=name not in {'m07_sunk.png', 'm07_damage_4.png'})
                   for name in sorted(NAMES)}
    measured = json.loads((root/'workload.json').read_text(encoding='utf-8'))
    budgets = workload(measured, revision)
    cache = geometry_cache(measured, budgets)
    return {'schema': 1, 'revision': revision, 'source_commit': checkout, 'candidate_head': head,
            'art_sha256': sha(art_bytes), 'controls_sha256': sha(controls_bytes),
            'workload_sha256': sha((root/'workload.json').read_bytes()), 'states': 135,
            'dimensions': [900, 650], 'stride': 2, 'sampled_pixels': len(reference),
            'png_sha256': hashes, 'changed_pixels': comparisons, 'budgets': budgets, 'geometry_cache': cache, 'silhouettes': silhouettes}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path)
    parser.add_argument('--revision', required=True)
    parser.add_argument('--checkout', required=True)
    parser.add_argument('--head', required=True)
    parser.add_argument('--art', required=True, type=Path)
    parser.add_argument('--controls', required=True, type=Path)
    parser.add_argument('--verify', action='store_true',
                        help='compare against existing evidence without changing it')
    args = parser.parse_args()
    report = audit(args.root, args.revision, args.checkout, args.head, args.art, args.controls)
    manifest = args.root/'native-proof.json'
    hashes = args.root/'evidence.json'
    if args.verify:
        need(json.loads(manifest.read_text()) == report, 'native proof manifest mismatch')
        need(json.loads(hashes.read_text()) == report['png_sha256'], 'PNG manifest mismatch')
    else:
        manifest.write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')
        hashes.write_text(json.dumps(report['png_sha256'], indent=2)+'\n', encoding='utf-8')
    print('PASS M07 independent native proof:', json.dumps({
        'revision': report['revision'], 'states': report['states'],
        'frames': len(report['png_sha256']), 'budgets': report['budgets'],
        'changed_pixels': report['changed_pixels'], 'geometry_cache': report['geometry_cache']}, sort_keys=True))


if __name__ == '__main__':
    main()
