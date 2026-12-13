#!/usr/bin/env python3
"""Offline consistency audit of the four extracted Android lifecycle artifacts.
Not proof of Settings identity, gameplay, physical hardware or artifact authenticity.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageStat
from check_android_menu_identity import check as menu_identity

APK = 'TARVOKA-playable-emulator-qa.apk'
PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'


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


def trace(directory, stage, pid, reference=None):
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
    require(all(r['file'] == f'{stage}-attempt-{i:02d}.png' for i, r in enumerate(rows, 1)),
            'Unexpected sample file identity')
    status = 'MATCH' if nav else 'READY'
    require([r['consecutive'] for r in rows[-2:]] == [1, 2]
            and all(r['status'] == status for r in rows[-2:]), 'Missing consecutive successful frames')
    for row in rows[-2:]:
        sha, sample = frame(directory / row['file'])
        require(row['evidence']['sha256'] == sha, 'Sample SHA mismatch')
        if nav:
            d = delta(reference, sample)
            require(abs(d - row['fraction']) <= .000051 and (d >= .20 if stage == 'settings' else d <= .08),
                    'Navigation delta mismatch')
    sha, sample = frame(directory / (stage + '.png'))
    require(sha == rows[-1]['evidence']['sha256'], 'Accepted frame differs from trace')
    return sha, sample


def offline(directory, stage):
    require(read(directory / (stage + '-airplane.txt')) == 'enabled', 'Airplane mode disabled')
    require(read(directory / (stage + '-wifi.txt')) == '0', 'Wi-Fi enabled')
    lines = [s.strip() for s in read(directory / (stage + '-connectivity.txt')).splitlines()
             if s.strip().startswith('Active default network:')]
    require(lines == ['Active default network: none'], 'Default network not uniquely disconnected')


def audit_mode(root, mode, checkout, apk_sha):
    require(read(root / 'network-mode.txt') == mode and read(root / 'requested-cycles.txt') == '3', 'Mode/cycles mismatch')
    require(read(root / 'source_commit.txt') == checkout, 'Lifecycle checkout mismatch')
    receipt(root / 'apk.sha256', APK, apk_sha)
    require('1' in read(root / 'device-qemu.txt').splitlines() and 'x86_64' in read(root / 'device-abis.txt').split(',')
            and read(root / 'device-sdk.txt') == '33', 'Not expected emulator')
    require(read(root / 'install.txt') == 'Success' or 'Success' in read(root / 'install.txt').splitlines(), 'Install missing')
    require(PACKAGE + '/' in read(root / 'launcher.txt').splitlines()[-1], 'Launcher mismatch')
    pid, cold = [read(root / (stage + '-pid.txt')) for stage in ('launch', 'relaunch')]
    require(all(re.fullmatch(r'[1-9][0-9]*', p) for p in (pid, cold)) and pid != cold, 'Invalid PID transition')
    home_sha, home = trace(root, 'launch', pid)
    cold_sha, _ = trace(root, 'relaunch', cold)
    stages = [(root, s) for s in ('before-launch', 'launch', 'launch-after', 'relaunch', 'relaunch-after', 'final')]
    cycles = []
    for i in range(1, 4):
        d = root / f'cycle-{i:02d}'
        require(all(read(d / (s + '-pid.txt')) == pid for s in ('resume', 'navigation')), 'Same-process resume failed')
        require(PACKAGE + '/' not in read(d / 'background-resumed.txt'), 'Background transition failed')
        resume_sha, resume = trace(d, 'resume', pid)
        settings_sha, settings = trace(d, 'settings', pid, home)
        return_sha, returned = trace(d, 'return', pid, home)
        require(delta(home, resume) <= .08, 'Resume does not match initial menu')
        cycles.append(dict(resume=resume_sha, settings=settings_sha, returned=return_sha,
                           settings_delta=delta(home, settings), return_delta=delta(home, returned)))
        stages.extend((d, s) for s in ('resume', 'resume-after', 'before-navigation', 'settings', 'return'))
    back = root / 'system-back'
    require(read(back / 'return-method.txt') == 'KEYCODE_BACK', 'Missing actual system Back method')
    for stage in ('before', 'settings', 'navigation'):
        require(read(back / (stage + '-pid.txt')) == pid, 'System Back changed process')
        require(any(PACKAGE + '/' in l and re.search(r'mResumedActivity|topResumedActivity|ResumedActivity:',l)
                    for l in read(back / (stage + '-activities.txt')).splitlines()), 'System Back activity not resumed')
        current = [l.strip() for l in read(back / (stage + '-displays.txt')).splitlines()
                   if l.strip().startswith('mCurrentFocus=')]
        require(len(current) == 1 and current[0].startswith('mCurrentFocus=Window{')
                and PACKAGE + '/' in current[0] and not re.search(r'Application Not Responding:|Application Error:',current[0]),
                'System Back focus mismatch')
    back_home_sha, back_home = frame(back / 'resume.png')
    require(delta(home, back_home) <= .08, 'System Back precondition is not Home')
    back_settings_sha, back_settings = trace(back, 'settings', pid, home)
    back_return_sha, back_return = trace(back, 'return', pid, home)
    for name, target in (('resume','home'),('settings','settings'),('return','home')):
        menu_identity(back / (name + '.png'), target)
    for stage, target in (('settings','settings'),('return','home')):
        samples = json.loads(read(back / (stage + '-trace.json')))['samples']
        for row in samples[-2:]:
            menu_identity(back / row['file'], target)
    stages.extend((back, s) for s in ('before-navigation','settings','return'))
    back_report = dict(pid=pid, before=back_home_sha, settings=back_settings_sha,
                       returned=back_return_sha, return_delta=delta(home,back_return))
    require(read(root / 'resume-last-cycle.txt') == 'cycle-03/resume.png'
            and digest(root / 'resume.png') == cycles[-1]['resume'], 'Root resume copy mismatch')
    report = json.loads(read(root / 'frame-receipt.json'))
    require(report['status'] == 'PASS' and report['physical_phone'] is False, 'Invalid frame receipt')
    for stage, sha in [('launch', home_sha), ('resume', cycles[-1]['resume']), ('relaunch', cold_sha)]:
        require(report['frames'][stage]['sha256'] == sha, 'Root frame receipt SHA mismatch')
    expected = {d / (s + suffix) for d, s in stages for suffix in ('-airplane.txt', '-wifi.txt', '-connectivity.txt')}
    observed = {p for suffix in ('-airplane.txt', '-wifi.txt', '-connectivity.txt') for p in root.rglob('*' + suffix)}
    require(observed == (expected if mode == 'offline' else set()), 'Unexpected network receipt inventory')
    if mode == 'offline':
        for d, s in stages:
            offline(d, s)
    require(not any(PACKAGE in line and re.search(r'am_crash|am_anr', line) for line in read(root / 'events.txt').splitlines()), 'Crash or ANR recorded')
    return dict(pid=pid, relaunch_pid=cold, cycles=cycles, system_back=back_report, offline_snapshots=len(stages) if mode == 'offline' else 0)


def audit(checkout, apk_dir, build, normal, disconnected):
    require(re.fullmatch(r'[0-9a-f]{40}', checkout), 'Expected full checkout SHA')
    sha = digest(apk_dir / APK)
    for d in (apk_dir, build):
        require(read(d / 'source_commit.txt') == checkout, 'Build checkout mismatch')
    receipt(apk_dir / 'apk.sha256', APK, sha)
    receipt(build / 'apk.sha256', 'build/' + APK, sha)
    return dict(status='PASS', checkout=checkout, apk_sha256=sha,
                normal=audit_mode(normal, 'normal', checkout, sha),
                offline=audit_mode(disconnected, 'offline', checkout, sha),
                scope='Archived consistency only; inspect Settings visually; not gameplay or physical device certification')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('checkout')
    for arg in ('apk_dir', 'build', 'normal', 'offline'):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.checkout, args.apk_dir, args.build, args.normal, args.offline), indent=2))
    except (ValueError, OSError, KeyError, TypeError, IndexError) as exc:
        parser.exit(1, f'Lifecycle artifact audit failed: {exc}\n')


if __name__ == '__main__':
    main()
