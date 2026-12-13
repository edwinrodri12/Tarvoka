"""Compare two native M07 material revisions; metrics are not artistic approval."""
import argparse
import hashlib
import io
import json
import re
from pathlib import Path
from zipfile import ZipFile

from PIL import Image, ImageChops, ImageStat

VIEWS = ('0', '1', '2', '3', '4', 'ramp', 'damage', 'repair',
         'bridge-macro', 'stern-macro', 'deck-macro', 'ramp-macro')
ART = {'scripts/ui/' + s + '.gd' for s in ('M07LandingShipV1',
       'M07InspectionSurfaceV16', 'M07InspectionMechanismsV16',
       'M07InspectionDamageV16', 'M07InspectionFinishV16')}
SURFACE = 'scripts/ui/M07InspectionSurfaceV16.gd'
TEST = 'tests/diagnose_m07_inspection_finish_v16.gd'
NAMES = {f'{m}-{v}.png' for m in ('baseline', 'candidate') for v in VIEWS}
EXTRA = {'checkout.txt', 'source-sha256.txt', 'receipt.json', 'rgb-audit.json',
         'native.log', 'import.log'}


def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def strict_json(raw):
    def pairs(items):
        d = {}
        for k, v in items:
            need(k not in d, 'duplicate JSON key: ' + k)
            d[k] = v
        return d
    def bad(v):
        raise ValueError('invalid JSON constant: ' + v)
    return json.loads(raw, object_pairs_hook=pairs, parse_constant=bad)


def decode_opaque_frame(data, name):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format == 'PNG' and im.size == (1200, 900) and im.mode in ('RGB', 'RGBA'), 'invalid PNG format: ' + name)
        im.load()
        # RGB PNG can carry a transparent color via tRNS without an alpha band.
        if im.mode == 'RGBA' or 'transparency' in im.info:
            need(im.convert('RGBA').getchannel('A').getextrema() == (255, 255), 'nonopaque frame: ' + name)
        return im.convert('RGB')


def read_archive(path, digest, commit):
    need(re.fullmatch('[a-f0-9]{64}', digest) and re.fullmatch('[a-f0-9]{40}', commit), 'invalid expected identity')
    with Path(path).open('rb') as f:
        need(Path(path).stat().st_size <= 100_000_000, 'archive too large')
        need(sha(f.read()) == digest, 'archive SHA mismatch')
        f.seek(0)
        with ZipFile(f) as z:
            entries = z.infolist()
            names = {i.filename for i in entries}
            need(len(entries) == len(names) and names == NAMES | EXTRA, 'archive inventory mismatch')
            need(all(0 < i.file_size <= 16_000_000 for i in entries), 'invalid entry size')
            need(z.testzip() is None, 'archive CRC mismatch')
            need(z.read('checkout.txt').decode().strip() == commit, 'checkout mismatch')
            sources = {}
            for line in z.read('source-sha256.txt').decode().splitlines():
                match = re.fullmatch(r'([a-f0-9]{64})  (.+)', line)
                need(match is not None, 'invalid source receipt')
                h, name = match.groups()
                need(name not in sources, 'duplicate source receipt')
                sources[name] = h
            need(set(sources) == ART | {TEST}, 'source inventory mismatch')
            log = z.read('native.log').decode(errors='replace')
            need('PASS M07 V1.6 inspection: 27 variants, 24 native frames' in log and
                 not re.search(r'SCRIPT ERROR:|ERROR:|Parse Error:', log), 'native gate failed')
            need(not re.search(r'SCRIPT ERROR:|Parse Error:|Import failed', z.read('import.log').decode(errors='replace')), 'import gate failed')
            r = strict_json(z.read('receipt.json'))
            rgb = strict_json(z.read('rgb-audit.json'))
            need(r['candidate'] == '1.6-inspection' and type(r['failures']) is int and r['failures'] == 0, 'native receipt failed')
            need(set(r['frames']) == set(rgb) == NAMES, 'raster receipt inventory mismatch')
            states = {}
            for row in r['states']:
                need(set(row) == {'faction', 'lod', 'original_triangles', 'candidate_triangles'} and all(type(v) is int for v in row.values()), 'invalid state')
                k = (row['faction'], row['lod'])
                need(k not in states, 'duplicate state')
                a, b = row['original_triangles'], row['candidate_triangles']
                need(0 < a <= b < 6500 and (b == a if k[1] < 13 else b > a), 'invalid triangle budget')
                states[k] = (a, b)
            need(set(states) == {(f, l) for f in range(-1, 8) for l in (6, 8, 13)}, 'state inventory mismatch')
            images = {}
            for name in sorted(NAMES):
                data = z.read(name)
                need(sha(data) == r['frames'][name], 'PNG hash mismatch: ' + name)
                frame = decode_opaque_frame(data, name)
                need(sha(frame.tobytes()) == rgb[name], 'RGB hash mismatch: ' + name)
                need(any(a != b for a, b in frame.getextrema()), 'uniform frame: ' + name)
                images[name] = frame
            for m in ('baseline', 'candidate'):
                need(rgb[f'{m}-2.png'] == rgb[f'{m}-repair.png'], 'repair differs: ' + m)
                need(len({rgb[f'{m}-{v}.png'] for v in VIEWS if v != 'repair'}) == 11, 'duplicate view: ' + m)
    return {'commit': commit, 'digest': digest, 'sources': sources, 'states': states, 'images': images, 'rgb': rgb}


def delta(a, b):
    diff = ImageChops.difference(a, b)
    channels = diff.split()
    peak = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]), channels[2])
    hist = peak.histogram()
    area = a.width * a.height
    return {'changed_pixels': area-hist[0], 'pixels_over_2': sum(hist[3:]),
            'pixels_over_8': sum(hist[9:]), 'mean_abs_rgb': round(sum(ImageStat.Stat(diff).mean)/3, 6),
            'bounds': peak.getbbox()}


def compare(old, new):
    need(old['states'] == new['states'], 'triangle counts changed in material-only successor')
    changed_sources = sorted(p for p in ART if old['sources'][p] != new['sources'][p])
    need(set(changed_sources) <= {SURFACE}, 'non-material source changed')
    base = {v: delta(old['images'][f'baseline-{v}.png'], new['images'][f'baseline-{v}.png']) for v in VIEWS}
    matching = all(x['changed_pixels'] == 0 for x in base.values())
    candidate = {v: delta(old['images'][f'candidate-{v}.png'], new['images'][f'candidate-{v}.png']) for v in VIEWS}
    changed = any(x['changed_pixels'] for x in candidate.values())
    if not matching:
        interpretation = 'baseline drift: do not attribute raster delta to material alone'
    elif not changed_sources:
        interpretation = 'unchanged art control' if not changed else 'same art, different raster: investigate renderer or test drift'
    elif not changed:
        interpretation = 'surface changed but no visible raster delta'
    else:
        interpretation = 'comparable raster delta'
    return {'old_commit': old['commit'], 'new_commit': new['commit'], 'old_digest': old['digest'], 'new_digest': new['digest'],
            'changed_art_sources': changed_sources, 'native_states': len(old['states']),
            'baseline_exact': matching, 'baseline_deltas': base, 'candidate_deltas': candidate,
            'candidate_changed': changed, 'interpretation': interpretation,
            'scope': 'offline raster comparison; no live, FPS or artistic approval'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for role in ('old', 'new'):
        p.add_argument('--'+role, nargs=3, required=True, metavar=('ZIP', 'SHA256', 'COMMIT'))
    args = p.parse_args()
    print(json.dumps(compare(read_archive(*args.old), read_archive(*args.new)), indent=2))


if __name__ == '__main__':
    main()
