#!/usr/bin/env python3
"""Recognize Home/Command before navigation taps and in accepted battle traces.

Uses the same fixed-viewport text masks as the independent menu verifier.
This supplements, not replaces, the active-battle state and artifact auditor.
"""
import argparse
import hashlib
import json
from pathlib import Path

from check_android_menu_identity import check

STAGES = {'launch': 'home', 'cold-home': 'home', 'command': 'command'}
TAPS = {'home': 'home', 'home_relaunch': 'home', 'save': 'command', 'resume': 'command'}


def stage_identity(path, stage):
    target = STAGES.get(stage)
    return check(path, target) if target else None


def tap_identity(path, control):
    target = TAPS.get(control)
    return check(path, target) if target else None


def audit(directory):
    directory = Path(directory)
    stages, taps = {}, {}
    for stage, target in STAGES.items():
        rows = json.loads((directory / (stage + '-trace.json')).read_text(encoding='utf-8'))
        if not isinstance(rows, list) or not 2 <= len(rows) <= 25:
            raise ValueError(f'Invalid navigation trace length: {stage}')
        samples = []
        for index, row in enumerate(rows[-2:], len(rows)-1):
            name = f'{stage}-attempt-{index:02d}.png'
            if row['file'] != name or row['status'] != 'READY':
                raise ValueError(f'Invalid accepted navigation sample: {stage}')
            path = directory / name
            sha = hashlib.sha256(path.read_bytes()).hexdigest()
            if sha != row['evidence']['sha256']:
                raise ValueError(f'Navigation sample digest mismatch: {name}')
            samples.append({'file': name, 'sha256': sha, 'scores': stage_identity(path, stage)})
        final = directory / (stage + '.png')
        if hashlib.sha256(final.read_bytes()).hexdigest() != samples[-1]['sha256']:
            raise ValueError(f'Final navigation frame differs from trace: {stage}')
        stages[stage] = {'target': target, 'accepted': samples, 'final': stage_identity(final, stage)}
    for control, target in TAPS.items():
        path = directory / (control + '-before-tap.png')
        taps[control] = {'target': target, 'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
                         'scores': tap_identity(path, control)}
    return {'status': 'PASS', 'stages': stages, 'pre_taps': taps}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.directory), indent=2))
    except (OSError, ValueError, TypeError, KeyError, IndexError) as error:
        parser.exit(1, f'Battle navigation identity failed: {error}\n')


if __name__ == '__main__':
    main()
