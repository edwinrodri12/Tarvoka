"""Independent raster and resource receipt gate for the optional integral mask."""
import argparse
import hashlib
import json
from pathlib import Path
import re
from PIL import Image, ImageChops

STATES = ('original', 'candidate', 'restored', 'warm', 'close_original', 'close_candidate')
FLAGS = ('same_actor', 'same_body', 'same_camera', 'only_three', 'exact_restore', 'warm_exact', 'close_same_camera', 'whole_restore')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def exact(value, expected):
    return isinstance(value, dict) and all(type(value.get(k)) is int and value[k] == v for k, v in expected.items())


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, 'duplicate receipt key: ' + key)
        result[key] = value
    return result


def box_area(box, size):
    require(isinstance(box, list) and len(box) == 4 and all(type(v) is int for v in box), 'invalid head bounds')
    x0, y0, x1, y1 = box
    require(0 <= x0 < x1 <= size[0] and 0 <= y0 < y1 <= size[1], 'invalid head bounds')
    return (x1-x0)*(y1-y0)


def difference(a, b, box):
    channels = ImageChops.difference(a, b).split()
    mask = channels[0]
    for c in channels[1:]:
        mask = ImageChops.lighter(mask, c)
    total = sum(mask.histogram()[1:])
    return total, total - sum(mask.crop(box).histogram()[1:])


def audit(root, source):
    root = Path(root)
    r = json.loads((root/'receipt.json').read_text(), object_pairs_hook=unique_object)
    require(isinstance(r, dict) and re.fullmatch(r'[0-9a-f]{40}', source) and r.get('source_commit') == source, 'source identity')
    require(exact(r, {'failures': 0, 'retired': 8, 'retained': 0, 'retired_meshes': 24, 'retained_meshes': 0}), 'native resource retirement')
    rows = r.get('rows')
    require(isinstance(rows, list) and len(rows) == 8 and all(exact(x, {'faction': i}) for i, x in enumerate(rows)), 'eight factions')
    expected = {f'f{i}_{state}.png' for i in range(8) for state in STATES}
    require({p.name for p in root.glob('*.png')} == expected, 'exact capture inventory')
    hashes, reports = {}, []
    unique = {key: set() for key in ('original', 'candidate', 'close_original', 'close_candidate')}
    for i, row in enumerate(rows):
        require(exact(row, {'original_triangles': 6208, 'visible_meshes': 67, 'mask_triangles': 204, 'new_textures': 0}), 'mesh and texture inventory')
        old, new = row.get('source_triangles'), row.get('candidate_triangles')
        require(type(old) is int and type(new) is int and 204 < old <= 6208 and 0 < new == 6208-old+204 < 6208, 'triangle budget reduction')
        require(all(row.get(k) is True for k in FLAGS), 'native mask ownership and restoration')
        def load(state):
            path = root/f'f{i}_{state}.png'
            hashes[path.name] = hashlib.sha256(path.read_bytes()).hexdigest()
            with Image.open(path) as im:
                require(im.format == 'PNG' and im.get_format_mimetype() == 'image/png' and getattr(im, 'n_frames', 1) == 1 and im.width > 0 and im.height > 0, 'static PNG frame')
                rgba = im.convert('RGBA')
                require(rgba.getcolors(32) is None, 'blank frame')
                return rgba
        a, b, restored, warm, close_a, close_b = (load(s) for s in STATES)
        require(a.size == b.size == restored.size == warm.size == close_a.size == close_b.size, 'paired viewport')
        require(a.tobytes() == restored.tobytes() and b.tobytes() == warm.tobytes(), 'exact RGBA replay')
        box, close_box = row.get('head_bbox'), row.get('close_head_bbox')
        area, close_area = box_area(box, a.size), box_area(close_box, a.size)
        require(area < a.width*a.height*.5 and close_area > area, 'projected head scope')
        changed, outside = difference(a, b, box)
        close_changed, close_outside = difference(close_a, close_b, close_box)
        require(changed >= 64 and outside == 0, 'localized body mask')
        require(close_changed >= 64 and close_outside == 0, 'localized closeup mask')
        for key, frame in zip(unique, (a, b, close_a, close_b)):
            pixel_hash = hashlib.sha256(frame.tobytes()).hexdigest()
            require(pixel_hash not in unique[key], 'duplicate faction raster: ' + key)
            unique[key].add(pixel_hash)
        require(close_a.tobytes() != a.tobytes() and close_b.tobytes() != b.tobytes(), 'closeup aliases body raster')
        reports.append({'faction': i, 'changed_pixels': changed, 'outside_head': outside, 'closeup_changed_pixels': close_changed, 'closeup_outside_head': close_outside, 'triangles': new, 'triangles_saved': old-204})
    return {'source_commit': source, 'frames': len(hashes), 'rows': reports, 'hashes': hashes}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root', type=Path)
    parser.add_argument('--source', required=True)
    args = parser.parse_args()
    print(json.dumps(audit(args.root, args.source), indent=2))
