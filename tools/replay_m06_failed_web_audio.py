#!/usr/bin/env python3
"""Replay the archived partial M06 browser evidence; never approve release."""
import argparse, hashlib, json, math, zipfile
from pathlib import Path

ARCHIVE_SHA = 'bc926f176cdf782c010a1e5343dd4ce7190b0f3c5bf2a801d68dd78e31aa6920'
EXPECTED = {'move-active': True, 'move-paused': False, 'move-resumed': True,
            'move-complete': False, 'attack-active': True}

def need(ok, message):
    if not ok:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def summarize(raw, audible):
    need(raw['schema'] == 2 and raw['mode'] == 'worklet' and not raw['overflow'] and raw['errors'] == [], 'invalid worklet capture')
    need(0 < raw['taps'] <= 64 and any(c['state'] == 'running' and c['rate'] >= 8000 for c in raw['contexts']), 'inactive destination')
    samples = raw['samples']
    need(len(samples) >= 8 and samples[-1]['ms'] - samples[0]['ms'] >= 100, 'insufficient capture')
    for i, s in enumerate(samples):
        need(all(math.isfinite(s[k]) for k in ('ms', 'peak', 'rms')) and 0 <= s['rms'] <= s['peak'] + 1e-7 and s['peak'] >= 0 and type(s['runningTaps']) is int and 0 <= s['runningTaps'] <= 64 and (s['runningTaps'] > 0 or s['peak'] == s['rms'] == 0), 'invalid sample')
        need(i == 0 or s['ms'] > samples[i-1]['ms'], 'nonmonotonic sample time')
    count = sum(s['runningTaps'] > 0 and s['peak'] >= .003 and s['rms'] >= .0003 for s in samples)
    active = sum(s['runningTaps'] > 0 for s in samples)
    need(count >= 2 if audible else count == 0 and active == len(samples), 'wrong signal state')
    return {'samples': len(samples), 'signal_samples': count, 'active_samples': active, 'duration_ms': samples[-1]['ms'] - samples[0]['ms'], 'peak': max(s['peak'] for s in samples), 'rms': max(s['rms'] for s in samples)}

def replay(archive):
    need(sha(archive.read_bytes()) == ARCHIVE_SHA, 'archive identity mismatch')
    with zipfile.ZipFile(archive) as z:
        names = z.namelist()
        need(len(names) == len(set(names)), 'duplicate archive names')
        need(set(n for n in names if '-pause-audio-' in n) == {'m06-pause-audio-'+k+'.json' for k in EXPECTED}, 'unexpected capture inventory')
        need('receipt.json' not in names, 'partial archive cannot contain complete receipt')
        failure = json.loads(z.read('m06-failure.json'))
        s = failure['snapshot']
        need(failure['error'].endswith('pause missed active interval attack') and failure['errors'] == [], 'unexpected failure')
        need(s['native_viewport'] is True and s['same_selector'] is True and s['role'] == 'submarine' and s['revision'] == '1.5.8' and s['active_kind'] == 'attack' and s['paused'] is True and s['playing'] is False and s['attack'] is True and .97 <= s['phase'] < 1 and s['playback_id'] == 2 and s['completed_id'] == 1 and s['stage'] == 0, 'wrong failure state')
        trace = failure['trace']
        need(len(trace) == 5 and [t['key'] for t in trace] == ['m06_move']*3 + ['m06_attack']*2, 'wrong action inventory')
        for i, t in enumerate(trace):
            need(t['alias'] == 'm06' and t['touch'] is False and t['result'] == 'confirmed' and t['before'] == i and t['after'] == {'serial': i+1, 'action': t['key']} and t['stage'] == 0 and t['lod'] == 13, 'wrong native gesture')
        need(s['last'] == trace[-1]['after'], 'failure snapshot not bound to final gesture')
        results = {}
        for label, audible in EXPECTED.items():
            b = z.read('m06-pause-audio-'+label+'.json')
            results[label] = {'sha256': sha(b), **summarize(json.loads(b), audible)}
        return {'status': 'PASS_PARTIAL_ARCHIVE_REPLAY_ONLY', 'run_id': 49421580545, 'artifact_id': 16835316745, 'archive_sha256': ARCHIVE_SHA, 'failure_phase': s['phase'], 'playback_id': s['playback_id'], 'confirmed_gestures': len(trace), 'windows': results, 'full_browser_pass': False, 'release_approved': False, 'physical_audio_tested': False}

def self_test(archive):
    import copy, tempfile
    report = replay(archive)
    need(report['full_browser_pass'] is False and report['release_approved'] is False, 'partial proof must not approve release')
    with zipfile.ZipFile(archive) as z:
        active = json.loads(z.read('m06-pause-audio-move-active.json'))
        quiet = json.loads(z.read('m06-pause-audio-move-paused.json'))
    cases = []
    for key, value in [('mode', 'inactive'), ('overflow', True), ('errors', ['probe error']), ('taps', 0)]:
        x = copy.deepcopy(active)
        x[key] = value
        cases.append((x, True))
    for key, value in [('ms', -1), ('peak', -1), ('rms', 999), ('runningTaps', 0.5)]:
        x = copy.deepcopy(active)
        x['samples'][1][key] = value
        cases.append((x, True))
    cases.extend([(quiet, True), (active, False)])
    for x, audible in cases:
        try:
            summarize(x, audible)
        except ValueError:
            continue
        raise AssertionError('mutated capture accepted')
    with tempfile.TemporaryDirectory() as tmp:
        bad = Path(tmp) / 'mutated.zip'
        bad.write_bytes(archive.read_bytes() + b'changed')
        try:
            replay(bad)
        except ValueError as e:
            need(str(e) == 'archive identity mismatch', 'wrong archive rejection')
        else:
            raise AssertionError('mutated archive accepted')
    return {'status': 'PASS_REAL_ARCHIVE_REPLAY_SELF_TEST', 'real_windows': len(report['windows']), 'rejected_mutations': len(cases) + 1, 'release_approved': False}

if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--output', type=Path)
    p.add_argument('--self-test', action='store_true')
    a = p.parse_args()
    result = json.dumps(self_test(a.archive) if a.self_test else replay(a.archive), indent=2) + '\n'
    if a.output:
        a.output.write_text(result)
    print(result, end='')
