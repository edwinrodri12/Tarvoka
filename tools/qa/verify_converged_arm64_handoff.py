#!/usr/bin/env python3
"""Admit the exact converged x86 calibration to an ARM64 lab build.

Authenticates GitHub run/job/artifact identities, checks archive bytes and
replays both calibrations. It deliberately cannot certify a physical device,
visual quality, ARM64 execution or a commercial release.
"""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import zipfile

import admit_3d_api36_runtime as admission
import ensure_pinned_git_objects as pinned

REPO = 'edwinrodri12/Tarvoka'
BUILD_BASE = '5c2e125c76d20b4db7cdd386a54c5448dc52aaa0'
RUNTIME_BASE = '48b43f3ba129de6c293ab5b3125edbad974b9521'
LEGACY = '444ce076acd88b087918b6bdac55a3108fcba1e6'
BUILD_MARKER = 'qa/launch-a03-converged-3d-api36-build.json'
RUNTIME_MARKER = 'qa/launch-a03-converged-3d-runtime-calibration.json'
BUILD_NAME = 'a03-converged-3d-api36-immutable-apk'
NATIVE_NAME = 'a03-converged-3d-back-safe-native-composition'
TRIALS = ('pending', 'active')
FALSE_FLAGS = ('runtime_approved', 'visual_approved', 'physical_device_approved', 'production_approved')
need = admission.need


def integer(v):
    return type(v) is int and v > 0


def check_marker(m):
    need(isinstance(m, dict) and set(m) == {'schema', 'source_commit', 'source_tree', 'build_run', 'build_harness', 'runtime_run', 'runtime_harness'}, 'Wrong ARM64 marker fields')
    need(type(m['schema']) is int and m['schema'] == 1 and m['source_commit'] == admission.SOURCE and m['source_tree'] == admission.TREE, 'Wrong converged source')
    need(integer(m['build_run']) and integer(m['runtime_run']) and m['build_run'] != m['runtime_run'], 'Wrong run identities')
    need(admission.digest(m['build_harness'], 40) and admission.digest(m['runtime_harness'], 40) and m['build_harness'] != m['runtime_harness'], 'Wrong harness identities')


def timestamp(v):
    need(isinstance(v, str), 'Missing job/artifact timestamp')
    parsed = dt.datetime.fromisoformat(v.replace('Z', '+00:00'))
    need(parsed.tzinfo is not None, 'Timestamp lacks offset')
    return parsed


def run_jobs(run, jobs, *, run_id, head, branch, name, expected_jobs, repository_id=None):
    repo = run['repository']
    need(repo['full_name'].lower() == REPO.lower() and integer(repo['id']) and (repository_id is None or repo['id'] == repository_id), 'Wrong run repository')
    need(run['id'] == run_id and run['head_sha'] == head and run['head_branch'] == branch and run['name'] == name and run['event'] == 'push' and run['status'] == 'completed' and run['conclusion'] == 'success' and integer(run['run_attempt']), 'Upstream run did not succeed on exact head')
    rows = jobs['jobs']
    need(jobs['total_count'] == len(rows) == len(expected_jobs) and {j['name'] for j in rows} == set(expected_jobs) and len({j['id'] for j in rows}) == len(rows), 'Wrong successful job roster')
    for j in rows:
        need(integer(j['id']) and j['run_id'] == run_id and j['head_sha'] == head and j['run_attempt'] == run['run_attempt'] and j['status'] == 'completed' and j['conclusion'] == 'success', 'Wrong job identity or attempt')
        need(timestamp(j['started_at']) <= timestamp(j['completed_at']), 'Invalid job interval')
    return {j['name']: j for j in rows}


def artifact(rows, name, run, job):
    need(rows['total_count'] == len(rows['artifacts']), 'Incomplete artifact roster')
    found = [a for a in rows['artifacts'] if a['name'] == name]
    need(len(found) == 1, 'Missing or repeated artifact: ' + name)
    a = found[0]; w = a['workflow_run']
    need(integer(a['id']) and a['expired'] is False and w['id'] == run['id'] and w['head_sha'] == run['head_sha'] and w['repository_id'] == run['repository']['id'], 'Wrong artifact provenance')
    need(integer(a['size_in_bytes']) and a['size_in_bytes'] <= admission.LIMIT and isinstance(a['digest'], str) and a['digest'].startswith('sha256:') and admission.digest(a['digest'][7:]), 'Wrong artifact digest or size')
    # Artifacts have no explicit run_attempt. Reject a stale upload from an
    # earlier attempt rather than blindly accepting a reused artifact name.
    need(timestamp(job['started_at']) <= timestamp(a['created_at']) <= timestamp(job['completed_at']), 'Artifact outside current job interval')
    return dict(artifact_id=a['id'], archive_size=a['size_in_bytes'], archive_sha256=a['digest'][7:], job_id=job['id'], run_attempt=run['run_attempt'])


def verify_bytes(path, row):
    path = Path(path)
    need(path.stat().st_size == row['archive_size'] and admission.file_sha(path) == row['archive_sha256'], 'Artifact bytes differ from authenticated metadata')


def unpack_runtime(path, row, output):
    verify_bytes(path, row)
    output = Path(output); output.mkdir(exist_ok=False)
    root_files = {'runtime-input.json', 'admission.json', 'calibration-replay.json', 'pinned-git-dependencies.json'}
    roots = root_files | {'android', 'device'}
    with zipfile.ZipFile(path) as z:
        admission.inventory(z, admission.LIMIT)
        entries = z.infolist()
        need(len(entries) <= 4096, 'Too many runtime archive members')
        need({e.filename.split('/')[0] for e in entries} == roots, 'Wrong runtime evidence roots')
        for e in entries:
            kind = stat.S_IFMT(e.external_attr >> 16)
            parts = e.filename.rstrip('/').split('/')
            need((parts[0] in root_files and len(parts) == 1 and not e.is_dir()) or (parts[0] in {'android', 'device'} and (len(parts) > 1 or e.is_dir())), 'Unexpected runtime member type')
            need(kind in (0, stat.S_IFDIR if e.is_dir() else stat.S_IFREG), 'Unexpected ZIP member type')
            dest = output.joinpath(*parts)
            if e.is_dir():
                dest.mkdir(parents=True, exist_ok=True)
            else:
                dest.parent.mkdir(parents=True, exist_ok=True)
                with z.open(e) as f, dest.open('xb') as out:
                    shutil.copyfileobj(f, out, 1024*1024)
    need(all((output / p).is_file() for p in root_files) and all((output / p).is_dir() for p in ('android', 'device')), 'Incomplete runtime extraction')


def read(path):
    return admission.unique_json(Path(path).read_bytes())


def verify_trial(root, kind, admitted, expected_input, replay):
    root = Path(root)
    need(kind in TRIALS and read(root / 'runtime-input.json') == expected_input, 'Wrong runtime launch receipt')
    need(read(root / 'admission.json') == admitted and read(root / 'android/admission.json') == admitted, 'Runtime used different APK')
    deps = read(root / 'pinned-git-dependencies.json')
    need(set(deps) == {LEGACY} and deps[LEGACY] in ('present', 'fetched'), 'Missing pinned emulator dependency')
    need((root / 'device/driver-exit.txt').read_text().strip() == '0', 'Emulator driver failed')
    report = read(root / 'calibration-replay.json')
    need(report == replay(root / 'android'), 'Independent calibration replay differs')
    status = 'CALIBRATION_REPLAYED_NOT_CERTIFIED' if kind == 'pending' else 'ACTIVE_CALIBRATION_REPLAYED_NOT_CERTIFIED'
    need(report['status'] == status and all(report[k] is False for k in FALSE_FLAGS), 'Calibration scope changed')
    return dict(replay_sha256=admission.file_sha(root / 'calibration-replay.json'), status=status)


def authenticate_git(m):
    pinned.ensure(Path.cwd(), [BUILD_BASE, m['build_harness'], RUNTIME_BASE, m['runtime_harness'], LEGACY])
    def git(*args):
        return subprocess.check_output(['git', *args])
    for base, head, marker in [(BUILD_BASE, m['build_harness'], BUILD_MARKER), (RUNTIME_BASE, m['runtime_harness'], RUNTIME_MARKER)]:
        subprocess.check_call(['git', 'merge-base', '--is-ancestor', base, head])
        need(git('diff', '--name-status', base, head).decode().splitlines() == ['A\t' + marker], 'Unexpected launch delta')
    build = admission.unique_json(git('show', m['build_harness'] + ':' + BUILD_MARKER))
    need(build == dict(schema=1, source_commit=admission.SOURCE, source_tree=admission.TREE, native_run=admission.NATIVE_RUN, native_harness=admission.NATIVE_HEAD, atlas_run=admission.ATLAS_RUN), 'Wrong build launch source')
    return admission.unique_json(git('show', m['runtime_harness'] + ':' + RUNTIME_MARKER))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--launch', type=Path, required=True); p.add_argument('--out', type=Path, required=True)
    p.add_argument('--legacy-root', type=Path, required=True)
    args = p.parse_args()
    m = read(args.launch); check_marker(m)
    args.out.mkdir(parents=True, exist_ok=False)
    runtime_marker = authenticate_git(m)
    def gh(path):
        return admission.unique_json(subprocess.check_output(['gh', 'api', 'repos/' + REPO + '/actions/' + path], timeout=120))
    def metadata(run_id, head, branch, name, jobs, repository_id=None):
        r = gh('runs/' + str(run_id)); j = gh(f'runs/{run_id}/jobs?filter=latest&per_page=100')
        return r, run_jobs(r, j, run_id=run_id, head=head, branch=branch, name=name, expected_jobs=jobs, repository_id=repository_id), gh(f'runs/{run_id}/artifacts?per_page=100')
    b, bj, ba = metadata(m['build_run'], m['build_harness'], 'qa/audit-converged-3d-api36-build-20261215', 'TARVOKA converged 3D API36 immutable build QA', ['build'])
    build = artifact(ba, BUILD_NAME, b, bj['build'])
    expected = dict(schema=1, source_commit=admission.SOURCE, source_tree=admission.TREE, build_run=b['id'], build_harness=b['head_sha'], build_artifact=build['artifact_id'], archive_sha256=build['archive_sha256'], archive_size=build['archive_size'])
    need(runtime_marker == expected, 'Runtime launch did not name this exact build')
    expected_input = dict(expected, build_job=build['job_id'], build_attempt=build['run_attempt'])
    r, rj, ra = metadata(m['runtime_run'], m['runtime_harness'], 'qa/audit-converged-3d-runtime-20261215', 'TARVOKA 3D API36 pending and active calibration only', ['calibration ('+x+')' for x in TRIALS], b['repository']['id'])
    rows = {kind: artifact(ra, 'a03-converged-3d-api36-'+kind+'-calibration-evidence-not-certified', r, rj['calibration ('+kind+')']) for kind in TRIALS}
    need(len({build['artifact_id'], *(x['artifact_id'] for x in rows.values())}) == 3, 'Artifact IDs collide')
    def download(row, path):
        with path.open('xb') as f:
            subprocess.check_call(['gh', 'api', 'repos/'+REPO+'/actions/artifacts/'+str(row['artifact_id'])+'/zip'], stdout=f, timeout=300)
        verify_bytes(path, row)
    build_path = args.out / 'build.zip'; download(build, build_path)
    admitted = admission.admit(build_path, archive_sha256=build['archive_sha256'], archive_size=build['archive_size'], build_harness=m['build_harness'])
    native = admitted['native_upstream']
    n = gh('runs/'+str(native['run_id']))
    need(n['id']==admission.NATIVE_RUN and n['head_sha']==admission.NATIVE_HEAD and n['repository']['id']==b['repository']['id'] and n['status']=='completed' and n['conclusion']=='success', 'Wrong native capture run')
    a = gh('artifacts/'+str(native['artifact_id'])); w=a['workflow_run']
    need(a['id']==native['artifact_id'] and a['name']==NATIVE_NAME and a['expired'] is False and w['id']==native['run_id'] and w['head_sha']==native['head_sha'] and w['repository_id']==b['repository']['id'] and a['digest']==native['digest'] and a['size_in_bytes']==native['size'], 'Wrong native capture artifact')
    native_path=args.out/'native.zip'
    download(dict(artifact_id=native['artifact_id'], archive_size=native['size'], archive_sha256=native['digest'][7:]),native_path)
    # No import or bytecode writes in the pinned legacy worktree.
    os.environ['PYTHONDONTWRITEBYTECODE']='1'
    import sys
    sys.dont_write_bytecode=True
    import collect_android_3d_calibration as pending
    import audit_3d_runtime_calibration as pending_audit
    import collect_android_3d_active as active
    import active_command_guard as command
    legacy = pending.load_legacy(args.legacy_root)
    with zipfile.ZipFile(build_path) as z:
        pending_ref=admission.unique_json(z.read('pending-reference.json'))
        active_ref=admission.unique_json(z.read('battle-reference.json'))
        native_proof=admission.unique_json(z.read('native-archive-content.json'))
    guard=command.CommandGuard(command.load_templates(native_path, admitted, native_proof), active_ref)
    replayers={'pending':lambda root:pending_audit.replay(root,admitted,pending_ref,legacy,require_metrics=True,require_menu_tour=True), 'active':lambda root:active.replay(root,admitted,active_ref,guard,legacy,require_metrics=True)}
    proof={}
    for kind,row in rows.items():
        path=args.out/(kind+'.zip'); download(row,path)
        root=args.out/kind; unpack_runtime(path,row,root)
        proof[kind]=dict(row,**verify_trial(root,kind,admitted,expected_input,replayers[kind]))
    result=dict(status='ARM64_LAB_INPUTS_VERIFIED_NOT_RELEASE_APPROVAL', source_commit=admission.SOURCE, source_tree=admission.TREE, build=build, runtime_run=r['id'], runtime_harness=r['head_sha'], x86_apk_sha256=admitted['apk_sha256'], calibration=proof, native_upstream=native, atlas_upstream=admitted['atlas_upstream'], runtime_approved=False, visual_approved=False, physical_device_approved=False, arm64_runtime_approved=False, production_approved=False)
    (args.out/'handoff-receipt.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print(result['status'])


if __name__=='__main__': main()
