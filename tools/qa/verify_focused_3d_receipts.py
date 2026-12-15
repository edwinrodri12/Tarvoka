#!/usr/bin/env python3
"""Authenticate the exact focused native regression before broader QA.

This is desktop evidence only. It cannot authorize an APK or physical test.
"""
import argparse
import datetime as dt
import hashlib
import json
from pathlib import Path
import re
import stat
import subprocess
import zipfile

REPO = 'edwinrodri12/Tarvoka'
REPO_ID = 1450879714
RUN = 49499155118
HEAD = '22a4b6c48a70730ef085b3e2123b23a463b4b72c'
BRANCH = 'qa/audit-3d-receipt-identity-20261215'
WORKFLOW = 'TARVOKA distinct 3D and command measured receipts'
SOURCE = '0e987317515f89b6460c8a0ea43274913d74159d'
TREE = '69866b2dcd5c69d63b84687a8e5938a62bd54672'
ARTIFACT = '3d-receipt-identity-desktop-regression-only'
LIMIT = 64 * 1024 * 1024
TESTS = {
    'test_android_3d_safe_receipt_identity': 'PASS distinct 2D/3D safe HUD and measured command overlay lifecycle',
    'test_mobile_safe_viewport_rebase': 'PASS real HUD viewport resize recovers native measurements without changing battle or saves',
    'test_mobile_safe_menu_content': 'PASS safe menu geometry is idempotent, rejects invalid bounds, restores styles and leaves battle authority unchanged',
    'test_mobile_safe_embedded_dialogs': 'PASS embedded dialog geometry does not change battle or saved profile authority',
    'test_mobile_safe_inspection_layout': 'PASS live 3D inspection cards and camera shortcuts fit safe rect without resizing map or changing battle',
}
FILES = {'source_commit.txt', 'source_tree.txt', 'harness_commit.txt', 'host-tests.log',
         'host-tests-optimized.log', 'engine-version.txt', 'import.log', 'bake.log',
         'atlas.log', 'reimport.log', 'results.tsv', 'limits.txt'} | {x+'.log' for x in TESTS}
FAIL = re.compile(r'SCRIPT ERROR:|Parse Error:|Import failed|Assertion failed', re.I)


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def timestamp(raw):
    need(isinstance(raw, str), 'Missing timestamp')
    value = dt.datetime.fromisoformat(raw.replace('Z', '+00:00'))
    need(value.tzinfo is not None, 'Timestamp missing offset')
    return value


def metadata(run, jobs, artifacts):
    need(run['repository']['id'] == REPO_ID and run['repository']['full_name'].lower() == REPO.lower(), 'Wrong repository')
    need(run['id'] == RUN and run['head_sha'] == HEAD and run['head_branch'] == BRANCH and run['name'] == WORKFLOW and run['event'] == 'push' and run['status'] == 'completed' and run['conclusion'] == 'success', 'Focused native run is not successful on exact source')
    need(type(run['run_attempt']) is int and run['run_attempt'] > 0, 'Wrong run attempt')
    need(jobs['total_count'] == len(jobs['jobs']) == 1, 'Wrong focused job roster')
    job = jobs['jobs'][0]
    need(job['name'] == 'native' and job['run_id'] == RUN and job['head_sha'] == HEAD and job['run_attempt'] == run['run_attempt'] and job['status'] == 'completed' and job['conclusion'] == 'success' and type(job['id']) is int and job['id'] > 0, 'Wrong focused job')
    need(artifacts['total_count'] == len(artifacts['artifacts']) == 1, 'Wrong focused artifact roster')
    a = artifacts['artifacts'][0]; origin = a['workflow_run']
    need(a['name'] == ARTIFACT and a['expired'] is False and origin['id'] == RUN and origin['repository_id'] == REPO_ID and origin['head_sha'] == HEAD, 'Wrong focused artifact origin')
    need(timestamp(job['started_at']) <= timestamp(a['created_at']) <= timestamp(job['completed_at']), 'Artifact from another attempt or job')
    need(type(a['id']) is int and a['id'] > 0 and type(a['size_in_bytes']) is int and 0 < a['size_in_bytes'] <= LIMIT and isinstance(a['digest'], str) and re.fullmatch(r'sha256:[0-9a-f]{64}', a['digest']), 'Invalid focused archive identity')
    return {'artifact_id':a['id'], 'archive_size':a['size_in_bytes'], 'archive_sha256':a['digest'][7:], 'run_id':RUN, 'harness_commit':HEAD, 'job_id':job['id'], 'run_attempt':run['run_attempt']}


def verify(path, identity):
    path = Path(path)
    need(path.stat().st_size == identity['archive_size'] <= LIMIT, 'Focused archive size mismatch')
    need(hashlib.sha256(path.read_bytes()).hexdigest() == identity['archive_sha256'], 'Focused archive digest mismatch')
    with zipfile.ZipFile(path) as z:
        rows = z.infolist(); names = [r.filename for r in rows]
        need(len(names) == len(FILES) and set(names) == FILES, 'Wrong focused archive inventory')
        need(sum(r.file_size for r in rows) <= LIMIT and all(0 < r.file_size <= LIMIT and not r.is_dir() and not r.flag_bits & 1 and stat.S_IFMT(r.external_attr >> 16) in (0,stat.S_IFREG) for r in rows), 'Unsafe focused ZIP member')
        need(z.testzip() is None, 'Focused ZIP CRC mismatch')
        raw = {name:z.read(name) for name in FILES}
    logs = {name:value.decode('utf-8', errors='strict') for name,value in raw.items()}
    for name,expected in [('source_commit.txt',SOURCE),('source_tree.txt',TREE),('harness_commit.txt',HEAD),('engine-version.txt','4.3.stable.official.77dcf97d8')]:
        need(logs[name].splitlines() == [expected], 'Wrong identity: '+name)
    need(not any(FAIL.search(v) for k,v in logs.items() if k.endswith('.log')), 'Engine error in focused evidence')
    def receipt(name, pattern):
        need(sum(re.fullmatch(pattern,l) is not None for l in logs[name].splitlines()) == 1, 'Missing or duplicate receipt: '+name)
    for key,pattern in TESTS.items():receipt(key+'.log',re.escape(pattern))
    need(len(logs['results.tsv'].splitlines()) == len(TESTS) and set(logs['results.tsv'].splitlines()) == {'PASS\t'+k for k in TESTS}, 'Wrong five-suite roster')
    for name in ('host-tests.log','host-tests-optimized.log'):
        receipt(name,r'Ran 4 tests in [0-9.]+s');receipt(name,r'OK')
    receipt('bake.log',re.escape('PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes'))
    receipt('atlas.log',r'PASS TARVOKA atlas 32 x 4 = 128 real raster frames at \(768, 1536\); sha256 [0-9a-f]{64}')
    need(logs['limits.txt'].strip() == 'Desktop native receipt regression only; no Android runtime, visual, physical or production approval', 'Unsupported focused scope')
    return dict(identity, status='FOCUSED_NATIVE_RECEIPT_EVIDENCE_ONLY',source_commit=SOURCE,source_tree=TREE,suites=5,
                evidence_sha256={name:hashlib.sha256(value).hexdigest() for name,value in sorted(raw.items())},
                runtime_approved=False,visual_approved=False,physical_device_approved=False,production_approved=False)


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--out',type=Path,required=True);args=p.parse_args()
    args.out.mkdir(parents=True,exist_ok=False)
    def gh(path):
        return json.loads(subprocess.check_output(['gh','api','repos/'+REPO+'/actions/'+path],timeout=120))
    run=gh(f'runs/{RUN}');jobs=gh(f'runs/{RUN}/jobs?filter=latest&per_page=100');artifacts=gh(f'runs/{RUN}/artifacts?per_page=100')
    identity=metadata(run,jobs,artifacts)
    path=args.out/'focused.zip'
    with path.open('xb') as f:
        subprocess.check_call(['gh','api',f'repos/{REPO}/actions/artifacts/{identity["artifact_id"]}/zip'],stdout=f,timeout=180)
    proof=verify(path,identity)
    (args.out/'focused-proof.json').write_text(json.dumps(proof,sort_keys=True,indent=2)+'\n')
    print(proof['status'])


if __name__=='__main__':main()
