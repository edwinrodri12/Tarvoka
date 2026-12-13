"""Independent audit of the optional Guard integral Studio capture set."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from PIL import Image, ImageChops

STATES = ('body', 'integral', 'closeup', 'restored', 'warm')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def audit(root, source):
    root = Path(root)
    r = json.loads((root / 'receipt.json').read_text())
    need(re.fullmatch(r'[a-f0-9]{40}', source) and r.get('source_commit') == source, 'source identity')
    need(type(r.get('failures')) is int and r['failures'] == 0 and r.get('retired') == 8 and r.get('retained') == 0, 'native lifecycle')
    rows = r.get('rows', [])
    need([x.get('faction') for x in rows] == list(range(8)), 'eight factions')
    expected = {f'f{i}_{name}.png' for i in range(8) for name in STATES}
    need({p.name for p in root.glob('*.png')} == expected, 'exact capture inventory')
    hashes, reports = {}, []
    seen = {'body': set(), 'integral': set()}
    for i, row in enumerate(rows):
        need(row.get('body_textures') == 39 and row.get('head_textures') in (8, 11) and row.get('parts') == 8 and row.get('visible_meshes') == 67, 'resource inventory')
        need(row.get('base_triangles') == 5720 and type(row.get('triangles')) is int and 5720 < row['triangles'] <= 6500, 'inspection triangle budget')
        need(row.get('prior_mask') == (0 if i % 2 == 0 else 2048) and row.get('exact_restore') is True and row.get('warm_exact') is True, 'selection restoration')
        def load(name):
            file = root / f'f{i}_{name}.png'
            hashes[file.name] = hashlib.sha256(file.read_bytes()).hexdigest()
            with Image.open(file) as im:
                need(im.format == 'PNG' and im.width > 0 and im.height > 0, 'PNG frame')
                rgba = im.convert('RGBA')
                need(rgba.getcolors(32) is None, 'blank frame')
                return rgba
        a, b, c = (load(k) for k in ('body', 'integral', 'closeup'))
        restored, warm = load('restored'), load('warm')
        need(a.size == b.size == restored.size == warm.size, 'paired viewport')
        need(a.tobytes() == restored.tobytes() and b.tobytes() == warm.tobytes(), 'exact RGBA restoration')
        box = row.get('head_bbox')
        need(isinstance(box, list) and len(box) == 4 and all(type(x) is int for x in box), 'head bounds')
        x0, y0, x1, y1 = box
        need(0 <= x0 < x1 <= a.width and 0 <= y0 < y1 <= a.height and (x1-x0)*(y1-y0) < a.width*a.height*.5, 'head bounds')
        channels = ImageChops.difference(a, b).split()
        mask = channels[0]
        for channel in channels[1:]:
            mask = ImageChops.lighter(mask, channel)
        changed = sum(mask.histogram()[1:])
        outside = changed - sum(mask.crop(box).histogram()[1:])
        need(changed >= 64 and outside == 0, 'localized head contribution')
        for key, image in [('body', a), ('integral', b)]:
            digest = hashlib.sha256(image.tobytes()).hexdigest()
            need(digest not in seen[key], 'duplicate faction raster')
            seen[key].add(digest)
        reports.append({'faction': i, 'changed_pixels': changed, 'outside_head': outside, 'viewport': list(a.size), 'head_bbox': box, 'triangles': row['triangles'], 'closeup_size': list(c.size)})
    return {'source_commit': source, 'frames': len(hashes), 'rows': reports, 'hashes': hashes}


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('root')
    p.add_argument('--source', required=True)
    args = p.parse_args()
    print(json.dumps(audit(args.root, args.source), indent=2))
