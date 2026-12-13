"""Bind every archived battle capture to its trace, including rejected attempts.

This checks archive consistency, not the authenticity of an untrusted runner.
The caller separately replays image semantics and saved-state evidence.
"""
import hashlib
import re
from pathlib import Path


def require(ok, message):
    if not ok:
        raise ValueError(message)


def verify_attempts(root, stage, pid, rows):
    root = Path(root)
    require(isinstance(stage, str) and re.fullmatch(r'[a-z][a-z0-9-]*', stage), 'Invalid trace stage')
    require(isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid trace PID')
    require(isinstance(rows, list) and 2 <= len(rows) <= 25, 'Bad trace length: ' + stage)
    expected = set()
    streak = ready = rejected = 0
    for i, row in enumerate(rows, 1):
        name = f'{stage}-attempt-{i:02d}.png'
        require(isinstance(row, dict) and row.get('file') == name and row.get('pid') == pid,
                'Trace filename/PID mismatch: ' + stage)
        path = root / name
        require(path.is_file() and not path.is_symlink(), 'Missing or unsafe trace capture: ' + name)
        raw_sha = hashlib.sha256(path.read_bytes()).hexdigest()
        require(raw_sha == row.get('capture_sha256'), 'Trace capture digest mismatch: ' + name)
        expected.add(name)
        if row.get('status') == 'READY':
            require(isinstance(row.get('evidence'), dict) and row['evidence'].get('sha256') == raw_sha,
                    'Frame evidence mismatch: ' + stage)
            require('reason' not in row, 'Accepted frame has rejection reason: ' + name)
            ready += 1
            streak += 1
            require(streak < 2 or i == len(rows), 'Trace continued after readiness: ' + stage)
        else:
            require(row.get('status') == 'REJECT' and isinstance(row.get('reason'), str) and row['reason'],
                    'Invalid rejection evidence: ' + name)
            require('evidence' not in row and 'delta' not in row and 'hud_clear' not in row,
                    'Rejected frame has accepted evidence: ' + name)
            rejected += 1
            streak = 0
    require(streak == 2, 'Missing two accepted frames: ' + stage)
    require({p.name for p in root.glob(stage + '-attempt-*.png')} == expected,
            'Trace capture inventory mismatch: ' + stage)
    return {'ready': ready, 'rejected': rejected, 'captures': len(rows)}
