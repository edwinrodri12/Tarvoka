#!/usr/bin/env python3
"""Enforce exact native A02 resource and frame invariants for art-only revisions."""
import argparse
import fnmatch
import json
from pathlib import Path

from review_a02_all_views import load


def expected_frames():
    names = {f'a02-f{f}-lod{l}.png' for f in range(8) for l in (8, 13)}
    names |= {f'a02-v14-orbit-{a:03d}.png' for a in range(0, 360, 30)}
    names |= {f'a02-v8-d{d}.png' for d in range(5)}
    names |= {f'a02-v2-{v}.png' for v in ('front', 'rear', 'side', 'top', 'bottom', 'front-detail', 'rear-iso')}
    names |= {f'a02-v19-macro-{v}.png' for v in ('crown', 'front', 'rear')}
    names |= {f'a02-v14-{k}-{i}.png' for k in ('move', 'hover', 'hit', 'wreck') for i in range(3)}
    return names


def audit(baseline, candidate, allow, require, hero_triangle_delta=0):
    if type(hero_triangle_delta) is not int or hero_triangle_delta < 0:
        raise ValueError("Hero triangle delta must be a nonnegative integer")
    old, a, af, _ = load(baseline)
    new, b, bf, _ = load(candidate)
    expected = expected_frames()
    changed = sorted(n for n in af.keys() & bf.keys() if af[n]['sha256'] != bf[n]['sha256'])
    resource_changes = [list(k) for k in sorted(a.keys() & b.keys()) if a[k] != b[k]]
    errors = []
    resource_mismatches = []
    for key in sorted(a):
        expected_resource = dict(a[key])
        if key[1] == 13:
            expected_resource['triangles'] += hero_triangle_delta
        if b[key] != expected_resource:
            resource_mismatches.append({'state': list(key), 'expected': expected_resource, 'actual': b[key]})
    for label, frames in [('baseline', af), ('candidate', bf)]:
        missing = sorted(expected - frames.keys())
        extra = sorted(frames.keys() - expected)
        if missing or extra:
            errors.append(f'{label}: missing={missing}; extra={extra}')
    if resource_mismatches:
        errors.append(f'Unexpected resource states: {resource_mismatches}')
    for pattern in allow + require:
        if not any(fnmatch.fnmatchcase(n, pattern) for n in expected):
            errors.append(f'Pattern matches no expected frame: {pattern}')
    unexpected = [n for n in changed if not any(fnmatch.fnmatchcase(n, p) for p in allow)]
    if unexpected:
        errors.append(f'Unexpected changed frames: {unexpected}')
    for pattern in require:
        if not any(fnmatch.fnmatchcase(n, pattern) for n in changed):
            errors.append(f'Expected visual change absent: {pattern}')
    return {'baseline': old, 'candidate': new, 'expected_frames': len(expected),
            'verified_frames': [len(af), len(bf)], 'equal_resource_states': len(a) - len(resource_changes),
            'hero_triangle_delta': hero_triangle_delta,
            'expected_resource_states': len(a) - len(resource_mismatches),
            'resource_mismatches': resource_mismatches,
            'changed_frames': changed, 'unexpected_changed_frames': unexpected,
            'allowed_patterns': allow, 'required_patterns': require,
            'passed': not errors, 'errors': errors,
            'limitation': 'Exact PNG hashes assume comparable render environments; not an aesthetic or FPS score.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--allow-change', action='append', default=[])
    parser.add_argument('--require-change', action='append', default=[])
    parser.add_argument('--hero-triangle-delta', type=int, default=0)
    args = parser.parse_args()
    report = audit(args.baseline, args.candidate, args.allow_change, args.require_change, args.hero_triangle_delta)
    print(json.dumps(report, indent=2))
    return 0 if report['passed'] else 1


if __name__ == '__main__':
    raise SystemExit(main())
