"""Independent pixel audit of the isolated native Engineer LOD8 A/B candidate."""
import argparse
import hashlib
import json
import math
import tempfile
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

PARTS = {f'{prefix}_{side}' for prefix in ('V2_OrejeraMoldeada', 'V7_ProteccionOido',
         'V9_CubiertaAuricularPerfil', 'V7_PunteraBotaReforzada') for side in (-1, 1)}
CAPTURES = {f'f{faction}_{angle}' for faction in (0, 5)
            for angle in ('front', 'side', 'rear', 'tactical')}
SIZE = (840, 700)


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    out = {}
    for key, value in pairs:
        need(key not in out, f'duplicate JSON key: {key}')
        out[key] = value
    return out


def load_image(path):
    with Image.open(path) as raw:
        need(raw.format == 'PNG' and raw.size == SIZE and raw.mode in ('RGB', 'RGBA'),
             f'invalid native PNG: {path.name}')
        raw.load()
        if raw.mode == 'RGBA':
            need(raw.getchannel('A').getextrema() == (255, 255), 'nonopaque native PNG')
        img = raw.convert('RGB')
    need(any(lo != hi for lo, hi in img.getextrema()), 'blank native PNG')
    return img


def compare(before, after, rects):
    need(before.size == after.size == SIZE, 'wrong raster dimensions')
    need(type(rects) is list and len(rects) == len(PARTS) and
         {row['part'] for row in rects} == PARTS, 'wrong projected part coverage')
    allowed = Image.new('L', SIZE, 0)
    draw = ImageDraw.Draw(allowed)
    for row in rects:
        rect = row['rect']
        need(type(rect) is list and len(rect) == 4 and
             all(type(v) in (int, float) and math.isfinite(v) for v in rect) and
             rect[0] < rect[2] and rect[1] < rect[3], 'invalid projected rectangle')
        x0, y0 = max(0, math.floor(rect[0]) - 4), max(0, math.floor(rect[1]) - 4)
        x1, y1 = min(SIZE[0]-1, math.ceil(rect[2]) + 4), min(SIZE[1]-1, math.ceil(rect[3]) + 4)
        need(x0 <= x1 and y0 <= y1, 'projected part outside viewport')
        draw.rectangle((x0, y0, x1, y1), fill=255)
    need(0 < allowed.histogram()[255] < SIZE[0]*SIZE[1]*0.20, 'invalid overbroad isolation mask')
    delta = ImageChops.difference(before, after)
    # Tolerate sub-24 RGB sum quantization, but never a material change
    # outside the projected old/new secondary accessories plus 4 pixels.
    changed = Image.new('L', SIZE)
    changed.putdata([255 if sum(pixel) > 24 else 0 for pixel in delta.getdata()])
    count = changed.histogram()[255]
    outside = ImageChops.multiply(changed, ImageChops.invert(allowed)).histogram()[255]
    need(outside == 0, f'{outside} changed pixels outside allowed accessory regions')
    return {'changed_pixels': count, 'outside_pixels': outside,
            'allowed_pixels': allowed.histogram()[255], 'changed_bounds': changed.getbbox()}


def audit(root, expected_commit):
    root = Path(root)
    raw = (root/'native-receipt.json').read_bytes()
    receipt = json.loads(raw, object_pairs_hook=unique)
    need(receipt.get('schema') == 1 and receipt.get('source_commit') == expected_commit and
         (root/'source-commit.txt').read_text().strip() == expected_commit and
         len(expected_commit) == 40 and all(c in '0123456789abcdef' for c in expected_commit),
         'wrong source identity')
    need(receipt.get('size') == list(SIZE), 'wrong receipt dimensions')
    records = receipt['records']
    need(len(records) == 8 and {r['faction'] for r in records} == set(range(8)), 'missing factions')
    for row in records:
        need(type(row['faction']) is int and row['before'] == 33548 and row['after'] == 33068 and
             row['changed'] == 8, 'wrong native reduction receipt')
    captures = receipt['captures']
    need(len(captures) == 8 and {r['name'] for r in captures} == CAPTURES, 'missing views')
    expected_names = {f'{version}_{name}.png' for version in ('before', 'after') for name in CAPTURES}
    need({p.name for p in root.glob('*.png')} == expected_names, 'missing or unexpected PNG')
    results = {}
    for row in sorted(captures, key=lambda r: r['name']):
        name = row['name']
        old, new = root/f'before_{name}.png', root/f'after_{name}.png'
        results[name] = {**compare(load_image(old), load_image(new), row['rects']),
                         'before_sha256': hashlib.sha256(old.read_bytes()).hexdigest(),
                         'after_sha256': hashlib.sha256(new.read_bytes()).hexdigest()}
    for faction in (0, 5):
        need(sum(row['changed_pixels'] for name, row in results.items()
                 if name.startswith(f'f{faction}_') and not name.endswith('_tactical')) > 0,
             'no material visual change for faction')
    return {'source_commit': expected_commit, 'native_receipt_sha256': hashlib.sha256(raw).hexdigest(),
            'factions': 8, 'saved_triangles': 480, 'views': results, 'pass': True}


def self_test():
    rects = [{'part': label, 'rect': [100, 100, 130, 130]} for label in sorted(PARTS)]
    old = Image.new('RGB', SIZE, (24, 42, 57))
    new = old.copy()
    new.putpixel((110, 110), (150, 140, 130))
    need(compare(old, new, rects)['changed_pixels'] == 1, 'real change not found')
    bad = new.copy()
    bad.putpixel((400, 400), (255, 255, 255))
    negatives = [(bad, rects), (new, rects[:-1]),
                 (new, [{'part': label, 'rect': [0, 0, 839, 699]} for label in sorted(PARTS)]),
                 (new, [{'part': label, 'rect': [100, 100, 100, 130]} for label in sorted(PARTS)])]
    for raster, boxes in negatives:
        try:
            compare(old, raster, boxes)
        except ValueError:
            continue
        raise AssertionError('invalid control passed')
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder)/'test.png'
        transparent = new.convert('RGBA')
        transparent.putalpha(128)
        transparent.save(path)
        try:
            load_image(path)
        except ValueError:
            pass
        else:
            raise AssertionError('transparent PNG passed')
    print('PASS: 6 engineer accessory raster controls')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path, nargs='?')
    parser.add_argument('--expected-commit')
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    if args.self_test:
        self_test()
    else:
        need(args.root is not None and args.expected_commit is not None, 'root and expected commit required')
        print(json.dumps(audit(args.root, args.expected_commit), indent=2, sort_keys=True))
