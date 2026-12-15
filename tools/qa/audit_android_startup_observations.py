#!/usr/bin/env python3
"""Audit sampled startup/recovery evidence, not continuous time or physical performance."""
import argparse
from collections import Counter
import hashlib
import io
import json
from pathlib import Path
import re
import zipfile
from PIL import Image

ARCHIVE = '98a6c60f046b7da851dc28a83ef5f4ae9fdf91c87bf492b5a5920fb652b6466c'
SOURCE = '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131'
TREE = '0928c3b96ab19ddc81765ff31877d5029f116d51'
APK = '4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce'
SPLASH = '473ba01566f9759fe19333d06dac732f0a72de69adafd48d44f1274a2520f4cf'
PKG = 'com.edwinrodri12.tarvoka.playableqa'
COMPONENT = PKG + '/com.godot.game.GodotApp'


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def launch_times(text, kind):
    def field(key):
        matches = re.findall(r'^' + key + r': (.+)$', text, re.M)
        need(len(matches) == 1, 'Missing/ambiguous launch field: ' + key)
        return matches[0]
    need(field('Status') == 'ok' and field('LaunchState') == kind and field('Activity') == COMPONENT,
         'Wrong launch identity/state')
    total, wait = field('TotalTime'), field('WaitTime')
    need(total.isdecimal() and wait.isdecimal() and 0 <= int(total) <= int(wait), 'Invalid launch time')
    return dict(launch_state=kind, android_total_ms=int(total), android_wait_ms=int(wait))


def pixel_stats(raw):
    try:
        with Image.open(io.BytesIO(raw)) as im:
            need(im.format == 'PNG' and im.size == (2280, 1080), 'Unexpected frame format/size')
            pixels = im.convert('RGB').crop((0, 0, 2280, 1014))
            colors = pixels.getcolors(pixels.width * pixels.height)
            need(colors is not None, 'Invalid color histogram')
            n, rgb = max(colors)
            size = pixels.width * pixels.height
            return dict(unique_colors=len(colors), modal_rgb=list(rgb), modal_fraction=n/size,
                        near_black_fraction=sum(c for c, p in colors if max(p) <= 8)/size)
    except OSError as error:
        raise ValueError('Undecodable frame') from error


def phase_log(lines, pid, expected_ms):
    start = [i for i, s in enumerate(lines) if 'Start proc ' + pid + ':' + PKG + '/' in s]
    need(len(start) == 1, 'Missing/ambiguous process start')
    def own(s):
        return re.search(r'\(\s*' + pid + r'\):', s) is not None
    events = [(i, s) for i, s in enumerate(lines) if i >= start[0] and own(s)]
    def once(marker):
        rows = [i for i, s in events if marker in s]
        need(len(rows) == 1, 'Missing/ambiguous ' + marker)
        return rows[0]
    setup, loop = once('OnGodotSetupCompleted'), once('OnGodotMainLoopStarted')
    # Scope Displayed to the current process's startup interval. A future
    # asynchronous ordering change must be reviewed rather than silently passed.
    displays = []
    for i, s in enumerate(lines[start[0]:loop+1], start[0]):
        m = re.search(r'Displayed ' + re.escape(COMPONENT) + r' for user 0: \+(?:(\d+)s)?(\d+)ms$', s)
        if m:
            displays.append((i, int(m[1] or 0)*1000+int(m[2])))
    need(len(displays) == 1 and displays[0][1] == expected_ms and setup < loop, 'Displayed time/order mismatch')
    pause = [i for i, s in events if 'OnPause:' in s]
    resume = [i for i, s in events if 'OnResume:' in s]
    timeouts = [i for i, s in events if 'SurfaceSyncGroup' in s and 'Failed to receive transaction ready' in s]
    skipped = [int(m[1]) for _, s in events if (m := re.search(r'Skipped (\d+) frames!', s))]
    abandoned = [i for i, s in events if 'BufferQueue has been abandoned' in s]
    return dict(displayed_before_game_loop=displays[0][0]<loop, setup_after_displayed=setup>displays[0][0],
                startup_surface_timeouts=sum(i<loop for i in timeouts), later_surface_timeouts=sum(i>=loop for i in timeouts),
                skipped_frame_reports=skipped, buffer_queue_abandoned_reports=len(abandoned),
                pause_callbacks=len(pause), resume_callbacks=len(resume))


def audit(raw, *, archive=ARCHIVE, source=SOURCE, tree=TREE, apk=APK):
    need(sha(raw) == archive, 'Archive SHA256 mismatch')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist()) == len(set(z.namelist())) and z.testzip() is None, 'Invalid ZIP')
        need(z.read('source_commit.txt').decode().strip() == source and z.read('source_tree.txt').decode().strip() == tree, 'Source/tree mismatch')
        def read(name):
            return z.read('android/' + name)
        def obj(name):
            return json.loads(read(name))
        receipt, replay = obj('pending-order-receipt.json'), json.loads(z.read('archive-replay.json'))
        need(receipt['status'] == replay['status'] == 'PASS' and receipt['physical_phone'] is False
             and receipt['apk_sha256'] == replay['apk_sha256'] == apk, 'Wrong runtime scope/identity')
        pids = [receipt['original_pid'], receipt['cold_pid']]
        need(all(re.fullmatch('[1-9][0-9]*', p) for p in pids) and len(set(pids)) == 2, 'Wrong PID roster')
        need(pids == [replay['original_pid'], replay['cold_pid']], 'Replay PID mismatch')
        log = read('final-logcat.txt')
        need(sha(log) == receipt['terminal_evidence']['final-logcat.txt'], 'Log digest mismatch')
        lines = log.decode().splitlines()
        cache, results = {}, {}
        for stage, launch, pid in zip(('launch', 'cold-home'), ('initial-launch.txt', 'cold-launch.txt'), pids):
            row = launch_times(read(launch).decode(), 'COLD')
            trace = obj(stage+'-trace.json')
            need(type(trace) is list and 2 <= len(trace) <= 100 and len(trace) == replay['frames'][stage]['samples'], 'Trace inventory mismatch')
            rejected = Counter()
            for i, t in enumerate(trace, 1):
                name = f'{stage}-attempt-{i:02d}.png'
                need(t['file'] == name and t['pid'] == pid and t['status'] in ('READY', 'REJECT'), 'Invalid trace row')
                png = read(name)
                h = sha(png)
                need(h == t['capture_sha256'], 'Capture digest mismatch')
                for suffix in ('', '-after'):
                    f = 'focus-' + name[:-4] + suffix + '.json'
                    evidence = read(f)
                    need(sha(evidence) == receipt['focus'][f] and json.loads(evidence)['pid'] == pid, 'Focus digest/PID mismatch')
                if h not in cache:
                    cache[h] = pixel_stats(png)
                if t['status'] == 'REJECT':
                    need(bool(t.get('reason')), 'Unexplained rejection')
                    rejected[h] += 1
                else:
                    need(t['evidence']['sha256'] == h, 'Ready receipt mismatch')
            h = sha(read(stage+'.png'))
            need(all(t['status'] == 'READY' for t in trace[-2:]) and trace[-1]['capture_sha256'] == h == replay['frames'][stage]['sha256'], 'No confirmed final frame')
            row.update(pid=pid, sampled_frames=len(trace), rejected_frames=sum(rejected.values()),
                       rejected_images=[dict(sha256=k, samples=v, known_default_godot_splash=k==SPLASH, **cache[k]) for k,v in sorted(rejected.items())],
                       accepted_sha256=h, accepted_pixels=cache[h], **phase_log(lines, pid, row['android_total_ms']))
            results[stage] = row
        resumed = launch_times(read('resume-launch.txt').decode(), 'HOT')
        resumed_frame, staged_frame = read('battle-resumed-pending.png'), read('battle-restaged-a.png')
        for name, frame in [('battle-resumed-pending', resumed_frame), ('battle-restaged-a', staged_frame)]:
            need(sha(frame) == replay['frames'][name]['sha256'], 'Resume frame digest mismatch')
        resumed['exact_same_png_bytes_as_staged'] = resumed_frame == staged_frame
        # PNG byte identity is stronger than decoded pixel equality; a false
        # result does not establish a state regression or a visible difference.
        return dict(status='PASS_OBSERVATIONS_ONLY', archive_sha256=archive, source_commit=source, source_tree=tree,
                    apk_sha256=apk, cold_launches=results, resume=resumed,
                    sampled_rejections=sum(r['rejected_frames'] for r in results.values()),
                    first_interactive_frame_ms=None, continuous_frame_timing_available=False,
                    memory_measurements_available=False, physical_device_certified=False, production_approved=False)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--archive-sha256', default=ARCHIVE)
    p.add_argument('--source', default=SOURCE)
    p.add_argument('--tree', default=TREE)
    p.add_argument('--apk-sha256', default=APK)
    a = p.parse_args()
    print(json.dumps(audit(a.archive.read_bytes(), archive=a.archive_sha256, source=a.source, tree=a.tree, apk=a.apk_sha256), indent=2))


if __name__ == '__main__':
    main()
