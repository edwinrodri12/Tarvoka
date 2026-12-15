#!/usr/bin/env python3
"""Replay exact integrated native QA evidence. Never authorize release or deployment."""
import argparse
import hashlib
import json
import math
from pathlib import Path, PurePosixPath
import re
import subprocess
import tempfile
import zipfile

SOURCE = '4d2ec157b5bcde95517769062dab6057e7d18b47'
TREE = '33ede8499719989c1b85d58088394287f854aa31'
CONTROL_BLOB = '608b64a92410ca97941287b06679f2c0203055af'
BRANCH = 'qa/sfx-unified-candidate-20261215'
WORKFLOW = '.github/workflows/sfx-integrated-runtime-qa.yml'
LAUNCH = 'qa/sfx-integrated-native-launch.json'
ARTIFACT = 'tarvoka-integrated-runtime-native'
DEFERRED = 'test_sfx_shared_naval_studio'
CORE_MARKERS = ['SFX private child playback ownership: detached, queued, freed, reattached', 'SFX storm dispatch retirement: request, started callback, independent combat', 'SFX stream retirement: explicit stop, reuse, child exit, natural completion']
SOURCE_GLOBS = ['*.gd', '*.tscn', 'project.godot', 'assets/audio/v1/*', 'docs/sfx_pcm_v32_reference.json', 'tools/*.py', 'tools/*.cjs', 'tools/*.sh', 'scripts/publishing/*']
ERROR = re.compile(r'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use|Import failed')
PREP = ['import', 'bake', 'atlas', 'atlas-import', 'isolated-import', 'isolated-bake']


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for block in iter(lambda: f.read(1048576), b''):
            h.update(block)
    return h.hexdigest()


def safe(name):
    p = PurePosixPath(name)
    return name not in ('', '.', '..') and not p.is_absolute() and p.as_posix() == name and '..' not in p.parts and '\\' not in name and not any(ord(c) < 32 for c in name)


def hashes(text, prefix=''):
    rows = {}
    for line in text.splitlines():
        m = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
        need(m and m[2].startswith(prefix), 'invalid checksum line')
        name = m[2][len(prefix):]
        need(safe(name) and name not in rows, 'unsafe or duplicate checksum path')
        rows[name] = m[1]
    need(rows, 'empty checksum manifest')
    return rows


def suite_specs(workflow):
    pairs = re.findall(r"^\s*native (test_\w+) '([^']+)' (?:headless|display)(?: .*?)?$", workflow, re.M)
    specs = dict(pairs)
    need(len(pairs) == len(specs) == 42 and DEFERRED not in specs and sum(n.startswith('test_sfx_') for n in specs) == 24, 'wrong suite inventory')
    return specs


def validate_logs(root, specs):
    read = lambda n: (root / n).read_text(encoding='utf-8')
    names = sorted(specs)
    for name in ('planned-suites.txt', 'executed-suites.txt'):
        need(read(name).splitlines() == names, 'wrong suite list: ' + name)
    need(read('suite-summary.txt').splitlines() == ['PASS ' + n for n in specs], 'wrong suite outcomes/order')
    need(read('deferred-suites.txt').splitlines() == [DEFERRED], 'wrong mandatory composed suite')
    all_names = sorted(names + [DEFERRED])
    need(read('all-required-suites.txt').splitlines() == all_names, 'wrong full suite inventory')
    need(read('sfx-suite-inventory.txt').splitlines() == [n for n in all_names if n.startswith('test_sfx_')], 'wrong SFX inventory')
    need(all(marker in read('test_sfx_isolated_core.log').splitlines() for marker in CORE_MARKERS), 'missing lifetime/storm/stream regression evidence')
    need(not read('missing-suites.txt').strip(), 'missing SFX tests')
    actual = {p.stem for p in root.glob('test_*.log')}
    need(actual == set(specs), 'missing or extra suite logs')
    for name in PREP + list(specs):
        log = read(name + '.log')
        need('Godot Engine v4.3.stable' in log and not ERROR.search(log), 'engine error/version: ' + name)
        if name in specs:
            need(re.search('^' + specs[name], log, re.M), 'missing pass marker: ' + name)
    for name in ('bake', 'isolated-bake'):
        need('PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes' in read(name + '.log'), 'bank totals differ')
    need('PASS TARVOKA atlas' in read('atlas.log'), 'atlas missing')
    need('PASS persistent display preferences:' in read('test_display_preferences.log'), 'display preference regression missing')


def validate_master(report):
    need(report.get('legacy') is False and report.get('failures') == 0 and report.get('physical_audio_tested') is False, 'master result invalid')
    layout = report['layout']
    need(set(layout) == {'parent', 'sfx', 'ambience', 'music', 'ui'}, 'master layout incomplete')
    need(all(type(v) is int and v > 0 for v in layout.values()) and len(set(layout.values())) == 5 and all(v > layout['parent'] for k, v in layout.items() if k != 'parent'), 'incorrect master bus routing order')
    rows = report['windows']
    expected = [(bus, cue, level) for bus, cue in [('TarvokaSFX', 'engine_tracked'), ('TarvokaAmbience', 'rain')] for level in (100, 50, 25, 0)]
    need([(r['bus'], r['cue'], r['master']) for r in rows] == expected, 'master window inventory')
    full = {}
    for r in rows:
        rate, frames, rms, peak = (r[k] for k in ('rate', 'frames', 'rms', 'peak'))
        need(all(type(v) in (int, float) and math.isfinite(v) for v in (rate, frames, rms, peak)) and 22050 <= rate <= 192000 and type(frames) is int and rate * .8 <= frames <= rate * 4 and 0 <= rms <= peak <= 1, 'invalid master measurement')
        if r['master'] == 100:
            need(rms > .001, 'full master silent')
            full[r['bus']] = rms
        elif r['master'] == 0:
            need(rms <= .0001, 'master mute failed')
        else:
            need(abs(rms / full[r['bus']] - r['master'] / 100) < .12, 'master attenuation failed')


def git(candidate, *args):
    return subprocess.check_output(['git', '-C', str(candidate), *args])


def verify(candidate, archive, run, artifact, launch_sha):
    need(re.fullmatch('[a-f0-9]{40}', launch_sha), 'bad launch commit')
    need(git(candidate, 'rev-parse', 'HEAD').decode().strip() == SOURCE and git(candidate, 'rev-parse', 'HEAD^{tree}').decode().strip() == TREE, 'wrong checkout source/tree')
    need(not git(candidate, 'status', '--porcelain', '--untracked-files=no').strip(), 'candidate checkout has tracked changes')
    need(git(candidate, 'rev-parse', launch_sha + ':' + WORKFLOW).decode().strip() == CONTROL_BLOB, 'wrong control workflow blob')
    launch = json.loads(git(candidate, 'show', launch_sha + ':' + LAUNCH))
    need(type(launch.get('schema')) is int and launch == {'schema': 1, 'status': 'ready', 'source_commit': SOURCE, 'source_tree': TREE}, 'wrong launch receipt')
    need(type(run.get('id')) is int and run['id'] > 0 and run.get('head_sha') == launch_sha and run.get('head_branch') == BRANCH and run.get('path') == WORKFLOW and run.get('event') == 'push' and run.get('status') == 'completed' and run.get('conclusion') == 'success', 'run not exact/successful')
    owner = artifact.get('workflow_run') or {}
    digest = file_sha(archive)
    need(type(artifact.get('id')) is int and artifact['id'] > 0 and artifact.get('name') == ARTIFACT and artifact.get('expired') is False and artifact.get('size_in_bytes') == archive.stat().st_size and artifact.get('digest') == 'sha256:' + digest and owner.get('id') == run['id'] and owner.get('head_sha') == launch_sha and owner.get('head_branch') == BRANCH, 'artifact not exact')
    workflow = git(candidate, 'show', launch_sha + ':' + WORKFLOW).decode()
    specs = suite_specs(workflow)
    with tempfile.TemporaryDirectory() as folder, zipfile.ZipFile(archive) as z:
        root = Path(folder)
        infos = z.infolist()
        names = [i.filename for i in infos]
        need(len(names) == len(set(names)) and all(safe(n.rstrip('/')) for n in names), 'unsafe or duplicate ZIP entry')
        need(all((i.external_attr >> 16) & 0o170000 != 0o120000 for i in infos), 'ZIP symlink')
        prefix = 'evidence/' if 'evidence/evidence.sha256' in names else ''
        need(prefix or 'evidence.sha256' in names, 'missing evidence manifest')
        need(not (prefix and 'evidence.sha256' in names), 'ambiguous evidence root')
        selected = {i.filename[len(prefix):]: i for i in infos if i.filename.startswith(prefix) and not i.is_dir()}
        need(sum(i.file_size for i in selected.values()) <= 256 * 1024**2 and all(i.file_size <= 32 * 1024**2 for i in selected.values()), 'evidence size limit')
        inventory = hashes(z.read(selected['evidence.sha256']).decode(), './')
        need(set(inventory) == set(selected) - {'evidence.sha256'}, 'evidence inventory mismatch')
        for name, expected in inventory.items():
            data = z.read(selected[name])
            need(sha(data) == expected, 'evidence checksum mismatch: ' + name)
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        need((root / 'source-commit.txt').read_text().strip() == SOURCE and (root / 'source-tree.txt').read_text().strip() == TREE, 'archived source identity differs')
        source_hashes = hashes((root / 'source.sha256').read_text())
        paths = {p.decode() for p in git(candidate, 'ls-files', '-z', '--', *SOURCE_GLOBS).split(b'\0') if p}
        need(set(source_hashes) == paths, 'source manifest inventory differs')
        for name, expected in source_hashes.items():
            need(file_sha(candidate / name) == expected, 'source bytes differ: ' + name)
        validate_logs(root, specs)
        validate_master(json.loads((root / 'master-gain.json').read_text()))
        receipt = root / 'isolated-receipts'
        pcm = root / 'isolated-pcm'
        # Replay the actual raw WAVs and all eleven float captures, not summaries.
        subprocess.run(['python3', str(candidate / 'tools/audit_sfx_baked_pcm.py'), '--wavs', str(pcm / 'wavs'), '--manifest', str(pcm / 'baked-manifest.json'), '--reference', str(candidate / 'docs/sfx_pcm_v32_reference.json'), '--output', str(root / 'pcm-replay.json')], check=True)
        need((root / 'pcm-replay.json').read_bytes() == (receipt / 'pcm-identity.json').read_bytes() == (pcm / 'replayed-pcm-identity.json').read_bytes(), 'PCM replay differs')
        archived = (receipt / 'headroom-independent.json').read_bytes()
        (receipt / 'headroom-independent.json').unlink()
        subprocess.run(['python3', str(candidate / 'tools/audit_sfx_mix_headroom.py'), str(receipt), '--require-headroom'], check=True)
        need((receipt / 'headroom-independent.json').read_bytes() == archived, 'headroom replay differs')
        return {'status': 'PASS_EXACT_INTEGRATED_NATIVE_EVIDENCE_ONLY', 'source_commit': SOURCE, 'source_tree': TREE, 'control_commit': launch_sha, 'run_id': run['id'], 'artifact_id': artifact['id'], 'artifact_sha256': digest, 'source_files': len(paths), 'native_suites': len(specs), 'total_required_suites': 43, 'deferred_composed_suites': [DEFERRED], 'composed_host_approved': False, 'pcm_report_sha256': file_sha(root / 'pcm-replay.json'), 'headroom_report_sha256': sha(archived), 'master_windows': 8, 'master_raw_captures_replayed': False, 'physical_audio_tested': False, 'release_approved': False, 'public_deploy': False}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('candidate', 'archive', 'run_json', 'artifact_json', 'output'):
        p.add_argument(name, type=Path)
    p.add_argument('launch_sha')
    a = p.parse_args()
    result = verify(a.candidate.resolve(), a.archive, json.loads(a.run_json.read_text()), json.loads(a.artifact_json.read_text()), a.launch_sha)
    a.output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print(result['status'])
