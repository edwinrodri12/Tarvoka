"""Check same-actor restoration and exact locality of ventral hardware."""
import hashlib
import json
import math
import os
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter


def compare_view(before, repeat, after, mask_image, restored, index):
    for label, control in [('repeat', repeat), ('restored', restored)]:
        assert ImageChops.difference(before, control).getbbox() is None, (index, label)
    diff = ImageChops.difference(before, after)
    rr, gg, bb = diff.split()
    delta = ImageChops.lighter(ImageChops.lighter(rr, gg), bb)
    changed_mask = delta.point(lambda v: 255 if v > 6 else 0)
    mask = mask_image.convert('L').point(lambda v: 255 if v > 32 else 0)
    support = mask.histogram()[255]
    changed = changed_mask.histogram()[255]
    stray = ImageChops.subtract(changed_mask, mask.filter(ImageFilter.MaxFilter(5))).histogram()[255]
    # Certified source had zero significant changes outside the visible hardware.
    assert stray == 0, (index, changed, stray)
    if index == 2:
        assert support == 0 and diff.getbbox() is None, ('dorsal control', support, changed)
    else:
        assert 100 <= support < mask.width * mask.height // 10, (index, 'mask coverage', support)
        assert changed >= 100, (index, changed)
    return {'changed': changed, 'outside': stray, 'restored': 0, 'mask_pixels': support}


def self_test():
    from PIL import ImageDraw
    base = Image.new('RGB', (100, 100))
    blank = base.copy()
    mask = base.copy()
    ImageDraw.Draw(mask).rectangle((30, 30, 44, 44), fill='white')
    after = mask.copy()
    assert compare_view(base, base, after, mask, base, 0)['changed'] == 225
    assert compare_view(base, base, base, blank, base, 2)['changed'] == 0
    stray = after.copy()
    stray.putpixel((0, 0), (255, 0, 0))
    subtle = base.copy()
    subtle.putpixel((0, 0), (1, 0, 0))
    cases = [
        (base, stray, mask, base, 0),  # one stray pixel
        (base, after, blank, base, 0),  # missing mask
        (base, after, Image.new('RGB', base.size, 'white'), base, 0),  # oversized mask
        (base, after, mask, subtle, 0),  # one-level restoration error
        (subtle, after, mask, base, 0),  # unstable baseline
        (base, subtle, blank, base, 2),  # sub-threshold dorsal change
        (base, base, mask, base, 2),  # invalid dorsal mask
        (base, base, mask, base, 0),  # no visible improvement
    ]
    for repeat, candidate, candidate_mask, restored, index in cases:
        try:
            compare_view(base, repeat, candidate, candidate_mask, restored, index)
        except AssertionError:
            continue
        raise AssertionError('negative locality fixture accepted')
    print('PASS A08 VENTRAL AUDITOR FIXTURES: 2 positive, 8 negative')


def audit(folder):
    r = json.loads((folder / 'receipt.json').read_text())
    source = os.environ['TARVOKA_QA_SOURCE']
    assert len(source) == 40 and all(c in '0123456789abcdef' for c in source)
    assert r['source_commit'] == source and type(r['failures']) is int and r['failures'] == 0
    expected = {'pairs': 675, 'new_meshes': 4, 'new_triangles': 128, 'new_textures': 0, 'new_materials': 0}
    assert all(type(r[k]) is int and r[k] == v for k, v in expected.items())
    assert type(r['cache_entries']) is int and 0 < r['cache_entries'] <= 8
    for key in ('maximum_seat_error', 'min_bay_gap'):
        assert type(r[key]) in (int, float) and math.isfinite(r[key])
    assert 0 <= r['maximum_seat_error'] < 0.0001 and r['min_bay_gap'] >= 0.0499
    names = {f'{mode}_{i}.png' for mode in ('before', 'repeat', 'after', 'mask', 'restored') for i in range(4)}
    assert {p.name for p in folder.glob('*.png')} == names
    images = {}; hashes = {}
    for name in sorted(names):
        p = folder / name
        with Image.open(p) as im:
            assert im.format == 'PNG' and im.size == (900, 650) and im.mode in ('RGB', 'RGBA')
            if im.mode == 'RGBA':
                assert im.getchannel('A').getextrema() == (255, 255)
            images[name] = im.convert('RGB')
        hashes[name] = hashlib.sha256(p.read_bytes()).hexdigest()
    out = {}
    for i in range(4):
        out[str(i)] = compare_view(*(images[f'{mode}_{i}.png'] for mode in ('before', 'repeat', 'after', 'mask', 'restored')), i)
    (folder / 'raster.json').write_text(json.dumps({'source_commit': source, 'sha256': hashes, 'raster': out}, indent=2) + '\n')
    print('PASS A08 VENTRAL LOCALITY', json.dumps(out))


if __name__ == '__main__':
    self_test()
    audit(Path('build/qa/a08-ventral-service'))
