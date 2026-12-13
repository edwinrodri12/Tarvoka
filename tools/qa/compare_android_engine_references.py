#!/usr/bin/env python3
"""Compare fixed desktop tactical references across engine versions.

Exact game-state data and physical rounded tap pixels must match. A change
is evidence for investigation, not proof of a device regression.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path

SPECS = {
    'battle-reference.json': (('initial','after_first','after_second','after_third'),
        ('home','end_initial','menu_after_first','save','resume','end_after_first','home_relaunch','end_relaunch')),
    'pending-reference.json': (('baseline','after_a','after_b'),
        ('cancel_a','confirm_a','confirm_b','end_initial','home','home_cold','preview_a','preview_b','restage_a','restage_b','select_a','select_b','select_b_cold','unselected_b_dest')),
}


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def strict(raw):
    def pairs(items):
        out = {}
        for k,v in items:
            need(k not in out, 'Duplicate reference key: '+k)
            out[k] = v
        return out
    def bad(v):
        raise ValueError('Nonfinite reference value: '+v)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=bad)


def canonical(v):
    return json.dumps(v, sort_keys=True, ensure_ascii=False, allow_nan=False, separators=(',',':'))


def pixels(point):
    need(isinstance(point,list) and len(point)==2 and all(type(v) in (int,float) and 0<=v<1 and math.isfinite(v) for v in point), 'Invalid normalized point')
    result = [round(point[0]*2280), round(point[1]*1080)]
    need(0<=result[0]<2280 and 0<=result[1]<1080, 'Tap outside viewport')
    return result


def compare(name, old, new):
    states, point_names = SPECS[name]
    a,b = strict(old),strict(new)
    for ref in (a,b):
        need(set(ref)=={'schema','canvas','physical','points',*states}, 'Unexpected reference fields: '+name)
        need(type(ref['schema']) is int and ref['schema']==1 and canonical(ref['canvas'])=='[1520,720]' and canonical(ref['physical'])=='[2280,1080]', 'Reference viewport/schema mismatch')
        need(set(ref['points'])==set(point_names), 'Reference point inventory mismatch')
        need(all(isinstance(ref[k],dict) for k in states), 'Missing state objects')
    mismatches = [s for s in states if canonical(a[s])!=canonical(b[s])]
    point_diffs = {p:dict(old=pixels(a['points'][p]),new=pixels(b['points'][p])) for p in point_names if pixels(a['points'][p])!=pixels(b['points'][p])}
    return dict(status='PASS' if not mismatches and not point_diffs else 'FAIL',
                baseline_sha256=hashlib.sha256(old).hexdigest(), candidate_sha256=hashlib.sha256(new).hexdigest(),
                exact_bytes=old==new, state_count=len(states), tap_count=len(point_names),
                state_mismatches=mismatches, tap_mismatches=point_diffs,
                normalized_coordinates_differ=[p for p in point_names if canonical(a['points'][p])!=canonical(b['points'][p])])


def audit(baseline, candidate):
    rows={n:compare(n,(baseline/n).read_bytes(),(candidate/n).read_bytes()) for n in SPECS}
    return dict(schema=1,status='PASS' if all(r['status']=='PASS' for r in rows.values()) else 'FAIL',references=rows,
                scope='Desktop reference parity only; Android GPU, touch, device and commercial certification separate')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('baseline',type=Path);p.add_argument('candidate',type=Path);a=p.parse_args()
    try:
        result=audit(a.baseline,a.candidate)
        print(json.dumps(result,indent=2))
        return 0 if result['status']=='PASS' else 1
    except (OSError,ValueError,KeyError,TypeError) as exc:
        p.exit(2,'Engine reference audit failed: '+str(exc)+'\n')


if __name__=='__main__':raise SystemExit(main())
