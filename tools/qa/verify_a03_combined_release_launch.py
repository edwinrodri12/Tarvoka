#!/usr/bin/env python3
"""Require exact successful upstream QA runs before the staged ARM64 export.
Metadata only: not a production, artifact-byte, acoustic or device certification.
"""
import argparse
from copy import deepcopy
import json
import os
from pathlib import Path
import re
import subprocess

REPO = 'edwinrodri12/Tarvoka'
SOURCE = '679469dcbda69d2283c9caacd43c99ef975d5963'
TREE = '87e559e15b0ef9bf9f6ddcabefb79c48d3133c3e'
GATES = {
    'native': (49477014495, '28dbd5c5cff35891a7b4e906e73173664ac0808e',
               'TARVOKA exact A03 mobile audio native composition', ('native',),
               ('a03-mobile-audio-native-composition',)),
    'atlas': (49474813936, 'fe9cac1f757515ac762057a82db0961fa5295824',
              'TARVOKA imported atlas parity and stale texture denial', ('native',),
              ('atlas-prebuilt-parity',)),
    'x86': (49478038053, '45f708d11fbf0140e82a5889db3f9466a35a0ce7',
            'TARVOKA exact A03 mobile audio API36 packaging and runtime QA', ('build', 'runtime'),
            ('a03-mobile-audio-api36-immutable-apk', 'a03-mobile-audio-api36-build-evidence',
             'a03-mobile-audio-api36-runtime-evidence')),
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def expected_launch():
    return dict(schema=1, source_commit=SOURCE, source_tree=TREE,
                runs={name: row[0] for name, row in GATES.items()})


def verify(launch, get):
    require(launch == expected_launch(), 'unreviewed launch identity')
    results = {}
    base = 'repos/' + REPO + '/actions/'
    for label, (run_id, head, name, jobs, artifacts) in GATES.items():
        run = get(base + 'runs/' + str(run_id))
        require(run['id'] == run_id and run['head_sha'] == head and run['name'] == name
                and run['repository']['full_name'].lower() == REPO.lower()
                and run['event'] == 'push' and run['status'] == 'completed'
                and run['conclusion'] == 'success', label + ': run identity or status')
        data = get(base + f'runs/{run_id}/jobs?filter=latest&per_page=100')
        rows = data['jobs']
        require(data['total_count'] == len(rows) == len(jobs)
                and {r['name'] for r in rows} == set(jobs), label + ': job roster')
        require(all(r['run_id'] == run_id and r['head_sha'] == head and
                    r['run_attempt'] == run['run_attempt'] and r['status'] == 'completed' and r['conclusion'] == 'success'
                    for r in rows), label + ': incomplete job')
        data = get(base + f'runs/{run_id}/artifacts?per_page=100')
        rows = data['artifacts']
        require(data['total_count'] == len(rows) and len({r['name'] for r in rows}) == len(rows),
                label + ': incomplete or duplicate artifacts')
        by_name = {r['name']: r for r in rows}
        require(set(artifacts) <= set(by_name), label + ': missing evidence')
        selected = []
        for artifact in artifacts:
            a = by_name[artifact]
            require(type(a['id']) is int and a['id'] > 0 and a['expired'] is False
                    and a['size_in_bytes'] > 0 and a['workflow_run']['id'] == run_id
                    and a['workflow_run']['head_sha'] == head
                    and a['workflow_run']['repository_id'] == run['repository']['id']
                    and re.fullmatch(r'sha256:[0-9a-f]{64}', a['digest']), label + ': invalid artifact')
            selected.append(dict(id=a['id'], name=artifact, digest=a['digest'], size=a['size_in_bytes']))
        require(len({a['id'] for a in selected}) == len(selected), label + ': duplicate artifact id')
        results[label] = dict(run_id=run_id, head_sha=head, jobs=list(jobs), artifacts=selected)
    return dict(status='PASS_UPSTREAM_METADATA_ONLY', source_commit=SOURCE, source_tree=TREE,
                gates=results, artifact_bytes_verified=False, physical_device_certified=False,
                production_approved=False)


def fixture():
    data = {}
    base = 'repos/' + REPO + '/actions/'
    for run_id, head, name, jobs, artifacts in GATES.values():
        run = base + 'runs/' + str(run_id)
        data[run] = dict(id=run_id, head_sha=head, name=name, repository=dict(full_name=REPO, id=123),
                         run_attempt=1, event='push', status='completed', conclusion='success')
        data[run + '/jobs?filter=latest&per_page=100'] = dict(total_count=len(jobs), jobs=[
            dict(name=n, run_id=run_id, head_sha=head, run_attempt=1, status='completed', conclusion='success') for n in jobs])
        data[run + '/artifacts?per_page=100'] = dict(total_count=len(artifacts), artifacts=[
            dict(id=run_id*10+i, name=n, expired=False, size_in_bytes=5, workflow_run=dict(id=run_id, head_sha=head, repository_id=123),
                 digest='sha256:'+'a'*64) for i,n in enumerate(artifacts)])
    return data


def self_test():
    data = fixture()
    require(verify(expected_launch(), data.__getitem__)['status'] == 'PASS_UPSTREAM_METADATA_ONLY', 'positive fixture')
    run = 'repos/' + REPO + '/actions/runs/' + str(GATES['x86'][0])
    mutations = [
        lambda d,l: l.update(source_commit='0'*40),
        lambda d,l: l['runs'].update(atlas=1),
        lambda d,l: d[run].update(head_sha='0'*40),
        lambda d,l: d[run].update(conclusion='failure'),
        lambda d,l: d[run+'/jobs?filter=latest&per_page=100']['jobs'][1].update(conclusion='cancelled'),
        lambda d,l: d[run+'/jobs?filter=latest&per_page=100']['jobs'][1].update(name='other'),
        lambda d,l: d[run+'/artifacts?per_page=100']['artifacts'][0].update(expired=True),
        lambda d,l: d[run+'/artifacts?per_page=100']['artifacts'][0].update(digest='not-a-digest'),
        lambda d,l: d[run+'/artifacts?per_page=100']['artifacts'][0]['workflow_run'].update(id=1),
        lambda d,l: d[run+'/artifacts?per_page=100']['artifacts'].pop(),
        lambda d,l: d[run+'/jobs?filter=latest&per_page=100']['jobs'][1].update(run_attempt=2),
        lambda d,l: d[run+'/artifacts?per_page=100']['artifacts'][0]['workflow_run'].update(head_sha='0'*40),
    ]
    for mutate in mutations:
        d,l = deepcopy(data), expected_launch()
        mutate(d,l)
        try:
            verify(l, d.__getitem__)
        except ValueError:
            continue
        raise RuntimeError('accepted altered launch or metadata')
    print('PASS exact three-run upstream gate; twelve mutations rejected')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--self-test', action='store_true')
    parser.add_argument('--launch', type=Path)
    parser.add_argument('--output', type=Path)
    a = parser.parse_args()
    if a.self_test:
        self_test()
    else:
        require(a.launch is not None and a.output is not None, 'launch and output required')
        require(os.environ.get('GITHUB_REPOSITORY', '').lower() == REPO.lower(), 'wrong repository')
        get = lambda path: json.loads(subprocess.check_output(['gh', 'api', path]))
        result = verify(json.loads(a.launch.read_text()), get)
        a.output.parent.mkdir(parents=True, exist_ok=True)
        a.output.write_text(json.dumps(result, indent=2, sort_keys=True)+'\n')
        print(result['status'])
