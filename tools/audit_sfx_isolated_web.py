#!/usr/bin/env python3
"""Independently replay an archived isolated real Web mixer receipt.
No browser or audio API is called. This checks captured Worklet observations,
native acknowledgements and bundle identity, not physical acoustic output.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import zipfile

# (native action, expected signal, effects muted, ambience muted, new cue count)
CASES = [
    ('start_fx', True, False, False, 1),
    ('mute_fx', False, True, False, 0),
    ('start_fx', False, True, False, 0),
    ('start_env', True, True, False, 0),
    ('mute_env', False, True, True, 0),
    ('restore_env', False, True, False, 0),
    ('start_env', True, True, False, 0),
    ('stop', False, True, False, 0),
    ('restore_fx', False, False, False, 0),
    ('start_fx', True, False, False, 1),
    ('stop', False, False, False, 0),
    ('start_other', True, False, False, 0),
    ('stop', False, False, False, 0),
]
BURSTS = {'burst8': 8, 'burst16': 16, 'burst_staggered': 8}
for action, count in BURSTS.items():
    CASES.extend([(action, True, False, False, count),
                  ('stop-after-' + action, False, False, False, 0)])


def require(ok, label):
    if not ok:
        raise ValueError(label)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def summarize(raw):
    require(raw['schema'] == 2 and raw['mode'] == 'worklet' and raw['errors'] == [] and raw['overflow'] is False,
            'not a valid Worklet observation')
    require(type(raw['taps']) is int and 0 < raw['taps'] <= 64 and
            len(raw['contexts']) == 1 and raw['contexts'][0]['state'] == 'running' and raw['contexts'][0]['rate'] >= 8000,
            'inactive destination')
    samples = raw['samples']
    require(8 <= len(samples) <= 6000, 'invalid sample count')
    last = -math.inf
    for s in samples:
        require(all(math.isfinite(s[k]) for k in ('ms', 'peak', 'rms')) and s['ms'] > last and
                0 <= s['rms'] <= s['peak'] + 1e-7 and s['runningTaps'] == 1,
                'invalid or interrupted destination sample')
        last = s['ms']
    require(samples[-1]['ms'] - samples[0]['ms'] >= 100, 'short observation')
    return dict(sample_count=len(samples), observed_samples=len(samples),
                signal_samples=sum(s['peak'] >= .003 and s['rms'] >= .0003 for s in samples),
                peak=max(s['peak'] for s in samples), rms=max(s['rms'] for s in samples),
                contexts=raw['contexts'], taps=raw['taps'])


def audit(path, expected_source, expected_bundle, reference):
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), 'duplicate ZIP entry')
        require(z.testzip() is None, 'archive CRC failed')
        def read(name):
            return z.read(name)
        def obj(name):
            return json.loads(read(name))
        receipt = obj('evidence/receipt.json')
        require(receipt['status'] == 'PASS' and receipt['source_commit'] == expected_source and
                read('evidence/source-commit.txt').decode().strip() == expected_source,
                'wrong source revision')
        require(receipt['bundle_sha256'] == expected_bundle and sha(read('site/index.pck')) == expected_bundle,
                'wrong exact PCK')
        listed = set()
        for line in read('evidence/site.sha256').decode().splitlines():
            digest, name = line.split('  ', 1)
            require(name.startswith('site/') and name not in listed and sha(read(name)) == digest,
                    'site hash/inventory mismatch')
            listed.add(name)
        require(listed == {n for n in names if n.startswith('site/') and not n.endswith('/')}, 'unlisted site entry')
        pack = obj('evidence/pack.json')
        require(pack['count'] == reference['count'] == 67 and pack['loops'] == 18 and
                pack['pcm_bytes'] == reference['pcm_bytes'] == 3352912 and pack['reference_comparison'] is True and
                pack['pcm_identity_sha256'] == reference['identity_sha256'], 'pinned PCM mismatch')
        views = receipt['reports']
        require([(v['name'], v['width'], v['height'], v['touch']) for v in views] ==
                [('desktop',640,480,False), ('touch',800,600,True)], 'unexpected views')
        results = []
        used = set()
        for v in views:
            rows = v['rows']
            require(len(rows) == len(CASES), 'window count mismatch')
            previous_started = 1  # one measured real unlock, then stop
            unlock = summarize(obj('evidence/'+v['name']+'-unlock.json'))
            require(unlock['signal_samples'] >= 2, 'no first gesture signal')
            for i,(row,case) in enumerate(zip(rows, CASES)):
                action, signal, fx, env, added = case
                s = row['state']
                require(row['action'] == action and row['expected_signal'] is signal and s['serial'] == i+3 and s['ok'] is True and
                        s['action'] == ('stop' if action.startswith('stop-after-') else action), 'native serial/action mismatch')
                require(s['fx_muted'] is fx and s['env_muted'] is env and s['master_index'] == 0 and
                        s['master_unchanged'] and s['prior_unchanged'] and s['prior'] == s['initial'] and
                        s['effects'] == s['initial']+1 and s['ambience'] == s['initial']+2 and
                        s['count'] == s['initial']+3 and s['fx_route'] == s['env_route'] == 'Master', 'bus contract mismatch')
                require(len(s['started']) == previous_started+added, 'native cue count mismatch')
                previous_started = len(s['started'])
                if action in BURSTS:
                    require(s['burst_count'] == s['managed_count'] == BURSTS[action] and s['burst_complete'] == s['serial'], 'burst inventory mismatch')
                if action == 'stop' or action.startswith('stop-after-'):
                    require(s['managed_count'] == 0, 'old reservation after stop')
                name = row['filename']
                require(name.startswith(v['name']+'-') and '/' not in name and name not in used, 'invalid raw observation name')
                used.add(name)
                raw = read('evidence/'+name)
                require(sha(raw) == row['sha256'], 'raw observation digest differs')
                summary = summarize(json.loads(raw))
                require(summary == row['summary'], 'independent summary mismatch')
                if signal:
                    require(summary['signal_samples'] >= 2, 'no sustained signal')
                else:
                    require(summary['peak'] == summary['rms'] == summary['signal_samples'] == 0, 'residual signal')
                if action in BURSTS:
                    require(summary['peak'] <= .90, 'actual destination headroom exceeded')
                results.append(dict(view=v['name'], action=action, serial=s['serial'], sha256=row['sha256'], **summary))
        return dict(status='PASS_CAPTURE_INTEGRITY', source_commit=expected_source, bundle_sha256=expected_bundle,
                    site_files=len(listed), windows=len(results), observations=sum(r['sample_count'] for r in results),
                    burst_peak=max(r['peak'] for r in results if r['action'] in BURSTS),
                    exact_quiet_windows=sum(r['peak']==0 for r in results), rows=results)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--source', required=True)
    p.add_argument('--bundle', required=True)
    p.add_argument('--reference', type=Path, required=True)
    p.add_argument('--output', type=Path, required=True)
    args = p.parse_args()
    ref = json.loads(args.reference.read_text())
    result = audit(args.archive,args.source,args.bundle,ref)
    with args.output.open('x') as f:
        json.dump(result,f,indent=2)
        f.write('\n')
    print('PASS isolated Web archive:', result['windows'], 'windows,', result['observations'], 'Worklet observations, peak', result['burst_peak'])


if __name__ == '__main__':
    main()
