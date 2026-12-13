"""Independent native Android tactical Guard raster proof."""
import hashlib
import math
from pathlib import Path
from PIL import Image, ImageChops

STATES = ('original', 'active', 'restored', 'reactivated', 'final', 'peer', 'selected', 'selected_restored')


def need(ok, message):
    if not ok:
        raise ValueError(message)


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
    need(receipt.get('masks') == [0, 4095, 0, 4095, 0, 0, 4095, 0], 'tactical owner masks')
    need(receipt.get('textures') == 39 and receipt.get('parts') == 29, 'tactical resource inventory')
    need(receipt.get('texture_retirements') == [39, 39, 39] and receipt.get('retained_textures') == [0, 0, 0], 'tactical texture retirement')
    clip = receipt.get('depth_clip', {})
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
            need(im.format == 'PNG' and list(im.size) == viewport, 'tactical viewport')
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
    return {'frames': len(hashes), 'hashes': hashes, 'comparisons': comparisons, 'depth_clip': clip, 'actor_bbox': box}
