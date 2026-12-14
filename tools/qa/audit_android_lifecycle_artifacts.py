#!/usr/bin/env python3
"""Offline consistency audit of the four extracted Android lifecycle artifacts.
Menu markers and process evidence only; not gameplay, physical hardware or artifact authenticity.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageStat
from check_android_menu_identity import check as menu_identity, layout_target, SETTINGS_LAYOUTS
from check_android_menu_tap import replay, replay_system_back
from android_qa_focus import ACTIVITY, foreground_component
from android_lifecycle_trace_integrity import verify_attempts
from check_android_playable_frames import QA_VIEWPORT, check_frames

APK = 'TARVOKA-playable-emulator-qa.apk'
PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
RUNTIME_ERROR = re.compile(r'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script|SceneShaderGLES3: Program linking failed|shader failed to compile', re.I)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read(path):
    return path.read_text(encoding='utf-8').strip()


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def receipt(path, filename, expected):
    require(read(path).split() == [expected, filename], f'APK receipt mismatch: {path}')


def frame(path):
    with Image.open(path) as im:
        require(im.format == 'PNG' and im.size == (2280, 1080), f'Bad PNG viewport: {path}')
        rgb = im.convert('RGB')
    small = rgb.resize((80, 45), Image.Resampling.BOX)
    gray = small.convert('L')
    tiles = [[ImageStat.Stat(gray.crop((x*20, y*15, (x+1)*20, (y+1)*15))).stddev[0] >= 5
              for x in range(4)] for y in range(3)]
    black = sum(n for n, color in small.getcolors(3600) if max(color) < 8) / 3600
    require(len(small.getcolors(3600)) >= 24 and ImageStat.Stat(gray).stddev[0] >= 8
            and sum(map(sum, tiles)) >= 8 and all(sum(row[x] for row in tiles) >= 2 for x in (0, 3))
            and black <= .45, f'Blank or incomplete frame: {path}')
    return digest(path), rgb.resize((160, 90), Image.Resampling.BOX)


def delta(a, b):
    return sum(max(p) >= 24 for p in ImageChops.difference(a, b).getdata()) / 14400


def trace(directory, stage, pid, reference=None, *, settings_layout='legacy'):
    nav = reference is not None
    suffix = '-trace.json' if nav else '-readiness.json'
    data = json.loads(read(directory / (stage + suffix)))
    require(data['stage'] == stage and data['status'] == 'PASS' and data['expected_pid'] == pid,
            f'Invalid trace identity: {directory}/{stage}')
    rows = data['samples']
    require(isinstance(rows, list) and 2 <= len(rows) <= (16 if nav else 25), 'Invalid trace length')
    limit = 45 if nav else 120
    times = [r['elapsed_seconds'] for r in rows]
    require(all(type(t) in (int, float) and math.isfinite(t) and 0 <= t <= limit for t in times)
            and times == sorted(times), 'Invalid sample timing')
    accepted_sha = verify_attempts(directory, stage, pid, rows, frame, delta, reference)
    sha, sample = frame(directory / (stage + '.png'))
    require(sha == accepted_sha, 'Accepted frame differs from trace')
    target = layout_target('settings' if stage == 'settings' else 'home', settings_layout)
    # A visually different frame is not necessarily Settings. The final two
    # accepted frames must independently contain the expected menu markers.
    for row in rows[-2:]:
        menu_identity(directory / row['file'], target)
    return sha, sample


def offline(directory, stage):
    require(read(directory / (stage + '-airplane.txt')) == 'enabled', 'Airplane mode disabled')
    require(read(directory / (stage + '-wifi.txt')) == '0', 'Wi-Fi enabled')
    lines = [s.strip() for s in read(directory / (stage + '-connectivity.txt')).splitlines()
             if s.strip().startswith('Active default network:')]
    require(lines == ['Active default network: none'], 'Default network not uniquely disconnected')


def audit_boundary(directory, stage, ready=False, runtime=True):
    component = foreground_component(read(directory / (stage + '-activities.txt')),
                                     read(directory / (stage + '-displays.txt')))
    if ready:
        after = foreground_component(read(directory / (stage + '-ready-activities.txt')),
                                     read(directory / (stage + '-ready-displays.txt')))
        require(after == component, 'Activity changed during readiness: ' + stage)
        for suffix in ('-windows.txt', '-ready-windows.txt'):
            require(not re.search(r'Window\{[^}]*ImmersiveModeConfirmation', read(directory / (stage + suffix))),
                    'Immersive confirmation obstructed surface: ' + stage)
    if runtime:
        require(not RUNTIME_ERROR.search(read(directory / (stage + '-process-logcat.txt'))),
                'Runtime error in archived stage: ' + stage)
    return component


def audit_background(directory, pid):
    require(read(directory / 'background-pid.txt') == pid, 'Background process changed')
    raw = read(directory / 'background-activities.txt')
    selected = [line.strip() for line in raw.splitlines() if ACTIVITY.match(line)]
    archived = read(directory / 'background-resumed.txt').splitlines()
    require(selected and selected == [line.strip() for line in archived],
            'Background activity receipt mismatch')
    components = []
    for line in selected:
        value = ACTIVITY.match(line).group(1)
        matches = re.findall(r'(?<![\w.])([\w.]+)/([\w.$]+)(?![\w.$])', value)
        require(len(matches) == 1 and matches[0][0] != PACKAGE,
                'Background transition failed')
        components.append(matches[0])
    require(len(set(components)) == 1, 'Ambiguous background activity')


def audit_mode(root, mode, checkout, apk_sha, *, settings_layout='legacy', expected_sdk='33'):
    from android_qa_focus import expected_qa_sdk
    expected_sdk = expected_qa_sdk(expected_sdk)
    layout_target('settings', settings_layout)
    marker = root / 'settings-layout.txt'
    require((not marker.exists()) if settings_layout == 'legacy' else marker.is_file() and read(marker) == settings_layout,
            'Settings layout receipt mismatch')
    require(read(root / 'network-mode.txt') == mode and read(root / 'requested-cycles.txt') == '3', 'Mode/cycles mismatch')
    require(read(root / 'source_commit.txt') == checkout, 'Lifecycle checkout mismatch')
    receipt(root / 'apk.sha256', APK, apk_sha)
    require('1' in read(root / 'device-qemu.txt').splitlines() and 'x86_64' in read(root / 'device-abis.txt').split(',')
            and read(root / 'device-sdk.txt') == expected_sdk, 'Not expected emulator')
    require('package:' + PACKAGE not in read(root / 'initial-packages.txt').splitlines(), 'QA package already installed')
    require(read(root / 'immersive-confirmation.txt') == 'confirmed', 'Immersive confirmation not recorded')
    require(read(root / 'install.txt') == 'Success' or 'Success' in read(root / 'install.txt').splitlines(), 'Install missing')
    require(PACKAGE + '/' in read(root / 'launcher.txt').splitlines()[-1], 'Launcher mismatch')
    pid, cold = [read(root / (stage + '-pid.txt')) for stage in ('launch', 'relaunch')]
    require(all(re.fullmatch(r'[1-9][0-9]*', p) for p in (pid, cold)) and pid != cold, 'Invalid PID transition')
    component = audit_boundary(root, 'launch', ready=True)
    require(audit_boundary(root, 'relaunch', ready=True) == component, 'Cold relaunch changed activity')
    actions = replay(root, expected_component=component, settings_layout=settings_layout)
    home_sha, home = trace(root, 'launch', pid)
    cold_sha, _ = trace(root, 'relaunch', cold)
    stages = [(root, s) for s in ('before-launch', 'launch', 'launch-after', 'relaunch', 'relaunch-after', 'final')]
    cycles = []
    for i in range(1, 4):
        d = root / f'cycle-{i:02d}'
        require(all(read(d / (s + '-pid.txt')) == pid for s in ('resume', 'navigation')), 'Same-process resume failed')
        audit_background(d, pid)
        require(audit_boundary(d, 'resume', ready=True) == component, 'Resume changed activity')
        require(audit_boundary(d, 'navigation') == component, 'Navigation changed activity')
        resume_sha, resume = trace(d, 'resume', pid)
        settings_sha, settings = trace(d, 'settings', pid, home, settings_layout=settings_layout)
        return_sha, returned = trace(d, 'return', pid, home)
        require(delta(home, resume) <= .08, 'Resume does not match initial menu')
        cycles.append(dict(resume=resume_sha, settings=settings_sha, returned=return_sha,
                           settings_delta=delta(home, settings), return_delta=delta(home, returned)))
        stages.extend((d, s) for s in ('resume', 'resume-after', 'before-navigation', 'settings', 'return'))
    back = root / 'system-back'
    require(read(back / 'return-method.txt') == 'KEYCODE_BACK', 'Missing actual system Back method')
    for stage in ('before', 'settings', 'navigation'):
        require(read(back / (stage + '-pid.txt')) == pid, 'System Back changed process')
        require(audit_boundary(back, stage, runtime=stage == 'navigation') == component,
                'System Back changed activity')
    back_actions = replay_system_back(back, pid, expected_component=component, settings_layout=settings_layout)
    back_home_sha, back_home = frame(back / 'resume.png')
    require(delta(home, back_home) <= .08, 'System Back precondition is not Home')
    back_settings_sha, back_settings = trace(back, 'settings', pid, home, settings_layout=settings_layout)
    back_return_sha, back_return = trace(back, 'return', pid, home)
    for name, target in (('resume','home'),('settings','settings'),('return','home')):
        menu_identity(back / (name + '.png'), layout_target(target, settings_layout))
    stages.extend((back, s) for s in ('before-navigation','settings','return'))
    back_report = dict(pid=pid, before=back_home_sha, settings=back_settings_sha,
                       returned=back_return_sha, return_delta=delta(home,back_return), actions=back_actions)
    require(read(root / 'resume-last-cycle.txt') == 'cycle-03/resume.png'
            and digest(root / 'resume.png') == cycles[-1]['resume'], 'Root resume copy mismatch')
    report = json.loads(read(root / 'frame-receipt.json'))
    require(report == check_frames(root, QA_VIEWPORT), 'Root frame receipt differs from reconstructed evidence')
    for stage, sha in [('launch', home_sha), ('resume', cycles[-1]['resume']), ('relaunch', cold_sha)]:
        require(report['frames'][stage]['sha256'] == sha, 'Root frame receipt SHA mismatch')
    expected = {d / (s + suffix) for d, s in stages for suffix in ('-airplane.txt', '-wifi.txt', '-connectivity.txt')}
    observed = {p for suffix in ('-airplane.txt', '-wifi.txt', '-connectivity.txt') for p in root.rglob('*' + suffix)}
    require(observed == (expected if mode == 'offline' else set()), 'Unexpected network receipt inventory')
    if mode == 'offline':
        for d, s in stages:
            offline(d, s)
    require(read(root / 'stopped-pid-status.txt') == '1' and not (root / 'stopped-pid.txt').read_bytes()
            and not (root / 'stopped-pid-stderr.txt').read_bytes(),
            'Force-stop absence not confirmed')
    require(read(root / 'final-pid.txt') == cold and audit_boundary(root, 'final') == component,
            'Final foreground or PID mismatch')
    require(not RUNTIME_ERROR.search(read(root / 'pre-stop-process-logcat.txt')), 'Runtime error before cold stop')
    read(root / 'final-logcat.txt')  # Required diagnostic; may contain unrelated processes.
    for name in ('events.txt', 'final-events.txt'):
        require(not any(PACKAGE in line and re.search(r'am_crash|am_anr', line) for line in read(root / name).splitlines()),
                'Crash or ANR recorded: ' + name)
    return dict(pid=pid, relaunch_pid=cold, component=component, cycles=cycles, touches=actions['touches'],
                system_back=back_report, offline_snapshots=len(stages) if mode == 'offline' else 0)


def audit(checkout, apk_dir, build, normal, disconnected, *, settings_layout='legacy', expected_sdk='33'):
    require(re.fullmatch(r'[0-9a-f]{40}', checkout), 'Expected full checkout SHA')
    sha = digest(apk_dir / APK)
    for d in (apk_dir, build):
        require(read(d / 'source_commit.txt') == checkout, 'Build checkout mismatch')
    receipt(apk_dir / 'apk.sha256', APK, sha)
    receipt(build / 'apk.sha256', 'build/' + APK, sha)
    return dict(status='PASS', checkout=checkout, apk_sha256=sha,
                normal=audit_mode(normal, 'normal', checkout, sha, settings_layout=settings_layout, expected_sdk=expected_sdk),
                offline=audit_mode(disconnected, 'offline', checkout, sha, settings_layout=settings_layout, expected_sdk=expected_sdk),
                scope='Archived consistency only; inspect Settings visually; not gameplay or physical device certification')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('checkout')
    for arg in ('apk_dir', 'build', 'normal', 'offline'):
        parser.add_argument(arg, type=Path)
    parser.add_argument('--settings-layout', choices=SETTINGS_LAYOUTS, default='legacy')
    parser.add_argument('--expected-sdk', choices=('33','36'), default='33')
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.checkout, args.apk_dir, args.build, args.normal, args.offline, settings_layout=args.settings_layout, expected_sdk=args.expected_sdk), indent=2))
    except (ValueError, OSError, KeyError, TypeError, IndexError) as exc:
        parser.exit(1, f'Lifecycle artifact audit failed: {exc}\n')


if __name__ == '__main__':
    main()
