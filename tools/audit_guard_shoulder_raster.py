"""Independent pixel gate for the same-actor Guard shoulder comparison."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops

SIZE = (640, 400)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def frame(path):
    with Image.open(path) as im:
        require(im.format == 'PNG' and im.size == SIZE, f'invalid PNG {path.name}')
        return im.convert('RGBA')


def audit(folder, source):
    p = Path(folder)
    r = json.loads((p / 'receipt.json').read_text())
    require(r.get('source_commit') == source and r.get('failures') == 0, 'source or native failures')
    rows = r.get('raster', [])
    require([x.get('side') for x in rows] == [-1, 1], 'missing side evidence')
    for row in rows:
        side = row['side']
        region = row['bbox']
        require(len(region) == 4 and all(type(x) is int for x in region), 'invalid region')
        x0, y0, x1, y1 = region
        require(0 <= x0 < x1 <= SIZE[0] and 0 <= y0 < y1 <= SIZE[1], 'region outside frame')
        require((x1-x0)*(y1-y0) <= SIZE[0]*SIZE[1]//8, 'region too broad')
        a, b, c, d = [frame(p / f'side_{side}_{k}.png') for k in ('original', 'curved', 'original_replay', 'curved_replay')]
        mask = ImageChops.difference(a, b).split()
        m = mask[0]
        for channel in mask[1:]:
            m = ImageChops.lighter(m, channel)
        count = sum(m.histogram()[1:])
        outside = count - sum(m.crop(region).histogram()[1:])
        require(count >= 16 and outside == 0, f'side {side}: not a localized visual change')
        require(row.get('changed_pixels') == count and row.get('outside') == outside, 'raster receipt mismatch')
        require(a.tobytes() == c.tobytes() and b.tobytes() == d.tobytes(), 'nonexact replay')
        require(row.get('exact_replay') is True and row.get('same_resources') is True, 'native replay or resource failure')
    return {'source_commit': source, 'sides': rows, 'frames': 8}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder')
    parser.add_argument('--source', required=True)
    args = parser.parse_args()
    print(json.dumps(audit(args.folder, args.source), indent=2))
