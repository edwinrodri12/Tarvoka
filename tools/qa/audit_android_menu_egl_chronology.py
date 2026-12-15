#!/usr/bin/env python3
"""Read cumulative menu-cycle logs without counting the same EGL event twice.

Only the fixed three-cycle, successful menu QA format is supported. This
correlates archived events with captured frames, not driver causation.
"""
import argparse
import json
import re
import zipfile
from pathlib import Path

from analyze_android_resume_archive import LINE, MAX_MEMBER, frame, need, sha
from audit_qa_apk_signatures import audit_archive


def events(raw, pid):
    result = []
    for line in raw.decode('utf-8', errors='replace').splitlines():
        match = LINE.match(line)
        if not match or match[2] != pid:
            continue
        tag, message = match[1].strip(), match[3]
        if tag == 'Godot' and message.startswith('OnResume:'):
            kind = 'resume'
        elif tag == 'Godot' and message.startswith('OnPause:'):
            kind = 'pause'
        elif tag == 'GLThread' and 'eglSwapBuffers failed: EGL_BAD_SURFACE' in message:
            kind = 'egl_bad_surface'
        else:
            continue
        result.append((kind, message))
    return result


def cycles(logs, pid):
    need(len(logs) == 3 and re.fullmatch(r'[1-9][0-9]*', pid), 'Expected three logs and a valid original PID')
    previous = []
    for i, raw in enumerate(logs, 1):
        current = events(raw, pid)
        lifecycle = [kind for kind, _ in current if kind != 'egl_bad_surface']
        need(lifecycle == ['resume'] + ['pause', 'resume'] * i, 'Unexpected lifecycle sequence in cycle ' + str(i))
        need(current[:len(previous)] == previous, 'Cumulative log history changed or truncated')
        previous = current
    result = [dict(cycle=i, paused=0, after_resume=0) for i in range(1, 4)]
    cycle, state, before = 0, None, 0
    for kind, _ in previous:
        if kind == 'pause':
            cycle += 1
            state = 'paused'
        elif kind == 'resume':
            state = 'after_resume'
        elif cycle == 0:
            before += 1
        else:
            result[cycle-1][state] += 1
    return dict(before_first_pause=before, cycles=result,
                total_egl=sum(kind == 'egl_bad_surface' for kind, _ in previous))


def audit(evidence, apk_archive):
    verified = audit_archive(apk_archive)
    with zipfile.ZipFile(evidence) as z, zipfile.ZipFile(apk_archive) as a:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid menu archive')

        def read(name):
            member = z.getinfo(name)
            need(member.file_size <= MAX_MEMBER, 'Oversized menu evidence member')
            return z.read(member)

        def text(name):
            return read(name).decode('utf-8').strip()

        for name in ('source_commit.txt', 'main-source.sha256', 'apk.sha256'):
            need(read(name) == a.read(name), 'Menu/APK context mismatch: ' + name)
        need(text('apk.sha256').split()[0] == verified['apk_sha256'], 'Menu APK digest mismatch')
        mode = text('network-mode.txt')
        need(mode in ('normal', 'offline') and text('requested-cycles.txt') == '3', 'Unsupported menu QA mode')
        pid = text('launch-pid.txt')
        cold = text('relaunch-pid.txt')
        need(re.fullmatch(r'[1-9][0-9]*', pid) and re.fullmatch(r'[1-9][0-9]*', cold) and pid != cold, 'Invalid PID transition')
        home = frame(read('launch.png'))
        need(not home['uniform'], 'Invalid Home frame')
        logs, recovered = [], []
        for i in range(1, 4):
            prefix = f'cycle-{i:02d}/'
            need(text(prefix+'resume-pid.txt') == text(prefix+'navigation-pid.txt') == pid, 'Same-process PID mismatch')
            trace = json.loads(read(prefix+'resume-readiness.json'))
            rows = trace['samples']
            need(trace['stage'] == 'resume' and trace['expected_pid'] == pid and trace['status'] == 'PASS' and 2 <= len(rows) <= 25,
                 'Invalid resume trace')
            need([r['status'] for r in rows[-2:]] == ['READY', 'READY'] and [r['consecutive'] for r in rows[-2:]] == [1, 2], 'Missing accepted pair')
            for index, row in enumerate(rows[-2:], len(rows)-1):
                need(row['file'] == f'resume-attempt-{index:02d}.png', 'Unexpected frame name')
                sample = frame(read(prefix+row['file']))
                need(not sample['uniform'] and sample['sha256'] == row['evidence']['sha256'], 'Accepted sample mismatch')
            final = frame(read(prefix+'resume.png'))
            need(final['sha256'] == sample['sha256'], 'Final frame differs from sample')
            recovered.append(dict(cycle=i, frame_sha256=final['sha256'], exact_home=final['sha256'] == home['sha256']))
            logs.append(read(prefix+'navigation-process-logcat.txt'))
        chronology = cycles(logs, pid)
        return dict(schema=1, mode=mode, original_pid=pid, cold_pid=cold,
                    apk_sha256=verified['apk_sha256'], source_commit=text('source_commit.txt'),
                    cumulative_log_sha256=[sha(raw) for raw in logs], recovered=recovered, **chronology,
                    scope='Successful three-cycle menu evidence; no driver causation or hardware certification')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk_archive', type=Path)
    p.add_argument('evidence', type=Path, nargs='+')
    args = p.parse_args()
    try:
        print(json.dumps([dict(archive=x.name, **audit(x, args.apk_archive)) for x in args.evidence], indent=2))
    except (ValueError, OSError, KeyError, TypeError, IndexError, zipfile.BadZipFile) as exc:
        p.exit(1, 'Menu EGL chronology failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
