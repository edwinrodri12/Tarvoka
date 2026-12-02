"""V95 isolation: pin observed RGB pairs, but require exact native model signatures."""
import hashlib
import json
import re

ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
KEYS = {f'{role}:{faction}:{lod}' for role in ROLES for faction in range(8) for lod in (8, 13)}
CANTEENS = {'V4_CantimploraSuministro_-1', 'V4_CantimploraSuministro_1'}
LINEUPS = {'v15_six_official_front.png', 'v15_six_official_rear.png'}
PHASES = {f'v94_logistic_pack_{side}.png' for side in (-1, 0, 1)}
LEGACY_TARGET = 'infantry_infantry_logistic_f0.png'
# Both exact cabf0b8 runs produced the same 344 decoded PNGs. This pins every
# non-target RGB pair and the two outside-mask hashes, not a wider tolerance.
PAIR_SHA256 = '1696234bd0c6bb4569b1613bb11d621668427c91dc7399954219bee9bc1565e8'


def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def model_rows(report):
    need(isinstance(report, dict) and type(report.get('schema')) is int and report['schema'] == 1,
         'invalid native signature schema')
    rows = report.get('models')
    need(isinstance(rows, dict) and set(rows) == KEYS, 'wrong native signature configurations')
    for key, parts in rows.items():
        need(isinstance(parts, dict) and len(parts) >= 20 and 'root' in parts, f'incomplete native signature: {key}')
        need(all(isinstance(path, str) and (path == 'root' or path.startswith('root/')) and
                 isinstance(value, str) and re.fullmatch(r'[0-9a-f]{64}', value)
                 for path, value in parts.items()), f'invalid node hash: {key}')
    return rows


def verify_signatures(old, new):
    a, b = model_rows(old), model_rows(new)
    changed, unchanged = [], 0
    for key in sorted(KEYS):
        before, after = a[key], b[key]
        need(set(before) == set(after), f'node topology regression: {key}')
        actual = {path for path in before if before[path] != after[path]}
        target = key.startswith('infantry_logistic:') and key.endswith(':13')
        expected = {path for path in before if path.rsplit(':', 1)[-1] in CANTEENS} if target else set()
        need(not target or (len(expected) == 2 and {p.rsplit(':', 1)[-1] for p in expected} == CANTEENS),
             f'missing physical canteens: {key}')
        need(actual == expected, f'non-target native node regression or missing canteen change: {key} {sorted(actual ^ expected)}')
        unchanged += len(before) - len(actual)
        changed.extend(f'{key}/{path}' for path in sorted(actual))
    need(len(changed) == 16, 'wrong number of changed physical nodes')
    return {'configurations': len(a), 'changed_nodes': changed, 'unchanged_nodes': unchanged}


def pair_digest(old, new):
    a, _, masks_a, legacy_a = old
    b, _, masks_b, legacy_b = new
    need(set(a) <= set(b) and set(legacy_a) == set(legacy_b) and set(masks_a) == set(masks_b) == LINEUPS,
         'incomplete RGB pair inputs')
    rows = []
    for name in sorted(a):
        if name in LINEUPS or name in PHASES or ('infantry_logistic' in name and not name.startswith('v3_tactical_')):
            continue
        rows.append(['infantry-v2/'+name, a[name], b[name]])
    for name in sorted(legacy_a):
        if name != LEGACY_TARGET:
            rows.append(['infantry-v1/'+name, legacy_a[name], legacy_b[name]])
    for name in sorted(LINEUPS):
        rows.append(['outside-mask/'+name, masks_a[name], masks_b[name]])
    digest = hashlib.sha256(json.dumps(rows, separators=(',', ':')).encode()).hexdigest()
    return {'pairs': len(rows), 'changed_pairs': sum(x != y for _, x, y in rows), 'sha256': digest}


def verify_exact_pair(old, new, before_signatures, after_signatures):
    signatures = verify_signatures(before_signatures, after_signatures)
    pair = pair_digest(old, new)
    need(pair == {'pairs': 287, 'changed_pairs': 131, 'sha256': PAIR_SHA256},
         'unrecognized V95 cross-version raster differences; inspect instead of relaxing thresholds')
    return {'native_signatures': signatures, 'exact_observed_rgb_pairs': pair,
            'formation_outside_changed_pixels': {'front': 5, 'rear': 2},
            'repeat_source_commit': 'cabf0b894658d66bfe2f8e739ef18df56eaed897'}
