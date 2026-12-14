#!/usr/bin/env python3
"""Read-only eligibility check for an isolated ARM64 16 KiB Android lab device.

Does not install, launch, clear, uninstall or change any device setting.
A pass is permission to consider a separate controlled runtime experiment,
not a runtime certification or proof of physical rather than virtual hardware.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from audit_android_native_symbols import CANDIDATE, sha

PACKAGE = 'com.edwinrodri12.tarvoka'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def adb_reader(serial):
    require(bool(serial) and not serial.startswith('-') and not any(c.isspace() for c in serial), 'Invalid explicit ADB serial')
    def run(*args):
        result = subprocess.run(['adb', '-s', serial, *args], capture_output=True, text=True, timeout=20, check=True)
        return result.stdout.strip()
    return run


def inspect(run):
    require(run('get-state') == 'device', 'ADB device is not ready')
    page_size = run('shell', 'getconf', 'PAGE_SIZE')
    sdk = run('shell', 'getprop', 'ro.build.version.sdk')
    abi = run('shell', 'getprop', 'ro.product.cpu.abilist').split(',')
    machine = run('shell', 'uname', '-m')
    emulator = [run('shell', 'getprop', prop) for prop in ('ro.kernel.qemu', 'ro.boot.qemu')]
    require(page_size.isdecimal() and sdk.isdecimal() and abi and all(re.fullmatch(r'[A-Za-z0-9_-]+', a) for a in abi), 'Malformed device capability output')
    require(all(v in ('', '0', '1') for v in emulator), 'Unexpected emulator property')
    current = run('shell', 'am', 'get-current-user')
    users_output = run('shell', 'pm', 'list', 'users')
    users = re.findall(r'UserInfo\{(\d+):', users_output)
    require(current.isdecimal() and users and current in users and len(users) == len(set(users)), 'Could not establish all Android users')
    installed = []
    for user in sorted(users, key=int):
        packages = run('shell', 'pm', 'list', 'packages', '--user', user, '-u', PACKAGE)
        require(all(re.fullmatch(r'package:[A-Za-z0-9_.]+', x) for x in packages.splitlines()), 'Unexpected package inventory output')
        if 'package:' + PACKAGE in packages.splitlines():
            installed.append(int(user))
    blockers = []
    if int(page_size) != 16384:
        blockers.append('device_page_size_not_16k')
    if machine != 'aarch64' or 'arm64-v8a' not in abi:
        blockers.append('device_not_native_arm64')
    if int(sdk) < 35:
        blockers.append('device_below_api35_lab_policy')
    if installed:
        blockers.append('package_already_registered_on_device')
    return {'scope': 'read_only_device_eligibility_not_runtime_certification',
            'device_page_size': int(page_size), 'sdk': int(sdk), 'machine': machine,
            'abis': abi, 'emulator_flag_reported': '1' in emulator,
            'android_user_count': len(users), 'package_registered_user_ids': installed,
            'blockers': blockers, 'eligible_for_separate_lab_review': not blockers,
            'device_modified': False, 'runtime_certified': False,
            'limits': ['Device shell page size is not proof of application linker mode.',
                       'No emulator flag is not proof of physical hardware.',
                       'Re-run immediately before an isolated install; package state may change.']}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--serial', required=True)
    p.add_argument('--apk', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    a = p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(), 'Report must be a new path')
        require(sha(a.apk) == CANDIDATE, 'Wrong signed laboratory APK')
        report = inspect(adb_reader(a.serial))
        report.update(apk_sha256=CANDIDATE, serial_sha256=hashlib.sha256(a.serial.encode()).hexdigest())
        with a.out.open('x', encoding='utf-8') as f:
            json.dump(report, f, indent=2)
            f.write('\n')
        if not report['eligible_for_separate_lab_review']:
            p.exit(1, 'BLOCKED: device is not eligible for this isolated laboratory\n')
        print('PASS read-only device preflight; no app installed or executed')
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        p.exit(2, 'Device preflight failed: ' + str(e) + '\n')


if __name__ == '__main__':
    main()
