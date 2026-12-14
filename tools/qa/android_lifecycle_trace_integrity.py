"""Replay all lifecycle captures, including rejected navigation/readiness attempts.

The archived bytes and claimed decision must agree. This is consistency QA,
not attestation of an untrusted runner or physical-device certification.
"""
import hashlib
import re
from pathlib import Path


def require(ok, message):
    if not ok:
        raise ValueError(message)


def verify_attempts(root, stage, pid, rows, frame, delta, reference=None):
    root = Path(root)
    nav = reference is not None
    require(stage in (('settings', 'return') if nav else ('launch', 'resume', 'relaunch')),
            'Unexpected lifecycle trace stage')
    require(isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid lifecycle PID')
    require(isinstance(rows, list) and 2 <= len(rows) <= (16 if nav else 25), 'Invalid trace length')
    expected = set()
    streak = 0
    for i, row in enumerate(rows, 1):
        name = f'{stage}-attempt-{i:02d}.png'
        require(isinstance(row, dict) and row.get('file') == name and row.get('pid') == pid,
                'Lifecycle attempt filename/PID mismatch: ' + name)
        require(nav or row.get('attempt') == i, 'Readiness attempt index mismatch: ' + name)
        path = root / name
        require(path.is_file() and not path.is_symlink(), 'Missing or unsafe lifecycle capture: ' + name)
        raw_sha = hashlib.sha256(path.read_bytes()).hexdigest()
        require(row.get('capture_sha256') == raw_sha, 'Lifecycle capture digest mismatch: ' + name)
        expected.add(name)
        try:
            sha, sample = frame(path)
        except (OSError, ValueError, RuntimeError):
            require(row.get('status') == 'REJECT' and isinstance(row.get('reason'), str) and row['reason']
                    and 'evidence' not in row and 'fraction' not in row
                    and (row.get('consecutive') == 0 if nav else 'consecutive' not in row),
                    'Invalid rejected capture evidence: ' + name)
            streak = 0
            continue
        require(sha == raw_sha and isinstance(row.get('evidence'), dict)
                and row['evidence'].get('sha256') == raw_sha and 'reason' not in row,
                'Lifecycle frame evidence mismatch: ' + name)
        if nav:
            fraction = delta(reference, sample)
            claimed = row.get('fraction')
            require(type(claimed) in (float, int) and abs(fraction - claimed) <= .000051,
                    'Navigation delta mismatch: ' + name)
            matches = fraction >= .20 if stage == 'settings' else fraction <= .08
        else:
            matches = True
        streak = streak + 1 if matches else 0
        status = ('MATCH' if nav else 'READY') if matches else 'REJECT'
        require(row.get('status') == status and row.get('consecutive') == streak,
                'Lifecycle decision/streak mismatch: ' + name)
        require(streak < 2 or i == len(rows), 'Trace continued after acceptance: ' + name)
    require(streak == 2, 'Missing two consecutive successful frames: ' + stage)
    require({p.name for p in root.glob(stage + '-attempt-*.png')} == expected,
            'Lifecycle capture inventory mismatch: ' + stage)
    return rows[-1]['capture_sha256']
