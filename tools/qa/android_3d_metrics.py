"""Read-only sampled Android QA telemetry, not GPU or release certification.

PSS/RSS are process memory in KiB. Host timings include ADB and the
existing calibration waits; they are not first-frame or input latency.
No sample failure is converted to zero, and no physical FPS is inferred
from Android window UI statistics or a software-rendered emulator.
"""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import time

PKG = 'com.edwinrodri12.tarvoka.playableqa'
SCHEMA = 1
MAX_RAW = 2 * 1024 * 1024
MAX_SAMPLES = 32
LABEL = re.compile(r'[a-z][a-z0-9_-]{0,63}\Z')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_json(raw):
    def pairs(items):
        out = {}
        for key, value in items:
            need(key not in out, 'Duplicate JSON key: ' + key)
            out[key] = value
        return out
    def invalid(value):
        raise ValueError('Non-finite JSON: ' + value)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=invalid)


def parse_meminfo(raw, pid):
    need(isinstance(pid, str) and re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid PID')
    need(isinstance(raw, bytes) and 0 < len(raw) <= MAX_RAW, 'Invalid meminfo size')
    text = raw.decode('utf-8', errors='strict')
    rows = re.findall(r'^\*\* MEMINFO in pid (\d+) \[([^\]\r\n]+)\] \*\*\s*$', text, re.M)
    need(rows == [(pid, PKG)], 'Wrong or ambiguous meminfo process identity')
    result = {}
    # Match labelled Android App Summary values only; a generic TOTAL row
    # varies across releases and is not a safe source for RSS or PSS.
    for label, key, required in [('TOTAL PSS', 'pss_kib', True),
                                 ('TOTAL RSS', 'rss_kib', False),
                                 ('TOTAL SWAP PSS', 'swap_pss_kib', False)]:
        matches = re.findall(r'(?<![\w])' + label + r':\s*([^\s]+)', text)
        need(len(matches) <= 1 and (not required or len(matches) == 1), 'Missing or duplicate ' + label)
        if matches:
            need(re.fullmatch(r'[0-9]+', matches[0]) and len(matches[0]) <= 12, 'Invalid ' + label)
            result[key] = int(matches[0])
        else:
            result[key] = None
    need(result['pss_kib'] > 0, 'Nonpositive process PSS')
    need(result['rss_kib'] is None or result['rss_kib'] >= result['pss_kib'], 'RSS below PSS')
    return result


def parse_launch(raw):
    """am start -W values are ActivityManager report times, not TTI."""
    text = raw.decode('utf-8', errors='strict')
    need(text.splitlines().count('Status: ok') == 1, 'Missing successful activity launch')
    result = {}
    for field in ('ThisTime', 'TotalTime', 'WaitTime'):
        matches = re.findall(r'^' + field + r':\s*([^\s]+)\s*$', text, re.M)
        need(len(matches) <= 1, 'Ambiguous launch timing ' + field)
        if matches:
            need(re.fullmatch(r'-?\d{1,12}', matches[0]), 'Invalid launch timing ' + field)
            value = int(matches[0])
            need(value >= -1, 'Invalid negative launch timing')
            result[field + '_ms'] = None if value == -1 else value
        else:
            result[field + '_ms'] = None
    return result


def summary(rows):
    valid = [r for r in rows if r['status'] == 'sampled']
    result = {'sampled': len(valid), 'unavailable': len(rows) - len(valid)}
    for key in ('pss_kib', 'rss_kib', 'swap_pss_kib'):
        vals = [r['memory'][key] for r in valid if r['memory'][key] is not None]
        result['sampled_peak_' + key] = max(vals) if vals else None
        result['samples_with_' + key] = len(vals)
    return result


class Probe:
    def __init__(self, root, adb, pid_reader, clock=time.monotonic_ns):
        self.root = Path(root) / 'metrics'
        self.root.mkdir(exist_ok=False)
        self.adb = adb
        self.pid_reader = pid_reader
        self.clock = clock
        self.rows = []

    def sample(self, label, pid, host_elapsed_ns):
        need(LABEL.fullmatch(label) and label not in [r['label'] for r in self.rows] and len(self.rows) < MAX_SAMPLES, 'Invalid or repeated metric boundary')
        need(type(host_elapsed_ns) is int and host_elapsed_ns >= 0, 'Invalid host timing')
        row = dict(label=label, pid=pid, host_elapsed_ns=host_elapsed_ns)
        raw = None
        start = self.clock()
        try:
            need(self.pid_reader() == pid, 'PID changed before memory sample')
            raw = self.adb('shell', 'dumpsys', 'meminfo', pid, timeout=12)
            need(isinstance(raw, bytes) and 0 < len(raw) <= MAX_RAW, 'Invalid meminfo size')
            row.update(raw_sha256=sha(raw))
            (self.root / (label + '.meminfo.txt')).write_bytes(raw)
            need(self.pid_reader() == pid, 'PID changed after memory sample')
            row.update(status='sampled', memory=parse_meminfo(raw, pid), error=None)
        except (OSError, subprocess.SubprocessError, ValueError, UnicodeError) as exc:
            # Missing/unsupported metrics are explicit and never a zero peak.
            row.update(status='unavailable', memory=None, error=(type(exc).__name__ + ': ' + str(exc))[:512])
        row.setdefault('raw_sha256', None)
        row['probe_elapsed_ns'] = self.clock() - start
        need(row['probe_elapsed_ns'] >= 0, 'Nonmonotonic probe clock')
        self.rows.append(row)
        # Preserve partial diagnostics if a later gameplay check fails.
        (self.root / 'samples.json').write_text(json.dumps({'schema': SCHEMA, 'samples': self.rows}, indent=2, sort_keys=True) + '\n')
        return row


def replay(root, expected, launches):
    """Bind sample labels/PIDs to the actual accepted gameplay boundaries."""
    root = Path(root)
    data = load_json((root / 'metrics/samples.json').read_bytes())
    need(set(data) == {'schema', 'samples'} and type(data['schema']) is int and data['schema'] == SCHEMA, 'Wrong telemetry schema')
    rows = data['samples']
    need(isinstance(rows, list) and 0 < len(rows) <= MAX_SAMPLES, 'Wrong sample count')
    need([(r['label'], r['pid']) for r in rows] == list(expected), 'Telemetry boundary or PID mismatch')
    need(len({r['label'] for r in rows}) == len(rows), 'Duplicate sample labels')
    names = {'samples.json'}
    for r in rows:
        need(set(r) == {'label', 'pid', 'host_elapsed_ns', 'probe_elapsed_ns', 'status', 'memory', 'error', 'raw_sha256'}, 'Wrong telemetry fields')
        need(LABEL.fullmatch(r['label']) and re.fullmatch(r'[1-9][0-9]*', r['pid']), 'Wrong sample identity')
        need(all(type(r[k]) is int and r[k] >= 0 for k in ('host_elapsed_ns', 'probe_elapsed_ns')), 'Invalid measured duration')
        digest = r['raw_sha256']
        raw = None
        if digest is not None:
            name = r['label'] + '.meminfo.txt'
            raw = (root / 'metrics' / name).read_bytes()
            need(len(raw) <= MAX_RAW and sha(raw) == digest, 'Raw meminfo hash mismatch')
            names.add(name)
        if r['status'] == 'sampled':
            need(raw is not None and r['error'] is None and r['memory'] == parse_meminfo(raw, r['pid']), 'Wrong parsed memory receipt')
        else:
            need(r['status'] == 'unavailable' and r['memory'] is None and isinstance(r['error'], str) and 0 < len(r['error']) <= 512, 'Wrong unavailable receipt')
    need({p.name for p in (root / 'metrics').iterdir()} == names, 'Unexpected telemetry file inventory')
    launch_times = {}
    for stage in launches:
        raw = (root / (stage + '-launch.txt')).read_bytes()
        launch_times[stage] = {'sha256': sha(raw), 'activity_manager': parse_launch(raw)}
    return dict(status='SAMPLED_EMULATOR_METRICS_ONLY', **summary(rows),
                samples_sha256=sha((root / 'metrics/samples.json').read_bytes()),
                samples=rows, launch_times=launch_times,
                first_frame_measured=False, gpu_frame_time_measured=False,
                continuous_peak_measured=False, physical_device_approved=False,
                production_approved=False)


def replay_receipt(root, receipt, expected, *, required=False):
    root = Path(root)
    path = root / 'metrics/samples.json'
    if not path.exists() and 'metrics_sha256' not in receipt:
        need(not required and not path.parent.exists(), 'Missing required metric evidence')
        return None  # Compatibility for historical, not current CLI, receipts.
    need(path.is_file() and sha(path.read_bytes()) == receipt.get('metrics_sha256'), 'Unbound telemetry evidence')
    return replay(root, expected, ['initial', 'resume', 'cold'])
