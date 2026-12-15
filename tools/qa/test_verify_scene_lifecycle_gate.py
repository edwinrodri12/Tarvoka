#!/usr/bin/env python3
"""Host-only regression fixtures; no native or release approval is simulated."""
import argparse
import tempfile
import zipfile
from pathlib import Path

import verify_scene_lifecycle_gate as gate


def self_test(failed_archive=None):
    rejected = 0
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        candidate = root / 'candidate'
        archive = root / 'fixture.zip'
        for name in gate.FILES:
            target = candidate / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(name)
        files = {'source-commit.txt': gate.SOURCE + '\n',
                 'source.sha256': ''.join(f'{gate.digest((candidate / n).read_bytes())}  {n}\n' for n in sorted(gate.FILES))}
        files.update({n: 'Godot Engine v4.3.stable\n' for n in gate.LOGS})
        summaries = {'bake.log': 'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes',
                     'atlas.log': 'PASS TARVOKA atlas',
                     'test_sfx_populated_save_state.log': 'Populated audio state: checks=45 failures=0 populated=7',
                     'test_sfx_unified_actual_main.log': 'Unified actual Main: checks=47 failures=0'}
        for name, summary in summaries.items():
            files[name] += summary + '\n'

        def make(contents):
            with zipfile.ZipFile(archive, 'w') as z:
                for name, value in sorted(contents.items()):
                    z.writestr(name, value)
            h = gate.digest(archive.read_bytes())
            launch = {'schema': 1, 'status': 'ready', 'source_commit': gate.SOURCE, 'focused_run_id': gate.RUN,
                      'focused_artifact': {'id': 1, 'zip_sha256': h}}
            artifact = {'id': 1, 'name': gate.ARTIFACT, 'expired': False, 'digest': 'sha256:' + h,
                        'workflow_run': {'id': gate.RUN, 'head_sha': gate.CONTROL}}
            return launch, artifact

        run = {'id': gate.RUN, 'head_sha': gate.CONTROL, 'head_branch': gate.BRANCH,
               'path': gate.WORKFLOW, 'status': 'completed', 'conclusion': 'success'}

        def reject(launch, run_info, artifact, zpath=archive):
            nonlocal rejected
            try:
                gate.verify(launch, run_info, artifact, zpath, candidate)
            except ValueError:
                rejected += 1
                return
            raise AssertionError('invalid lifecycle evidence accepted')

        launch, artifact = make(files)
        result = gate.verify(launch, run, artifact, archive, candidate)
        assert result['populated_checks'] == 45 and result['unified_checks'] == 47
        assert result['full_native_approved'] is False and result['release_approved'] is False
        for key, value in [('status', 'queued'), ('conclusion', 'failure'), ('head_sha', 'old'),
                           ('head_branch', 'main'), ('path', 'old.yml')]:
            reject(launch, {**run, key: value}, artifact)
        for key, value in [('expired', True), ('digest', 'bad'), ('name', 'old')]:
            reject(launch, run, {**artifact, key: value})
        reject({**launch, 'status': 'blocked'}, run, artifact)
        for name, value in [
            ('test_sfx_populated_save_state.log', files['test_sfx_populated_save_state.log'] + 'ERROR: Playback can only happen when a node is inside the scene tree\n'),
            ('test_sfx_populated_save_state.log', files['test_sfx_populated_save_state.log'].replace('45', '34')),
            ('test_sfx_unified_actual_main.log', files['test_sfx_unified_actual_main.log'].replace('47', '46')),
            ('source.sha256', files['source.sha256'] + '0' * 64 + '  ../evil\n'),
            ('source-commit.txt', 'old\n'), ('extra.txt', 'junk')]:
            bad_launch, bad_artifact = make({**files, name: value})
            reject(bad_launch, run, bad_artifact)
        launch, artifact = make(files)
        target = candidate / sorted(gate.FILES)[0]
        target.write_text('altered')
        reject(launch, run, artifact)
        target.write_text(str(target.relative_to(candidate)))
        bad_zip = root / 'altered.zip'
        bad_zip.write_bytes(archive.read_bytes() + b'changed')
        reject(launch, run, artifact, bad_zip)
        if failed_archive is not None:
            reject(launch, run, artifact, failed_archive)
    return rejected


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--failed-archive', type=Path)
    args = parser.parse_args()
    cases = self_test(args.failed_archive)
    print(f'PASS focused lifecycle gate fixture: 1 positive, {cases} negative; no actual native approval')
