#!/usr/bin/env python3
"""Replay a post-failure receipt; never turn it into a gameplay PASS.

All paths and commands are fixed, and no ADB or external process is used.
This checks archive consistency, not attestation of the original runner.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

from android_battle_failure_diagnostics import COMMANDS, MAX_BYTES, compare_saves
from classify_android_battle_failure import classify


def require(ok, message):
    if not ok:
        raise ValueError(message)


def check_file(root, name, record):
    path = root / name
    require(not path.is_symlink() and path.is_file(), 'Missing or unsafe diagnostic file: ' + name)
    require(type(record.get('size')) is int and 0 <= record['size'] <= MAX_BYTES,
            'Invalid diagnostic size: ' + name)
    require(path.stat().st_size == record['size'], 'Diagnostic size mismatch: ' + name)
    require(hashlib.sha256(path.read_bytes()).hexdigest() == record.get('sha256'),
            'Diagnostic digest mismatch: ' + name)


def audit(out):
    out = Path(out)
    root = out / 'failure-diagnostics'
    require(not root.is_symlink() and root.is_dir(), 'Missing or unsafe diagnostics directory')
    receipt = root / 'receipt.json'
    require(receipt.is_file() and not receipt.is_symlink() and receipt.stat().st_size <= MAX_BYTES,
            'Missing or oversized diagnostic receipt')
    report = json.loads(receipt.read_text())
    require(isinstance(report, dict) and report.get('schema') == 1 and
            report.get('status') == 'FAILURE_DIAGNOSTICS' and report.get('physical_phone') is False,
            'Invalid diagnostic receipt')
    require(not (out / 'active-battle-receipt.json').exists(), 'Failure archive contains completion receipt')
    require(isinstance(report.get('original_failure'), str) and len(report['original_failure']) <= 1000,
            'Invalid failure message')
    rows = report['commands']
    require(isinstance(rows, dict) and set(COMMANDS) <= set(rows) <= set(COMMANDS) | {'process-logcat.txt'},
            'Unexpected diagnostic command inventory')
    expected = dict(COMMANDS)
    pid_row = rows['pid.txt']
    if pid_row.get('status') == 'OK':
        check_file(root, 'pid.txt', pid_row)
        pid = (root / 'pid.txt').read_text(errors='replace').strip()
        if re.fullmatch(r'[1-9][0-9]*', pid):
            expected['process-logcat.txt'] = ('logcat', '-d', '--pid=' + pid, '-v', 'brief')
    require(set(rows) == set(expected), 'PID-scoped log inventory mismatch')
    files = {'receipt.json'}
    errors = 0
    for name, command in expected.items():
        row = rows[name]
        require(isinstance(row, dict) and row.get('command') == list(command),
                'Unexpected diagnostic command: ' + name)
        if row.get('status') == 'OK':
            require(set(row) == {'command', 'status', 'size', 'sha256', 'truncated'} and
                    type(row['truncated']) is bool and (not row['truncated'] or row['size'] == MAX_BYTES),
                    'Invalid capture metadata: ' + name)
            check_file(root, name, row)
            files.add(name)
        else:
            require(row.get('status') == 'ERROR' and set(row) <= {'command', 'status', 'error', 'stdout', 'stderr'} and
                    isinstance(row.get('error'), str) and 0 < len(row['error']) <= 500,
                    'Invalid command failure: ' + name)
            errors += 1
            for field in ('stdout', 'stderr'):
                if field in row:
                    capture = row[field]
                    filename = f'{name}.{field}'
                    require(isinstance(capture, dict) and set(capture) == {'file', 'size', 'sha256'} and
                            capture['file'] == filename, 'Unexpected partial output path: ' + name)
                    check_file(root, filename, capture)
                    files.add(filename)
    require({p.name for p in root.iterdir()} == files, 'Diagnostic file inventory mismatch')
    comparison = compare_saves(out, root, rows)
    require(comparison == report['save_comparison'], 'Save comparison mismatch')
    classification = classify(out, diagnostic_only=True)
    require(classification == report['classification'], 'Failure classification mismatch')
    require(classification['certifies_recovery'] is False, 'Failure cannot certify recovery')
    return {'status': 'FAILURE_EVIDENCE_VERIFIED', 'certifies_recovery': False,
            'receipt_sha256': hashlib.sha256(receipt.read_bytes()).hexdigest(),
            'commands': len(rows), 'command_errors': errors, 'files': len(files),
            'classification': classification, 'save_comparison': comparison}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('android_directory', type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.android_directory), indent=2))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        parser.exit(1, 'Failure evidence audit failed: ' + str(error) + '\n')


if __name__ == '__main__':
    main()
