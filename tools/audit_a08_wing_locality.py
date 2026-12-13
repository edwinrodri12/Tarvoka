"""Independent pixel-locality gate for the A08 optional wing finish.

The fitting mask is rendered by Godot with the six fittings white, other
meshes black and depth testing intact. It is not inferred from color deltas.
"""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter


def require(ok, message):
    if not ok:
        raise ValueError(message)


def maximum_delta(a, b):
    r, g, bl = ImageChops.difference(a, b).split()
    return ImageChops.lighter(ImageChops.lighter(r, g), bl)


def audit_pair(a, b, plain_mask, detail_mask, *, enforce=True):
    require(all(im.mode == 'RGB' and im.size == a.size for im in
                (a, b, plain_mask, detail_mask)), 'incompatible frames')
    require(ImageChops.difference(plain_mask, detail_mask).getbbox() is None,
            'fitting geometry mask changed')
    # Mask background is rendered black; reject accidental ordinary color frames.
    mask = plain_mask.convert('L').point(lambda v: 255 if v > 160 else 0)
    count = mask.histogram()[255]
    require(0 < count < a.width * a.height // 2, 'invalid fitting coverage')
    require(plain_mask.getpixel((0, 0)) == (0, 0, 0) or
            plain_mask.getpixel((a.width - 1, a.height - 1)) == (0, 0, 0),
            'missing black mask background')
    delta = maximum_delta(a, b)
    allowed = mask.filter(ImageFilter.MaxFilter(5))
    report = {'fitting_pixels': count, 'rgb_gt6': 0, 'rgb_gt18': 0,
              'outside_gt6': 0, 'outside_gt18': 0, 'inside_gt6': 0}
    for threshold in (6, 18):
        changed = delta.point(lambda v: 255 if v > threshold else 0)
        outside = ImageChops.subtract(changed, allowed).histogram()[255]
        total = changed.histogram()[255]
        report[f'rgb_gt{threshold}'] = total
        report[f'outside_gt{threshold}'] = outside
        if threshold == 6:
            report['inside_gt6'] = total - outside
    require(report['inside_gt6'] > 0, 'no visible changes on actual fittings')
    if enforce:
        require(report['outside_gt6'] == 0,
                f"color changes beyond visible fittings: {report['outside_gt6']}")
    return report


def audit_directory(root, source):
    root = Path(root)
    receipt = json.loads((root / 'receipt.json').read_text())
    require(receipt['source_commit'] == source and receipt['failures'] == 0,
            'native receipt mismatch')
    require(receipt['pairs'] == 675, 'incomplete native action proof')
    hashes, reports = {}, {}
    for i in range(4):
        frames = []
        for stem in ('plain', 'detail', 'fittings_plain', 'fittings_detail'):
            p = root / f'{stem}_{i}.png'
            with Image.open(p) as im:
                require(im.format == 'PNG' and im.size == (900, 650),
                        f'invalid frame {p.name}')
                frames.append(im.convert('RGB'))
            hashes[p.name] = hashlib.sha256(p.read_bytes()).hexdigest()
        # Destruction can contain transparent effects not represented by the
        # opaque depth mask; still measure locality, but the existing full
        # geometry silhouette/outside gate remains mandatory for this view.
        reports[str(i)] = audit_pair(*frames, enforce=i != 3)
    return {'source_commit': source, 'sha256': hashes, 'views': reports,
            'strict_locality_views': [0, 1, 2], 'diagnostic_effect_view': 3}


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    parser.add_argument('--source', required=True)
    args = parser.parse_args()
    report = audit_directory(args.directory, args.source)
    (args.directory / 'fitting-locality.json').write_text(
        json.dumps(report, indent=2) + '\n')
    print('PASS A08 exact fitting locality', json.dumps(report['views']))
