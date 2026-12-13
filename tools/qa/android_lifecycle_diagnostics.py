#!/usr/bin/env python3
"""Summarize archived API-33 menu diagnostics; not a functional or FPS gate."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from zipfile import ZipFile, BadZipFile

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
APK = 'TARVOKA-playable-emulator-qa.apk'
STAGES = ('launch', 'cycle-01/resume', 'cycle-02/resume', 'cycle-03/resume', 'relaunch')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def match(text, pattern):
    rows = re.findall(pattern, text, re.M)
    require(len(rows) == 1, 'Missing or ambiguous diagnostic field: ' + pattern)
    return rows[0]


def sha256(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def summarize(path):
    with ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), 'Duplicate archive member')

        def read(name):
            entry = z.getinfo(name)
            require(entry.file_size <= 2 * 1024 * 1024, 'Oversized diagnostic: ' + name)
            return z.read(entry).decode('utf-8').strip()

        mode = read('network-mode.txt')
        checkout = read('source_commit.txt')
        apk = read('apk.sha256').split()
        require(mode in ('normal', 'offline') and read('requested-cycles.txt') == '3', 'Wrong lifecycle mode/cycles')
        require(re.fullmatch(r'[0-9a-f]{40}', checkout) and len(apk) == 2 and
                re.fullmatch(r'[0-9a-f]{64}', apk[0]) and apk[1] == APK, 'Invalid build provenance')
        require('1' in read('device-qemu.txt').splitlines() and read('device-sdk.txt') == '33' and
                'x86_64' in read('device-abis.txt').split(','), 'Not the pinned QA emulator')
        rows = []
        for stage in STAGES:
            pid = read(stage + '-pid.txt')
            require(re.fullmatch(r'[1-9][0-9]*', pid), 'Invalid PID: ' + stage)
            mem, gfx = (read(stage + suffix) for suffix in ('-meminfo.txt', '-gfxinfo.txt'))
            for text, header in ((mem, 'MEMINFO in'), (gfx, 'Graphics info for')):
                identity = match(text, r'^\*\* ' + header + r' pid (\d+) \[([^\]]+)\] \*\*$')
                require(identity == (pid, PACKAGE), 'Wrong diagnostic process: ' + stage)
            pss, rss, swap = map(int, match(mem, r'^\s*TOTAL PSS:\s+(\d+)\s+TOTAL RSS:\s+(\d+)\s+TOTAL SWAP PSS:\s+(\d+)\s*$'))
            heap = list(map(int, match(mem, r'^\s*Native Heap\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s*$')))
            epoch = int(match(gfx, r'^Stats since: (\d+)ns$'))
            frames = int(match(gfx, r'^Total frames rendered: (\d+)$'))
            jank = int(match(gfx, r'^Janky frames: (\d+) \([\d.]+%\)$'))
            require(jank <= frames, 'Impossible jank count')
            trace = json.loads(read(stage + '-readiness.json'))
            require(isinstance(trace, dict) and isinstance(trace.get('samples'), list), 'Invalid readiness trace')
            samples = trace['samples']
            require(all(isinstance(r, dict) for r in samples), 'Invalid readiness samples')
            require(trace['stage'] == stage.split('/')[-1] and trace['expected_pid'] == pid and
                    trace['status'] == 'PASS' and 2 <= len(samples) <= 25 and
                    [r['status'] for r in samples[-2:]] == ['READY', 'READY'] and
                    [r['consecutive'] for r in samples[-2:]] == [1, 2], 'Invalid readiness receipt: ' + stage)
            elapsed = samples[-1]['elapsed_seconds']
            require(type(elapsed) in (int, float) and math.isfinite(elapsed) and 0 <= elapsed <= 120,
                    'Invalid readiness duration')
            row = dict(stage=stage, pid=pid, readiness_seconds=elapsed, attempts=len(samples),
                       pss_kib=pss, rss_kib=rss, swap_pss_kib=swap, native_heap_alloc_kib=heap[6],
                       android_ui_epoch_ns=epoch, android_ui_frames=frames, android_ui_janky_frames=jank)
            if rows and rows[-1]['pid'] == pid and rows[-1]['android_ui_epoch_ns'] == epoch:
                prev = rows[-1]
                df, dj = frames-prev['android_ui_frames'], jank-prev['android_ui_janky_frames']
                require(0 <= dj <= df, 'Inconsistent cumulative Android UI counters')
                row['android_ui_interval'] = dict(frames=df, janky_frames=dj)
            rows.append(row)
        require(len({r['pid'] for r in rows[:4]}) == 1 and rows[4]['pid'] != rows[0]['pid'],
                'Lifecycle PID continuity mismatch')
        resumes = rows[1:4]
        return dict(mode=mode, checkout=checkout, apk_sha256=apk[0], archive_sha256=sha256(path), stages=rows,
                    resume_pss_change_kib=resumes[-1]['pss_kib']-resumes[0]['pss_kib'],
                    resume_native_alloc_change_kib=resumes[-1]['native_heap_alloc_kib']-resumes[0]['native_heap_alloc_kib'],
                    resume_peak_swap_pss_kib=max(r['swap_pss_kib'] for r in resumes))


def compare(normal, offline):
    a, b = summarize(normal), summarize(offline)
    require(a['mode'] == 'normal' and b['mode'] == 'offline', 'Expected normal then offline archives')
    require((a['checkout'], a['apk_sha256']) == (b['checkout'], b['apk_sha256']), 'Archives use different builds')
    return dict(schema=1, scope='Diagnostic only: emulator samples, Android ViewRoot counters, not Godot FPS or leak certification',
                normal=a, offline=b)


def compare_revisions(reference, candidate):
    """Signed diagnostic differences; never infer causality across runners."""
    metrics = ('readiness_seconds', 'attempts', 'pss_kib', 'rss_kib',
               'swap_pss_kib', 'native_heap_alloc_kib')
    result = {}
    for mode in ('normal', 'offline'):
        old, new = reference[mode], candidate[mode]
        require([r['stage'] for r in old['stages']] == list(STAGES) and
                [r['stage'] for r in new['stages']] == list(STAGES), 'Different stage inventory')
        result[mode] = dict(reference_checkout=old['checkout'], candidate_checkout=new['checkout'],
                            reference_apk_sha256=old['apk_sha256'], candidate_apk_sha256=new['apk_sha256'],
                            stages=[dict(stage=a['stage'], **{m: round(b[m]-a[m], 3) for m in metrics})
                                    for a, b in zip(old['stages'], new['stages'])],
                            resume_native_alloc_change_delta_kib=(new['resume_native_alloc_change_kib']-
                                                                   old['resume_native_alloc_change_kib']))
    return dict(scope='Candidate minus reference; separate emulator runs; no causal or pass/fail inference',
                **result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('normal', type=Path)
    parser.add_argument('offline', type=Path)
    parser.add_argument('--reference', nargs=2, type=Path, metavar=('NORMAL_ZIP', 'OFFLINE_ZIP'))
    args = parser.parse_args()
    try:
        candidate = compare(args.normal, args.offline)
        if args.reference:
            reference = compare(*args.reference)
            candidate['revision_delta'] = compare_revisions(reference, candidate)
        print(json.dumps(candidate, indent=2, allow_nan=False))
    except (ValueError, OSError, KeyError, TypeError, BadZipFile) as error:
        parser.exit(1, f'Lifecycle diagnostics failed: {error}\n')


if __name__ == '__main__':
    main()
