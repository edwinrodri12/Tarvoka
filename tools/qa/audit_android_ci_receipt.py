#!/usr/bin/env python3
"""Cross-check the official CI replay artifact against the seven original ZIPs.

Does not replace or produce CI results. A missing official artifact is a blocker.
This checks receipt consistency, not independent runner attestation.
"""
import argparse
import io
import json
import zipfile
from pathlib import Path

from PIL import Image, ImageChops
from audit_android_suite_bundle import ROLES, audit_suite, inventory, read
from analyze_android_resume_archive import archive_sha, need, sha

MENUS = ('normal', 'offline')
BATTLE_STAGES = ('launch', 'battle-initial', 'battle-first', 'command', 'battle-saved',
                 'battle-resumed', 'battle-second', 'cold-home', 'battle-cold', 'battle-third')
PENDING_STAGES = ('launch', 'battle-initial', 'battle-baseline', 'battle-preview-a',
                  'battle-restaged-a', 'battle-resumed-pending', 'battle-committed-a',
                  'battle-preview-b', 'cold-home', 'battle-cold', 'battle-restaged-b', 'battle-committed-b')
BATTLE_SAVES = {'first': 'first-auto', 'manual': 'first-manual', 'second': 'second-auto', 'third': 'third-auto'}
BATTLE_CHECKS = {'resume-auto': 'first', 'resume-manual': 'manual', 'second-manual': 'manual',
                 'cold-auto': 'second', 'cold-manual': 'manual', 'third-manual': 'manual'}
PENDING_CHECKS = {'baseline-stable': 'baseline', 'selected-a': 'baseline', 'preview-a': 'baseline',
                  'cancel-a': 'baseline', 'restaged-a': 'baseline', 'resumed-a': 'baseline',
                  'committed-a': 'after_a', 'selected-b': 'after_a', 'preview-b': 'after_a',
                  'stopped-pending-b': 'after_a', 'cold-home-stable': 'after_a',
                  'cold-unselected-destination': 'after_a', 'cold-selected-b': 'after_a',
                  'cold-restaged-b': 'after_a', 'committed-b': 'after_b'}
REPORTS = {'replay.json', 'active-battle-normal.json', 'active-battle-offline.json', 'pending-orders.json',
           *(f'{mode}-menu-{gate}.json' for mode in MENUS for gate in ('identity', 'hud-clear'))}


def strict_json(raw):
    def pairs(items):
        result = {}
        for key, value in items:
            need(key not in result, 'Duplicate JSON key: '+key)
            result[key] = value
        return result
    def constant(value):
        raise ValueError('Non-finite JSON constant: '+value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=constant)


def load(z, name):
    return strict_json(read(z, name))


def small(z, name):
    with Image.open(io.BytesIO(read(z, name))) as im:
        need(im.format == 'PNG' and im.size == (2280, 1080), 'Unexpected menu viewport')
        return im.convert('RGB').resize((160, 90), Image.Resampling.BOX)


def delta(a, b):
    return sum(max(pixel) >= 24 for pixel in ImageChops.difference(a, b).getdata()) / 14400


def menu(z, mode):
    home = small(z, 'launch.png')
    cycles = []
    for i in range(1, 4):
        prefix = f'cycle-{i:02d}/'
        cycles.append(dict(resume=sha(read(z, prefix+'resume.png')),
                           settings=sha(read(z, prefix+'settings.png')),
                           returned=sha(read(z, prefix+'return.png')),
                           settings_delta=delta(home, small(z, prefix+'settings.png')),
                           return_delta=delta(home, small(z, prefix+'return.png'))))
    count = sum(n.endswith('-connectivity.txt') for n in z.namelist())
    need(count == (21 if mode == 'offline' else 0), 'Menu network inventory mismatch')
    return dict(pid=read(z, 'launch-pid.txt').decode().strip(),
                relaunch_pid=read(z, 'relaunch-pid.txt').decode().strip(), cycles=cycles,
                offline_snapshots=count)


def digests(z, paths):
    return {key: sha(read(z, 'android/'+name+'.json')) for key, name in paths.items()}


def frames(z, stages):
    result = {}
    for stage in stages:
        prefix = 'android/'+stage
        rows = load(z, prefix+'-trace.json')
        need(isinstance(rows, list) and 2 <= len(rows) <= 25, 'Invalid trace: '+stage)
        digest = sha(read(z, prefix+'.png'))
        need(rows[-1]['evidence']['sha256'] == digest, 'Final PNG/trace mismatch: '+stage)
        result[stage] = dict(sha256=digest, samples=len(rows), delta=rows[-1]['delta'])
    return result


def battle(z, mode, bundle):
    r = load(z, 'android/active-battle-receipt.json')
    saves = digests(z, BATTLE_SAVES)
    checks = digests(z, {name: name for name in BATTLE_CHECKS})
    need(saves == r['saves'] and checks == r['checkpoints'] and all(checks[n] == saves[k] for n,k in BATTLE_CHECKS.items()),
         'Battle save receipt mismatch')
    return dict(schema=1, status='PASS', checkout=bundle['checkout'], apk_sha256=bundle['apk_sha256'],
                reference_sha256=bundle['references']['battle-reference.json'], original_pid=r['original_pid'],
                cold_pid=r['cold_pid'], saves=saves, checkpoints=checks, frames=frames(z, BATTLE_STAGES),
                taps=8, network=dict(mode=mode, offline_snapshots=len(r['network']['snapshots'])),
                focus_samples=len(r['focus']))


def pending(z, bundle):
    r = load(z, 'android/pending-order-receipt.json')
    states = digests(z, {name:name for name in ('baseline','after_a','after_b')})
    checks = digests(z, {name:name for name in PENDING_CHECKS})
    need(states == r['states'] and checks == r['checkpoints'] and all(checks[n] == states[k] for n,k in PENDING_CHECKS.items()),
         'Pending save receipt mismatch')
    return dict(schema=1, status='PASS', apk_sha256=bundle['apk_sha256'],
                reference_sha256=bundle['references']['pending-reference.json'], original_pid=r['original_pid'],
                cold_pid=r['cold_pid'], states=states, checkpoints=len(PENDING_CHECKS), taps=14,
                frames=frames(z, PENDING_STAGES), focus_samples=len(r['focus']))


def expected(artifacts, bundle):
    reports = {}
    replay = dict(status='PASS', checkout=bundle['checkout'], apk_sha256=bundle['apk_sha256'])
    for mode in MENUS:
        with zipfile.ZipFile(artifacts['menu-'+mode]) as z:
            replay[mode] = menu(z, mode)
            for gate in ('identity','hud-clear'):
                raw = read(z, 'menu-'+gate+'.json')
                need(strict_json(raw)['status'] == 'PASS', 'Invalid source visual receipt')
                reports[mode+'-menu-'+gate+'.json'] = raw
        with zipfile.ZipFile(artifacts['battle-'+mode]) as z:
            reports['active-battle-'+mode+'.json'] = battle(z, mode, bundle)
    with zipfile.ZipFile(artifacts['pending']) as z:
        reports['pending-orders.json'] = pending(z, bundle)
    reports['replay.json'] = replay
    return reports


def compare_receipts(z, reports):
    names = inventory(z)
    need(set(names) == set(reports) == REPORTS and z.testzip() is None, 'Incomplete or invalid CI receipt inventory')
    for name, wanted in reports.items():
        raw = read(z, name)
        if isinstance(wanted, bytes):
            need(raw == wanted, 'CI visual receipt differs: '+name)
        else:
            got = strict_json(raw)
            # Scope is descriptive only, but must explicitly remain a string.
            need(isinstance(got, dict) and isinstance(got.pop('scope', None), str), 'Missing CI scope: '+name)
            need(json.dumps(got, sort_keys=True, allow_nan=False) == json.dumps(wanted, sort_keys=True, allow_nan=False),
                 'CI replay differs: '+name)
    return {name: sha(read(z,name)) for name in sorted(names)}


def audit(apk, artifacts, ci):
    bundle = audit_suite(apk, artifacts)
    need(Path(ci).resolve() not in {Path(p).resolve() for p in [apk, *artifacts.values()]}, 'CI artifact path reused')
    reports = expected(artifacts, bundle)
    with zipfile.ZipFile(ci) as z:
        matched = compare_receipts(z, reports)
    return dict(schema=1, status='PASS', checkout=bundle['checkout'], apk_sha256=bundle['apk_sha256'],
                ci_archive_sha256=archive_sha(Path(ci)), source_archives=bundle['archives'],
                matched_reports=matched, scope='CI receipt consistency only; verify official workflow conclusion separately')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk', type=Path)
    p.add_argument('--ci', type=Path, required=True)
    for role in ROLES:
        p.add_argument('--'+role, required=True, type=Path)
    args = vars(p.parse_args())
    try:
        print(json.dumps(audit(args['apk'], {r:args[r.replace('-','_')] for r in ROLES}, args['ci']), indent=2))
    except (OSError, ValueError, KeyError, TypeError, IndexError, zipfile.BadZipFile) as exc:
        p.exit(1, 'CI receipt audit failed: '+str(exc)+'\n')


if __name__ == '__main__':
    main()
