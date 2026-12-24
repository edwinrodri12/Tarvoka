#!/usr/bin/env python3
"""Reject recurrence of the tactical HUD overlapping the opaque Android menus.

The four fixed regions cover the signal, attention, risk and alert indicators.
References are 12x8 RGB samples from certified offline run 49048222073,
artifact 16648442957, cycle-01/resume.png and cycle-01/settings.png,
regenerated after the integrated 15-dec Home/Settings layouts from run
50338295452, artifact 17246906231, cycle-01/resume.png and
cycle-01/settings.png: every launch, relaunch, resume, settings and return
frame and accepted sample of that run is clear, and real battle captures
with the indicators (artifact 17245597881) are rejected in all regions.
The settings reference was taken again from run 51519415184, artifact
17742151321, cycle-01/settings.png: the view options moved into the settings
(24-dec) and its three reviewed frames are free of battle controls.
Since the home menu fits its nine rows (24-dec) the same tap opens Settings on
PANTALLA, no longer the Academy on CONTROLES: signal and attention now lie on
the active tab. Those two are computed from the theme colours, not captured;
replace them with the next reviewed cycle-01/settings.png.
This is a fixed-viewport regression gate, not a general HUD detector.
Reviewed layout or palette changes require regenerating the references.
"""
import argparse
import base64
import hashlib
import json
import zlib
from pathlib import Path

from PIL import Image
from check_android_menu_identity import check as check_identity

VIEWPORT = (2280, 1080)
SIZE = (12, 8)
REGIONS = {
    'signal': (300, 110, 371, 175),
    'attention': (377, 110, 471, 175),
    'risk': (476, 110, 558, 175),
    'alerts': (563, 110, 665, 175),
}
MAX_MEAN = 6.0
MAX_CHANGED = .18
CHANNEL_DELTA = 20
CLEAN = {
    'home': 'eJwLD9JNidFPitJnE5YXkVPil1JkE5YP8ddxdNRMjzNIjzMIC9RlE5anGxLTtyOIOGW06YZSYgzs7TX9fXSC/HSaik29PbSjQvSsrDXoGSaDOXwGKhyGbPgoYEP0U0NW+OhgQ9RRAwAdWnnj',
    'settings': 'eNrzteTzHamou1iLICJoiHxGD0E1CvRUk0klNVl9BANH1CFC0sR9xCLlrF7lrB78iBb2yph7xhTUmPrGhmVXuERl6riGWQUlhmSWIatRtPadvHBFVk17Vm1Hbn1n06TZ2bUdQC3IauQsvcOyyoFGJZU1usflpFY0h2aWpZQ3US98eggiAGSeCc0=',
}


def decode(encoded):
    raw = zlib.decompress(base64.b64decode(encoded, validate=True))
    count = SIZE[0] * SIZE[1] * 3
    if len(raw) != count * len(REGIONS):
        raise ValueError('Incorrect HUD reference size')
    return {name: raw[i*count:(i+1)*count] for i, name in enumerate(REGIONS)}


def sample(image):
    if image.size != VIEWPORT:
        raise ValueError('Unexpected HUD viewport')
    rgb = image.convert('RGB')
    return {name: rgb.crop(box).resize(SIZE, Image.Resampling.BOX).tobytes()
            for name, box in REGIONS.items()}


def compare(actual, expected):
    result = {}
    for name in REGIONS:
        a, b = actual[name], expected[name]
        if len(a) != len(b) or len(a) != SIZE[0]*SIZE[1]*3:
            raise ValueError('Incorrect HUD sample size')
        diffs = [abs(x-y) for x, y in zip(a, b)]
        mean = sum(diffs) / len(diffs)
        fraction = sum(max(diffs[i:i+3]) >= CHANNEL_DELTA for i in range(0, len(diffs), 3)) / (len(diffs)//3)
        result[name] = {'mean': round(mean, 4), 'changed_fraction': round(fraction, 4),
                        'clear': mean <= MAX_MEAN and fraction <= MAX_CHANGED}
    return result


def check(path, target):
    with Image.open(path) as image:
        if image.format != 'PNG':
            raise ValueError(f'Expected PNG: {path}')
        result = compare(sample(image), decode(CLEAN[target]))
    failed = [name for name, row in result.items() if not row['clear']]
    if failed:
        raise ValueError(f'Unexpected HUD-region pixels in {target} {path}: {failed}; {result}')
    return result


def accepted_samples(directory, stage):
    navigation = stage in ('settings', 'return')
    suffix = '-trace.json' if navigation else '-readiness.json'
    trace = json.loads((directory / (stage + suffix)).read_text())
    status = 'MATCH' if navigation else 'READY'
    rows = trace['samples']
    if trace['stage'] != stage or trace['status'] != 'PASS' or len(rows) < 2:
        raise ValueError(f'Invalid accepted trace: {directory}/{stage}')
    accepted = []
    for i, row in enumerate(rows[-2:], len(rows)-1):
        name = f'{stage}-attempt-{i:02d}.png'
        if row['file'] != name or row['status'] != status or row['consecutive'] != i-len(rows)+2:
            raise ValueError(f'Invalid accepted sample: {directory}/{stage}')
        path = directory / name
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if row['evidence']['sha256'] != digest:
            raise ValueError(f'Accepted sample SHA mismatch: {path}')
        accepted.append((path, digest))
    if hashlib.sha256((directory/(stage+'.png')).read_bytes()).hexdigest() != accepted[-1][1]:
        raise ValueError(f'Final frame differs from accepted trace: {directory}/{stage}')
    return accepted


def audit(directory):
    directory = Path(directory)
    frames = [(directory, 'launch', 'home'), (directory, 'relaunch', 'home')]
    for i in range(1, 4):
        frames.extend((directory/f'cycle-{i:02d}', stage, target) for stage, target in
                      [('resume', 'home'), ('settings', 'settings'), ('return', 'home')])
    result = {}
    for root, stage, target in frames:
        name = (root/(stage+'.png')).relative_to(directory).as_posix()
        result[name] = {'target': target, 'regions': check(root/(stage+'.png'), target),
                        'accepted': [{'file': path.relative_to(directory).as_posix(), 'sha256': digest,
                                      'identity': check_identity(path, target), 'regions': check(path, target)}
                                     for path, digest in accepted_samples(root, stage)]}
    return {'status': 'PASS', 'viewport': list(VIEWPORT), 'sample': list(SIZE), 'frames': result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.directory), indent=2))
    except (OSError, ValueError) as error:
        parser.exit(1, f'HUD clearance failed: {error}\n')


if __name__ == '__main__':
    main()
