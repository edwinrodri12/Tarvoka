#!/usr/bin/env python3
"""Guard two fixed read-only menu touches in a disposable Android QA emulator.

The archived replay validates the actual pre-touch PNG, PID and focus dumps.
It does not attest an untrusted runner or certify physical Android hardware.
"""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path

from check_android_menu_identity import check

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
POINTS = {'home': (456, 750), 'settings': (2160, 60)}
FOCUS_FIELDS = ('pid', 'activities', 'displays')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def adb(*args):
    return subprocess.check_output(['adb', *args], timeout=30)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def valid_pid(pid):
    return isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid)


def validate_focus(directory, prefix, expected):
    files = {field: directory / f'{prefix}-{field}.txt' for field in FOCUS_FIELDS}
    require(valid_pid(expected), 'Invalid expected navigation PID')
    require(files['pid'].read_text().strip() == expected, 'Process changed before menu touch')
    activities = files['activities'].read_text()
    resumed = [line for line in activities.splitlines()
               if re.search(r'mResumedActivity|topResumedActivity|ResumedActivity:', line)]
    require(any(PACKAGE + '/' in line for line in resumed), 'Game not resumed before menu touch')
    displays = files['displays'].read_text()
    current = [line for line in displays.splitlines() if re.match(r'\s*mCurrentFocus=', line)]
    require(len(current) == 1 and re.match(r'\s*mCurrentFocus=Window\{', current[0])
            and PACKAGE + '/' in current[0]
            and not re.search(r'Application Not Responding:|Application Error:', current[0]),
            'Game not focused before menu touch')
    return {field: digest(path) for field, path in files.items()}


def capture_focus(directory, prefix, expected, run):
    commands = {'pid': ('shell', 'pidof', PACKAGE),
                'activities': ('shell', 'dumpsys', 'activity', 'activities'),
                'displays': ('shell', 'dumpsys', 'window', 'displays')}
    for field, args in commands.items():
        (directory / f'{prefix}-{field}.txt').write_bytes(run(*args))
    return validate_focus(directory, prefix, expected)


def receipt(directory, target, expected):
    prefix = f'pre-tap-{target}'
    path = directory / (prefix + '.png')
    return {'target': target, 'pid': expected, 'physical': list(POINTS[target]),
            'sha256': digest(path), 'scores': check(path, target),
            'before': validate_focus(directory, prefix + '-before', expected),
            'after': validate_focus(directory, prefix + '-after', expected)}


def touch(directory, target, expected, run=adb):
    directory = Path(directory)
    require(target in POINTS and valid_pid(expected), 'Invalid navigation target or PID')
    qemu = [run('shell', 'getprop', key).decode().strip()
            for key in ('ro.kernel.qemu', 'ro.boot.qemu')]
    require('1' in qemu and 'x86_64' in run('shell', 'getprop', 'ro.product.cpu.abilist').decode().strip().split(',')
            and run('shell', 'getprop', 'ro.build.version.sdk').decode().strip() == '33',
            'Refusing non-QA emulator')
    prefix = f'pre-tap-{target}'
    result = directory / (prefix + '.json')
    result.unlink(missing_ok=True)
    capture_focus(directory, prefix + '-before', expected, run)
    path = directory / (prefix + '.png')
    path.write_bytes(run('exec-out', 'screencap', '-p'))
    check(path, target)
    capture_focus(directory, prefix + '-after', expected, run)
    report = receipt(directory, target, expected)
    result.write_text(json.dumps(report, indent=2))
    # Only the two fixed, read-only targets can be dispatched; no arbitrary coordinates.
    run('shell', 'input', 'tap', *map(str, POINTS[target]))
    return report


def replay(directory):
    directory = Path(directory)
    expected = (directory / 'launch-pid.txt').read_text().strip()
    require(valid_pid(expected), 'Invalid launch PID')
    reports = {}
    for i in range(1, 4):
        cycle = directory / f'cycle-{i:02d}'
        require((cycle / 'resume-pid.txt').read_text().strip() == expected, 'Resume PID changed')
        for target in POINTS:
            result = receipt(cycle, target, expected)
            path = cycle / f'pre-tap-{target}.json'
            require(json.loads(path.read_text()) == result, 'Pre-touch receipt mismatch: ' + str(path))
            reports[f'{cycle.name}/{target}'] = result
    return {'status': 'PASS', 'pid': expected, 'touches': reports}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('directory', type=Path)
    p.add_argument('--target', choices=POINTS)
    p.add_argument('--pid')
    args = p.parse_args()
    try:
        if args.target:
            if not args.pid:
                p.error('--target requires --pid')
            touch(args.directory, args.target, args.pid)
        else:
            if args.pid:
                p.error('--pid requires --target')
            print(json.dumps(replay(args.directory), indent=2))
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        p.exit(1, f'Menu touch guard failed: {error}\n')


if __name__ == '__main__':
    main()
