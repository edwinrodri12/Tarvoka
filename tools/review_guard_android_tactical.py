"""Independent native Android tactical Guard raster proof."""
import hashlib
import math
from pathlib import Path
from PIL import Image, ImageChops

STATES = ('original', 'active', 'restored', 'reactivated', 'final', 'peer', 'selected', 'selected_restored')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def exact_counts(value, expected):
    return isinstance(value, list) and all(type(x) is int for x in value) and value == expected


def static_png(im):
    return im.format == 'PNG' and getattr(im, 'n_frames', 1) == 1 and im.get_format_mimetype() == 'image/png'


def delta(a, b, box):
    channels = ImageChops.difference(a, b).split()
    mask = channels[0]
    for ch in channels[1:]:
        mask = ImageChops.lighter(mask, ch)
    count = sum(mask.histogram()[1:])
    inside = sum(mask.crop(box).histogram()[1:])
    return {'changed_pixels': count, 'outside_actor': count - inside}


def audit_tactical(root, receipt, viewport):
    root = Path(root)
    need(isinstance(receipt, dict), 'tactical receipt missing')
    need(all(receipt.get(k) is True for k in ('state_unchanged', 'same_resources', 'banks_released', 'exact_restore', 'peer_exact', 'selected_exact')), 'tactical runtime proof')
    need(exact_counts(receipt.get('masks'), [0, 4095, 0, 4095, 0, 0, 4095, 0]), 'tactical owner masks')
    need(type(receipt.get('textures')) is int and receipt['textures'] == 39 and type(receipt.get('parts')) is int and receipt['parts'] == 29, 'tactical resource inventory')
    need(exact_counts(receipt.get('texture_retirements'), [39, 39, 39]) and exact_counts(receipt.get('retained_textures'), [0, 0, 0]), 'tactical texture retirement')
    cycles = receipt.get('activation_inventory')
    need(isinstance(cycles, list) and len(cycles) == 3 and all(isinstance(c, dict) and type(c.get('parts')) is int and c['parts'] == 29 and type(c.get('textures')) is int and c['textures'] == 39 and c.get('contacts') is True for c in cycles), 'tactical activation inventory')
    clip = receipt.get('depth_clip', {})
    need(isinstance(clip, dict), 'tactical clip values')
    values = [clip.get(k) for k in ('near', 'far', 'default_far')]
    need(all(type(x) in (int, float) and math.isfinite(x) for x in values), 'tactical clip values')
    near, far, default = values
    need(0 < near < far < default and far >= 32, 'tactical depth precision')
    box = receipt.get('actor_bbox')
    need(isinstance(box, list) and len(box) == 4 and all(type(x) is int for x in box), 'tactical actor bounds')
    x0, y0, x1, y1 = box
    need(0 <= x0 < x1 <= viewport[0] and 0 <= y0 < y1 <= viewport[1], 'tactical actor bounds')
    need((x1-x0)*(y1-y0) < viewport[0]*viewport[1]*.75, 'tactical region too broad')
    expected = {f'map_{s}.png' for s in STATES}
    need({p.name for p in root.glob('*.png')} == expected, 'tactical image inventory')
    hashes, comparisons = {}, {}
    def load(state):
        file = root / f'map_{state}.png'
        hashes[file.name] = hashlib.sha256(file.read_bytes()).hexdigest()
        with Image.open(file) as im:
            need(static_png(im) and list(im.size) == viewport, 'tactical viewport')
            rgba = im.convert('RGBA')
            need(rgba.getcolors(32) is None, 'tactical blank raster')
            return rgba
    base, active = load('original'), load('active')
    d = delta(base, active, box)
    need(d['changed_pixels'] >= 64 and d['outside_actor'] == 0, 'tactical localized activation')
    comparisons['activation'] = d
    for state in STATES[2:]:
        reference = active if state in ('reactivated', 'selected') else base
        d = delta(reference, load(state), box)
        need(d['changed_pixels'] == 0, 'tactical exact replay ' + state)
        comparisons[state] = d
    return {'frames': len(hashes), 'hashes': hashes, 'comparisons': comparisons, 'depth_clip': clip, 'actor_bbox': box, 'activation_inventory': cycles}
