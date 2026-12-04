"""Audit V93 -> V94 or V94.5 -> V95 native evidence; requires Pillow, not Godot."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import zipfile

from PIL import Image, ImageChops

PREFIX = 'infantry-v2/'
PHASES = {f'v94_logistic_pack_{side}.png' for side in (-1, 0, 1)}
LINEUPS = {'v15_six_official_front.png', 'v15_six_official_rear.png'}
# Measured V93 logistic silhouette x443..521, y260..432. Limit change to pack.
MASK = (438, 302, 527, 370)
ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces',
          'active_material_resources', 'active_albedo_normal_textures',
          'decoded_texture_bytes')
KEYS = {f'{r}:{f}:{lod}' for r in ROLES for f in range(8) for lod in (8, 13)}
DELTA = (204, 0, 0, 0, 0, 0)
V95_PHASES = {f'v95_logistic_canteens_{side}.png' for side in (-1, 0, 1)}
V95_DELTA = (864, 0, 0, 0, 0, 0)
# Lower torso only; measured against the actual V94 formation PNG.
V95_MASK = (438, 330, 527, 385)
# Cross-run renderer noise only. Formation masks and resources remain exact.
RASTER_LIMIT = (256, 40, 6400)  # changed pixels, pixels >8, sum of max RGB deltas
RASTER_TOTAL_LIMIT = (7000, 700, 60000)
LEGACY_TARGET = 'infantry_infantry_logistic_f0.png'  # Models.build(..., 13), not V1 geometry


def pixel_metrics(old, new):
    with Image.open(io.BytesIO(old)) as a, Image.open(io.BytesIO(new)) as b:
        need(a.size == b.size, 'native frame size mismatch')
        r, g, b = ImageChops.difference(a.convert('RGB'), b.convert('RGB')).split()
        hist = ImageChops.lighter(ImageChops.lighter(r, g), b).histogram()
        return (sum(hist[1:]), sum(hist[9:]), sum(i*n for i,n in enumerate(hist)))



def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def unique_object(items):
    result = {}
    for key, value in items:
        need(key not in result, f'duplicate JSON key: {key}')
        result[key] = value
    return result


def digest(data):
    return hashlib.sha256(data).hexdigest()


def image_receipt(data, size, lineup=False, mask=MASK):
    with Image.open(io.BytesIO(data)) as image:
        need(image.format == 'PNG' and image.size == size and image.mode in ('RGB', 'RGBA'), 'invalid native PNG format')
        image.verify()
    with Image.open(io.BytesIO(data)) as image:
        if image.mode == 'RGBA':
            need(image.getchannel('A').getextrema() == (255, 255), 'transparent native PNG')
        rgb = image.convert('RGB')
        decoded = digest(rgb.tobytes())
        outside = None
        if lineup:
            x0, y0, x1, y1 = mask
            w, h = size
            outside = digest(b''.join(rgb.crop(rect).tobytes() for rect in (
                (0, 0, w, y0), (0, y0, x0, y1), (x1, y0, w, y1), (0, y1, w, h))))
        return decoded, outside


def archive(path, count, mask=MASK):
    frames, formations, legacy = {}, {}, {}
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)), 'duplicate ZIP entries')
        for info in z.infolist():
            if not info.filename.endswith('.png'):
                continue
            prefix = next((p for p in (PREFIX, 'infantry-v1/') if info.filename.startswith(p)), None)
            if prefix is None:
                continue
            name = info.filename[len(prefix):]
            need('/' not in name and 0 < info.file_size <= 16*1024**2, 'invalid native PNG entry')
            data = z.read(info)
            if prefix == PREFIX:
                decoded, outside = image_receipt(data, (840, 700), name in LINEUPS, mask)
                frames[name] = decoded
                if outside is not None:
                    formations[name] = outside
            else:
                legacy[name] = image_receipt(data, (800, 640))[0]
        need(len(frames) == count and set(formations) == LINEUPS and len(legacy) == 17, 'wrong native capture set')
        info = z.getinfo(PREFIX+'family-performance.json')
        need(0 < info.file_size <= 4*1024**2, 'invalid resource report size')
        report = json.loads(z.read(info), object_pairs_hook=unique_object)
        need(type(report.get('schema')) is int and report['schema'] == 1 and
             type(report.get('configurations')) is int and report['configurations'] == 160, 'invalid resource report schema')
        rows = report['models']
        need(isinstance(rows, dict) and set(rows) == KEYS, 'wrong model configuration set')
        states = {}
        for key, row in rows.items():
            role, f, lod = key.split(':')
            need(row.get('role') == role and type(row.get('faction')) is int and row['faction'] == int(f) and
                 type(row.get('lod')) is int and row['lod'] == int(lod), 'wrong model identity')
            need(all(type(row.get(k)) is int and row[k] >= 0 for k in FIELDS) and
                 all(row[k] > 0 for k in FIELDS[:4]), 'invalid resource values')
            states[key] = tuple(row[k] for k in FIELDS)
    return frames, states, formations, legacy


def compare(old, new, measure=None, revision='V94', signatures=None):
    need(revision in ('V94', 'V95'), 'unsupported comparison revision')
    old_count, new_count, phases, delta = (324, 327, V95_PHASES, V95_DELTA) if revision == 'V95' else (321, 324, PHASES, DELTA)
    a, states_a, masks_a, legacy_a = old
    b, states_b, masks_b, legacy_b = new
    need(len(a) == old_count and len(b) == new_count and set(a) <= set(b) and set(b)-set(a) == phases, f'missing historical or {revision} macro names')
    if revision == 'V95':
        need(PHASES <= set(a), 'missing V94 baseline macros')
    need(len({b[n] for n in phases}) == 3 and not any(b[n] in a.values() for n in phases), f'duplicate or reused {revision} decoded macro')
    isolation = None
    if signatures is not None:
        need(revision == 'V95', 'native isolation proof is V95-only')
        from logistic_v95_isolation import verify_exact_pair
        isolation = verify_exact_pair(old, new, *signatures)
    need(set(masks_a) == set(masks_b) == LINEUPS and (masks_a == masks_b or isolation is not None), 'pixels changed outside logistic formation region')
    need(len(legacy_a) == len(legacy_b) == 17 and set(legacy_a) == set(legacy_b), 'V1 comparison names changed')
    need(set(states_a) == set(states_b) == KEYS, 'wrong configuration set')
    equal = 0
    for key in sorted(KEYS):
        expected = delta if key.startswith('infantry_logistic:') and key.endswith(':13') else (0,)*6
        before, after = states_a[key], states_b[key]
        need(tuple(y-x for x,y in zip(before, after)) == expected, f'resource regression: {key}')
        equal += sum(x == y for x, y in zip(before, after))
    changed = sorted(n for n in a if a[n] != b[n])
    noise = {}
    totals = [0, 0, 0]

    def check_noise(path, reason):
        need(measure is not None, reason)
        counts = measure(path)
        need(len(counts) == 3 and all(type(n) is int and n >= 0 for n in counts), reason)
        if isolation is None:
            need(all(n <= limit for n, limit in zip(counts, RASTER_LIMIT)), reason)
        noise[path] = counts
        for i, n in enumerate(counts):
            totals[i] += n
        if isolation is None:
            need(all(n <= limit for n, limit in zip(totals, RASTER_TOTAL_LIMIT)), 'aggregate raster variation exceeds limit')

    for name in sorted(legacy_a):
        if legacy_a[name] != legacy_b[name] and name != LEGACY_TARGET:
            check_noise('infantry-v1/'+name, f'V1 comparison changed: {name}')
    for name in changed:
        if name not in LINEUPS and not ('infantry_logistic' in name and not name.startswith('v3_tactical_')) and not (revision == 'V95' and name in PHASES):
            check_noise(PREFIX+name, f'non-target pixels changed: {name}')
    need('v17_infantry_logistic_kit_rear.png' in changed and 'v15_six_official_rear.png' in changed, 'missing visible rear pack change')
    if revision == 'V95':
        need(any(n in changed for n in PHASES), 'missing visible V94 macro canteen change')
    if isolation is not None:
        need(totals == [4755, 4673, 310398], 'pinned raster metrics differ')
    return {'revision': revision, 'baseline_frames': len(a), 'candidate_frames': len(b), 'legacy_frames': len(legacy_a),
            'changed_frames': changed, 'configurations': len(states_a), 'equal_resource_values': equal,
            'logistic_lod13_triangle_delta': delta[0], 'cross_run_raster_variation': noise,
            'raster_variation_totals': totals, 'exact_native_isolation': isolation,
            'native_geometry_approved': False, 'art_approved': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--revision', choices=('V94','V95'), default='V94')
    parser.add_argument('--native-signatures', type=Path, nargs=2, metavar=('BASELINE_JSON','CANDIDATE_JSON'))
    args = parser.parse_args()
    old_count, new_count, mask = (324,327,V95_MASK) if args.revision == 'V95' else (321,324,MASK)
    old, new = archive(args.baseline, old_count, mask), archive(args.candidate, new_count, mask)
    signatures = None
    if args.native_signatures:
        signatures = [json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique_object) for path in args.native_signatures]
    with zipfile.ZipFile(args.baseline) as a, zipfile.ZipFile(args.candidate) as b:
        result = compare(old, new, lambda name: pixel_metrics(a.read(name), b.read(name)), args.revision, signatures)
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
