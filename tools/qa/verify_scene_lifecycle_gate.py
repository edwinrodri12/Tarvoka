#!/usr/bin/env python3
"""Require completed, exact native scene-lifecycle evidence before a full rerun."""
import argparse
import hashlib
import json
import re
import zipfile
from pathlib import Path

SOURCE = 'de536492e7fe073f1568b8cc13bfec5853cecf6e'
CONTROL = 'c51eb96e5d13a0774a947645e66fb91eac5b3abf'
RUN = 49457645277
BRANCH = 'qa/sfx-scene-lifecycle-recovery-20261215'
WORKFLOW = '.github/workflows/sfx-scene-lifecycle-recovery.yml'
ARTIFACT = 'tarvoka-sfx-scene-lifecycle-recovery-evidence'
FILES = {
    'scripts/audio/' + name + '.gd'
    for name in ('AudioDirector', 'MainAudioBridge', 'CampaignAudioRouter', 'SfxMixerV1', 'SfxPlayerV1')
} | {'tests/test_sfx_populated_save_state.gd', 'tests/test_sfx_unified_actual_main.gd'}
LOGS = {'import.log', 'bake.log', 'atlas.log', 'atlas-import.log',
        'test_sfx_populated_save_state.log', 'test_sfx_unified_actual_main.log'}
ERRORS = re.compile(r'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use|Import failed')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def verify(launch, run, artifact, archive, candidate):
    require(set(launch) == {'schema', 'status', 'source_commit', 'focused_run_id', 'focused_artifact'}, 'wrong launch schema')
    require(launch['schema'] == 1 and launch['status'] == 'ready' and launch['source_commit'] == SOURCE and launch['focused_run_id'] == RUN, 'focused launch blocked or source mismatch')
    pin = launch['focused_artifact']
    require(isinstance(pin, dict) and set(pin) == {'id', 'zip_sha256'} and type(pin['id']) is int and pin['id'] > 0 and re.fullmatch('[a-f0-9]{64}', pin['zip_sha256']), 'invalid artifact pin')
    require(run.get('id') == RUN and run.get('head_sha') == CONTROL and run.get('head_branch') == BRANCH and run.get('path') == WORKFLOW and run.get('status') == 'completed' and run.get('conclusion') == 'success', 'focused run not successful or exact')
    owner = artifact.get('workflow_run') or {}
    require(artifact.get('id') == pin['id'] and artifact.get('name') == ARTIFACT and artifact.get('expired') is False and artifact.get('digest') == 'sha256:' + pin['zip_sha256'] and owner.get('id') == RUN and owner.get('head_sha') == CONTROL, 'focused artifact not exact')
    require(digest(archive.read_bytes()) == pin['zip_sha256'], 'archive hash mismatch')
    with zipfile.ZipFile(archive) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) and set(names) == LOGS | {'source-commit.txt', 'source.sha256'}, 'wrong evidence inventory')
        require(all(i.file_size <= 2_000_000 for i in z.infolist()), 'oversized evidence entry')
        read = lambda name: z.read(name).decode('utf-8')
        require(read('source-commit.txt').strip() == SOURCE, 'wrong source in focused artifact')
        source_hashes = {}
        for line in read('source.sha256').splitlines():
            m = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
            require(m and m[2] in FILES and m[2] not in source_hashes, 'unsafe or duplicate source hash')
            source_hashes[m[2]] = m[1]
        require(set(source_hashes) == FILES, 'incomplete focused source hashes')
        for name, expected in source_hashes.items():
            require(digest((candidate / name).read_bytes()) == expected, 'focused source bytes differ: ' + name)
        logs = {name: read(name) for name in LOGS}
        for name, log in logs.items():
            require('Godot Engine v4.3.stable' in log and not ERRORS.search(log), 'native engine error or missing Godot version: ' + name)
        require('PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes' in logs['bake.log'], 'bank receipt missing')
        require('PASS TARVOKA atlas' in logs['atlas.log'], 'atlas receipt missing')
        require(re.search(r'^Populated audio state: checks=45 failures=0 populated=7$', logs['test_sfx_populated_save_state.log'], re.M), 'extended populated regression missing')
        require(re.search(r'^Unified actual Main: checks=47 failures=0$', logs['test_sfx_unified_actual_main.log'], re.M), 'unified Main regression missing')
    return {'status': 'PASS_FOCUSED_LIFECYCLE_ELIGIBILITY_ONLY', 'source_commit': SOURCE, 'control_commit': CONTROL,
            'focused_run_id': RUN, 'artifact_id': pin['id'], 'artifact_sha256': pin['zip_sha256'],
            'source_files': len(FILES), 'populated_checks': 45, 'unified_checks': 47,
            'full_native_approved': False, 'release_approved': False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('launch', 'run', 'artifact', 'archive', 'candidate', 'output'):
        p.add_argument(name, type=Path)
    a = p.parse_args()
    result = verify(*(json.loads(x.read_text()) for x in (a.launch, a.run, a.artifact)), a.archive, a.candidate)
    a.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result))


if __name__ == '__main__':
    main()
