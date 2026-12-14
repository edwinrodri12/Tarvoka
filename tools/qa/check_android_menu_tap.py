#!/usr/bin/env python3
"""Guard fixed read-only menu navigation actions in a disposable Android QA emulator.

The archived replay validates the actual pre-touch PNG, PID and focus dumps.
It does not attest an untrusted runner or certify physical Android hardware.
"""
import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path

from check_android_menu_identity import check, layout_target, SETTINGS_LAYOUTS
from android_qa_focus import foreground_component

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


def validate_focus(directory, prefix, expected, expected_component=None):
    files = {field: directory / f'{prefix}-{field}.txt' for field in FOCUS_FIELDS}
    require(valid_pid(expected), 'Invalid expected navigation PID')
    require(files['pid'].read_text().strip() == expected, 'Process changed before menu touch')
    component = foreground_component(files['activities'].read_text(), files['displays'].read_text())
    require(expected_component is None or component == expected_component, 'Activity changed before menu action')
    return component, {field: digest(path) for field, path in files.items()}


def capture_focus(directory, prefix, expected, run):
    commands = {'pid': ('shell', 'pidof', PACKAGE),
                'activities': ('shell', 'dumpsys', 'activity', 'activities'),
                'displays': ('shell', 'dumpsys', 'window', 'displays')}
    for field, args in commands.items():
        (directory / f'{prefix}-{field}.txt').write_bytes(run(*args))
    return validate_focus(directory, prefix, expected)


def receipt(directory, target, expected, system_back=False, *, expected_component=None, settings_layout='legacy'):
    prefix = f'pre-tap-{target}'
    path = directory / (prefix + '.png')
    component, before = validate_focus(directory, prefix + '-before', expected, expected_component)
    _, after = validate_focus(directory, prefix + '-after', expected, component)
    report = {'target': target, 'pid': expected, 'physical': None if system_back else list(POINTS[target]),
            'sha256': digest(path), 'scores': check(path, layout_target(target, settings_layout)),
            'before': before, 'after': after}
    if settings_layout != 'legacy':
        report['settings_layout'] = settings_layout
    if system_back:
        report['method'] = 'KEYCODE_BACK'
    return report


def touch(directory, target, expected, run=adb, *, system_back=False, settings_layout='legacy', expected_sdk='33'):
    require(expected_sdk in ('33','36'), 'Invalid expected QA SDK')
    directory = Path(directory)
    require(target in POINTS and valid_pid(expected), 'Invalid navigation target or PID')
    require(not system_back or target == 'settings', 'System Back only permitted from Settings')
    prefix = f'pre-tap-{target}'
    result = directory / (prefix + '.json')
    result.unlink(missing_ok=True)
    identity_target = layout_target(target, settings_layout)
    qemu = [run('shell', 'getprop', key).decode().strip()
            for key in ('ro.kernel.qemu', 'ro.boot.qemu')]
    require('1' in qemu and 'x86_64' in run('shell', 'getprop', 'ro.product.cpu.abilist').decode().strip().split(',')
            and run('shell', 'getprop', 'ro.build.version.sdk').decode().strip() == expected_sdk,
            'Refusing non-QA emulator')
    capture_focus(directory, prefix + '-before', expected, run)
    path = directory / (prefix + '.png')
    path.write_bytes(run('exec-out', 'screencap', '-p'))
    check(path, identity_target)
    capture_focus(directory, prefix + '-after', expected, run)
    report = receipt(directory, target, expected, system_back, settings_layout=settings_layout)
    require(run('shell', 'pidof', PACKAGE).decode().strip() == expected,
            'Process changed immediately before menu action')
    # Fixed read-only actions only. Publish the receipt after successful dispatch.
    if system_back:
        run('shell', 'input', 'keyevent', 'KEYCODE_BACK')
    else:
        run('shell', 'input', 'tap', *map(str, POINTS[target]))
    result.write_text(json.dumps(report, indent=2))
    return report


def replay(directory, *, expected_component=None, settings_layout='legacy'):
    directory = Path(directory)
    expected = (directory / 'launch-pid.txt').read_text().strip()
    require(valid_pid(expected), 'Invalid launch PID')
    reports = {}
    for i in range(1, 4):
        cycle = directory / f'cycle-{i:02d}'
        require((cycle / 'resume-pid.txt').read_text().strip() == expected, 'Resume PID changed')
        for target in POINTS:
            result = receipt(cycle, target, expected, expected_component=expected_component, settings_layout=settings_layout)
            path = cycle / f'pre-tap-{target}.json'
            require(json.loads(path.read_text()) == result, 'Pre-touch receipt mismatch: ' + str(path))
            reports[f'{cycle.name}/{target}'] = result
    return {'status': 'PASS', 'pid': expected, 'touches': reports}


def replay_system_back(directory, expected, *, expected_component=None, settings_layout='legacy'):
    directory = Path(directory)
    reports = {}
    for target in POINTS:
        result = receipt(directory, target, expected, target == 'settings', expected_component=expected_component, settings_layout=settings_layout)
        path = directory / f'pre-tap-{target}.json'
        require(json.loads(path.read_text()) == result, 'System Back pre-action receipt mismatch: ' + str(path))
        reports[target] = result
    return reports


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('directory', type=Path)
    p.add_argument('--target', choices=POINTS)
    p.add_argument('--pid')
    p.add_argument('--system-back', action='store_true')
    p.add_argument('--settings-layout', choices=SETTINGS_LAYOUTS, default='legacy')
    p.add_argument('--expected-sdk', choices=('33','36'), default='33')
    args = p.parse_args()
    try:
        if args.target:
            if not args.pid:
                p.error('--target requires --pid')
            touch(args.directory, args.target, args.pid, system_back=args.system_back, settings_layout=args.settings_layout, expected_sdk=args.expected_sdk)
        else:
            if args.pid or args.system_back:
                p.error('--pid and --system-back require --target')
            print(json.dumps(replay(args.directory, settings_layout=args.settings_layout), indent=2))
    except (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
        p.exit(1, f'Menu touch guard failed: {error}\n')


if __name__ == '__main__':
    main()
