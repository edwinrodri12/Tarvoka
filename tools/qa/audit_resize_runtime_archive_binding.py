#!/usr/bin/env python3
"""Bind the exact resize emulator runtime evidence to its actual APK and build.
Offline archival verification only, not a new emulator/device run.
"""
import argparse
import hashlib
import io
import json
import math
import zipfile
from pathlib import Path
from PIL import Image

PINS = (
    '98a6c60f046b7da851dc28a83ef5f4ae9fdf91c87bf492b5a5920fb652b6466c',
    'b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c',
    '430853da2d5ecff3d7aebe0fbc29091b9ebfc1ef32037e04f563ced03aa74438',
)
SOURCE = '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131'
TREE = '0928c3b96ab19ddc81765ff31877d5029f116d51'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def open_archive(data):
    z = zipfile.ZipFile(io.BytesIO(data))
    require(len(set(z.namelist())) == len(z.namelist()) and z.testzip() is None, 'ZIP roster or CRC')
    return z


def audit(runtime, payload, build):
    require(tuple(map(sha, (runtime, payload, build))) == PINS, 'immutable archive identity')
    r, p, b = map(open_archive, (runtime, payload, build))
    for name, expected in [('source_commit.txt', SOURCE), ('source_tree.txt', TREE)]:
        require(all(z.read(name).decode().strip() == expected for z in (r, p, b)), name)
    require(r.read('payload.sha256') == p.read('payload.sha256'), 'payload manifest')
    hashes = dict((name, digest) for digest, name in (l.split() for l in p.read('payload.sha256').decode().splitlines()))
    require(set(hashes) == {'TARVOKA-playable-emulator-qa.apk', 'battle-reference.json', 'pending-reference.json'}, 'payload roster')
    for name, digest in hashes.items():
        require(sha(p.read(name)) == digest, name)
    require(r.read('pending-reference.json') == p.read('pending-reference.json'), 'reference bytes')
    apk = open_archive(p.read('TARVOKA-playable-emulator-qa.apk'))
    manifest = json.loads(b.read('binary-manifest.json'))
    require(sha(apk.read('AndroidManifest.xml')) == manifest['manifest_sha256'] and manifest['target_sdk'] == 36 and manifest['debuggable'] is True, 'QA APK manifest')
    require({n for n in apk.namelist() if n.endswith('.so')} == {'lib/x86_64/libc++_shared.so', 'lib/x86_64/libgodot_android.so'}, 'emulator ABI')
    x = json.loads(r.read('android/pending-order-receipt.json'))
    replay = json.loads(r.read('archive-replay.json'))
    ref = json.loads(r.read('pending-reference.json'))
    require(x['status'] == replay['status'] == 'PASS' and x['physical_phone'] is False, 'runtime scope')
    for key in ('apk_sha256', 'reference_sha256', 'original_pid', 'cold_pid', 'states', 'taps', 'back_events', 'cancel_method', 'edge_callback_count'):
        require(x[key] == replay[key], key)
    require(x['apk_sha256'] == hashes['TARVOKA-playable-emulator-qa.apk'] and x['reference_sha256'] == hashes['pending-reference.json'], 'runtime payload identity')
    require(x['original_pid'] != x['cold_pid'] and x['taps'] == 13 and x['back_events'] == x['edge_callback_count'] == 1, 'PID or action roster')
    require(x['startup_sha256'] == sha(r.read('android/startup-preflight.json')), 'startup')
    for key, count in [('focus', 123), ('stop_evidence', 3), ('terminal_evidence', 8)]:
        require(len(x[key]) == count, key + ' roster')
        for n, d in x[key].items():
            require(sha(r.read('android/' + n)) == d, n)
    for key, count in [('states', 3), ('checkpoints', 15)]:
        require(len(x[key]) == count, key + ' roster')
        for n, d in x[key].items():
            require(sha(r.read('android/' + n + '.json')) == d, n)
    for n in x['states']:
        require(json.loads(r.read('android/' + n + '.json')) == ref[n], n + ' semantic reference')
    rejected, samples = [], 0
    require(len(replay['frames']) == 12, 'accepted frame roster')
    for n, d in replay['frames'].items():
        require(sha(r.read('android/' + n + '.png')) == d['sha256'], n)
        traces = json.loads(r.read('android/' + n + '-trace.json'))
        require(len(traces) == d['samples'], n + ' samples')
        samples += len(traces)
        for t in traces:
            require(sha(r.read('android/' + t['file'])) == t['capture_sha256'], t['file'])
            if t['status'] == 'REJECT':
                require(n in ('launch', 'cold-home') and bool(t['reason']), 'unexpected rejected frame')
                rejected.append(t['capture_sha256'])
            else:
                require(t['status'] == 'READY' and t['capture_sha256'] == t['evidence']['sha256'], t['file'] + ' evidence')
        require(traces[-1]['status'] == 'READY' and traces[-1]['capture_sha256'] == d['sha256'], n + ' accepted frame')
    require(samples == 34 and len(rejected) == 10 and len(set(rejected)) == 1, 'startup rejection roster')
    pngs = [n for n in r.namelist() if n.endswith('.png')]
    require(len(pngs) == 102, 'PNG roster')
    for n in pngs:
        with Image.open(io.BytesIO(r.read(n))) as im:
            im.load()
            require(im.size == (2280, 1080), n)
    actions = [n for n in r.namelist() if n.endswith('-tap.json')]
    require(len(actions) == 14, 'tap file roster')
    for n in actions:
        t = json.loads(r.read(n))
        for phase, d in t['captures'].items():
            require(sha(r.read('android/' + t['name'] + '-' + phase + '.png')) == d, n + ' ' + phase)
        if t['name'] == 'cancel_a':
            require(t['method'] == 'SYSTEM_EDGE_SWIPE' and t['physical'] is None and t['edge_dispatch']['callback_count'] == 1, 'edge cancellation')
        else:
            expected = [round(v * dim) for v, dim in zip(ref['points'][t['name']], ref['physical'])]
            require(all(abs(a - b) <= 1 for a, b in zip(t['physical'], expected)) and len(t['physical']) == 2, n + ' reference position')
    phases = json.loads(r.read('safe-hud-phase-replay.json'))
    controls = 0
    require(phases['status'] == 'PASS' and len(phases['records']) == phases['phases'] == 18, 'phase roster')
    for k, v in phases['records'].items():
        require(sha(r.read('android/safe-action-phases/' + k + '.log')) == v['log_sha256'], k + ' log')
        require(sha(r.read('android/focus-tap-' + k + '.json')) == v['focus_sha256'], k + ' focus')
        for name, rect in v['controls'].items():
            require(len(rect) == 4 and all(math.isfinite(q) for q in rect) and 0 <= rect[0] < rect[2] <= 2280 and 0 <= rect[1] < rect[3] <= 1014, k + ' ' + name)
            controls += 1
    require(controls == 133, 'control roster')
    return dict(status='PASS', source=SOURCE, tree=TREE, apk_sha256=x['apk_sha256'], focus=123, saves=18, accepted_frames=12, trace_samples=samples, rejected_startup_frames=len(rejected), pngs=len(pngs), controls=controls, physical_device_certified=False, continuous_ui_certified=False, production_approved=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('runtime', 'payload', 'build'):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    print(json.dumps(audit(args.runtime.read_bytes(), args.payload.read_bytes(), args.build.read_bytes()), sort_keys=True))
