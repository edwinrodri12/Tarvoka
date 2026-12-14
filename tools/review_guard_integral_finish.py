"""Independent audit of the optional Guard integral Studio capture set."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
from PIL import Image, ImageChops

STATES = ('body', 'integral', 'closeup', 'front', 'restored', 'warm')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def exact_fields(value, expected):
    return isinstance(value, dict) and all(type(value.get(k)) is int and value[k] == v for k, v in expected.items())


def receipt_object(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, 'duplicate receipt key: ' + key)
        result[key] = value
    return result


def pixel_delta(a, b):
    channels = ImageChops.difference(a, b).split()
    mask = channels[0]
    for channel in channels[1:]:
        mask = ImageChops.lighter(mask, channel)
    return mask


def bounds(box, size):
    need(isinstance(box, list) and len(box) == 4 and all(type(x) is int for x in box), 'head bounds')
    x0, y0, x1, y1 = box
    need(0 <= x0 < x1 <= size[0] and 0 <= y0 < y1 <= size[1], 'head bounds')
    return (x1-x0)*(y1-y0)


def audit(root, source):
    root = Path(root)
    r = json.loads((root / 'receipt.json').read_text(), object_pairs_hook=receipt_object)
    need(isinstance(r, dict), 'receipt object')
    need(re.fullmatch(r'[a-f0-9]{40}', source) and r.get('source_commit') == source, 'source identity')
    need(exact_fields(r, {'failures': 0, 'retired': 8, 'retained': 0}), 'native lifecycle')
    rows = r.get('rows', [])
    need(isinstance(rows, list) and len(rows) == 8 and all(exact_fields(x, {'faction': i}) for i, x in enumerate(rows)), 'eight factions')
    expected = {f'f{i}_{name}.png' for i in range(8) for name in STATES}
    need({p.name for p in root.glob('*.png')} == expected, 'exact capture inventory')
    hashes, reports = {}, []
    seen = {'body': set(), 'integral': set(), 'closeup': set(), 'front': set()}
    for i, row in enumerate(rows):
        need(exact_fields(row, {'body_textures': 39, 'parts': 11, 'visible_meshes': 67, 'lower_triangles': 512, 'lower_original_triangles': 864, 'lower_textures': 3, 'head_textures': 11}), 'resource inventory')
        need(exact_fields(row, {'base_triangles': 5720}) and type(row.get('triangles')) is int and 5720 < row['triangles'] <= 6500, 'inspection triangle budget')
        need(exact_fields(row, {'triangles': 6432}), 'exact lower armor triangle delta')
        contact=row.get('lower_contact')
        need(type(contact) in (int,float) and math.isfinite(contact) and .002<=contact<=.009, 'visor contact')
        need(exact_fields(row, {'prior_mask': 0 if i % 2 == 0 else 2048}) and row.get('exact_restore') is True and row.get('warm_exact') is True, 'selection restoration')
        def load(name):
            file = root / f'f{i}_{name}.png'
            hashes[file.name] = hashlib.sha256(file.read_bytes()).hexdigest()
            with Image.open(file) as im:
                need(im.format == 'PNG' and getattr(im, 'n_frames', 1) == 1 and im.get_format_mimetype() == 'image/png' and im.width > 0 and im.height > 0, 'PNG frame')
                rgba = im.convert('RGBA')
                need(rgba.getcolors(32) is None, 'blank frame')
                return rgba
        a, b, c = (load(k) for k in ('body', 'integral', 'closeup'))
        restored, warm, front = load('restored'), load('warm'), load('front')
        need(a.size == b.size == restored.size == warm.size == c.size == front.size, 'paired viewport')
        need(a.tobytes() == restored.tobytes() and b.tobytes() == warm.tobytes(), 'exact RGBA restoration')
        box = row.get('head_bbox')
        area = bounds(box, a.size)
        need(area < a.width*a.height*.5, 'head bounds')
        mask = pixel_delta(a, b)
        changed = sum(mask.histogram()[1:])
        outside = changed - sum(mask.crop(box).histogram()[1:])
        need(changed >= 64 and outside == 0, 'localized head contribution')
        focus = row.get('closeup')
        need(isinstance(focus, dict) and all(focus.get(k) is True for k in ('same_actor', 'same_resources', 'focus_active')), 'closeup runtime identity')
        sizes = [focus.get('body_camera_size'), focus.get('camera_size')]
        need(all(type(v) in (float, int) and math.isfinite(v) for v in sizes) and 0 < sizes[1] < sizes[0], 'closeup camera magnification')
        close_area = bounds(focus.get('head_bbox'), c.size)
        need(close_area > area, 'closeup projected head enlargement')
        need(bounds(row.get('front_bbox'),front.size)>area, 'front projected head enlargement')
        need(min(sum(pixel_delta(front,reference).histogram()[1:]) for reference in (a,b,c))>=64,'distinct front raster')
        close_delta = min(sum(pixel_delta(c, reference).histogram()[1:]) for reference in (a, b))
        need(close_delta >= 64, 'distinct closeup raster')
        for key, image in [('body', a), ('integral', b), ('closeup', c), ('front', front)]:
            digest = hashlib.sha256(image.tobytes()).hexdigest()
            need(digest not in seen[key], 'duplicate faction raster')
            seen[key].add(digest)
        reports.append({'faction': i, 'changed_pixels': changed, 'outside_head': outside, 'viewport': list(a.size), 'head_bbox': box, 'triangles': row['triangles'], 'closeup_size': list(c.size), 'closeup_changed_pixels': close_delta, 'closeup_head_bbox': focus['head_bbox'], 'closeup_camera_ratio': sizes[1]/sizes[0]})
    return {'source_commit': source, 'frames': len(hashes), 'rows': reports, 'hashes': hashes}


if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('root')
    p.add_argument('--source', required=True)
    args = p.parse_args()
    print(json.dumps(audit(args.root, args.source), indent=2))
