#!/usr/bin/env python3
"""Classify observable archived Android QA failures, never certify a fix.

A successful receipt is only reported as present. The separate lifecycle
artifact auditor is responsible for accepting actual gameplay evidence.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from PIL import Image

PKG = 'com.edwinrodri12.tarvoka.playableqa'
TAG_PID = re.compile(r'^\s*[VDIWEF]/([^\(]+)\(\s*(\d+)\):\s*(.*)$')
FRAGMENT = re.compile(r'On(Create|Destroy): GodotFragment\{([0-9a-f]+)\}')
DEAD = re.compile(r'Process ' + re.escape(PKG) + r' \(pid (\d+)\) has died')


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_log(root, diagnostic_only=False):
    paths = [root/'failure-diagnostics/logcat.txt']
    if not diagnostic_only:
        paths.append(root/'final-logcat.txt')
    for path in paths:
        if path.is_file():
            return path, path.read_text(errors='replace').splitlines()
    return None, []


def startup_recreation(lines):
    """Require same-PID native evidence, not a generic substring or foreign ANR."""
    events = {}
    deaths = {}
    for i, line in enumerate(lines, 1):
        died = DEAD.search(line)
        if died:
            deaths[died.group(1)] = i
        match = TAG_PID.match(line)
        if not match:
            continue
        tag, pid, message = match.groups()
        tag = tag.strip()
        row = events.setdefault(pid, {'create': [], 'destroy': [], 'cleanup': [],
                                      'singleton': [], 'signal': [], 'controller': []})
        frag = FRAGMENT.search(message) if tag == 'Godot' else None
        if frag:
            row[frag.group(1).lower()].append((i, frag.group(2)))
        if tag == 'godot' and '!_start_success' in message:
            row['cleanup'].append(i)
        if tag == 'godot' and 'Instantiating a new ProjectSettings singleton' in message:
            row['singleton'].append(i)
        if tag == 'libc' and re.search(r'Fatal signal \d+ \(', message):
            row['signal'].append(i)
        if tag.lower() == 'godot' and 'TARVOKA Android render lifecycle:' in message:
            row['controller'].append(i)
    for pid, row in events.items():
        if pid not in deaths:
            continue
        for first, first_id in row['create']:
            for second, second_id in row['create']:
                if first_id == second_id or first >= second:
                    continue
                destroy = next((i for i, frag in row['destroy'] if frag == first_id and first < i < second), None)
                cleanup = next((i for i in row['cleanup'] if destroy is not None and destroy < i < second), None)
                singleton = next((i for i in row['singleton'] if second < i), None)
                signal = next((i for i in row['signal'] if singleton is not None and singleton < i < deaths[pid]), None)
                if cleanup is not None and signal is not None:
                    return {'pid': pid, 'first_fragment': first_id, 'second_fragment': second_id,
                            'lines': {'create': first, 'destroy': destroy, 'unfinished_cleanup': cleanup,
                                      'recreate': second, 'duplicate_singleton': singleton,
                                      'native_signal': signal, 'process_died': deaths[pid]},
                            'controller_log_seen': bool(row['controller'])}
    return None


def black_resume(root):
    trace = root/'battle-resumed-trace.json'
    before = root/'battle-saved-trace.json'
    if not trace.is_file() or not before.is_file() or (root/'battle-resumed.png').exists():
        return None
    rows, prior = (json.loads(p.read_text()) for p in (trace, before))
    if not isinstance(rows, list) or not 2 <= len(rows) <= 25 or not isinstance(prior, list) or not prior:
        return None
    pid = prior[-1].get('pid')
    if prior[-1].get('status') != 'READY' or not isinstance(pid, str) or not re.fullmatch(r'[1-9][0-9]*', pid):
        return None
    saved = root/'battle-saved.png'
    if not saved.is_file() or prior[-1].get('evidence', {}).get('sha256') != sha(saved):
        return None
    with Image.open(saved) as im:
        if im.format != 'PNG' or im.size != (2280,1080) or not any(hi for _,hi in im.convert('RGB').getextrema()):
            return None
    frames = []
    for i, row in enumerate(rows, 1):
        name = f'battle-resumed-attempt-{i:02d}.png'
        if row.get('file') != name or row.get('pid') != pid or row.get('status') != 'REJECT':
            return None
        path = root/name
        with Image.open(path) as im:
            if im.format != 'PNG' or im.size != (2280,1080) or im.convert('RGB').getextrema() != ((0,0),)*3:
                return None
        frames.append({'file': name, 'sha256': sha(path)})
    return {'pid_recorded': pid, 'pre_background_sha256': sha(saved), 'black_frames': frames}


def classify(root, *, diagnostic_only=False):
    root = Path(root)
    log, lines = read_log(root, diagnostic_only)
    report = {'classification': 'INCOMPLETE_OR_OTHER_FAILURE', 'certifies_recovery': False,
              'log_sha256': sha(log) if log else None,
              'launch_frame_present': (root/'launch.png').is_file(),
              'receipt_present': (root/'active-battle-receipt.json').is_file()}
    if report['receipt_present']:
        report['classification'] = 'COMPLETION_RECEIPT_PRESENT_UNVERIFIED'
        return report
    startup = startup_recreation(lines)
    if startup and not report['launch_frame_present']:
        report.update(classification='NATIVE_STARTUP_RECREATION_CRASH', startup=startup)
        return report
    try:
        black = black_resume(root)
    except (OSError, ValueError, TypeError, AttributeError, KeyError):
        black = None
    if black:
        scoped = [m.group(3) for line in lines if (m := TAG_PID.match(line)) and m.group(2) == black['pid_recorded']]
        black['egl_bad_surface_seen'] = any('EGL_BAD_SURFACE' in s for s in scoped)
        black['not_ready_to_draw_seen'] = any('!readyToDraw()' in s for s in scoped)
        report.update(classification='SAME_PID_BLACK_RESUME', resume=black)
    return report


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('android_directory', type=Path)
    args = p.parse_args()
    print(json.dumps(classify(args.android_directory), indent=2))


if __name__ == '__main__':
    main()
