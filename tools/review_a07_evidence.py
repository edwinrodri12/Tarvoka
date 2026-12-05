"""Offline audit of A07 Godot PNG/log ZIPs (Python 3.10+, Pillow).
Image completeness and differences are not native geometry or artistic approval.
No archive extraction, no renderer, no mutation of the game or CI.
"""
import argparse
from collections import Counter
import hashlib
import io
import itertools
import json
import math
import re
import sys
import zipfile
from pathlib import Path, PurePosixPath

from PIL import Image, ImageChops

REVISIONS = {17: 77, 18: 78, 19: 80, 20: 81, 21: 82, 22: 85, 23: 87, 24: 89, 25: 90, 26: 92, 27: 94, 28: 95}
LOG_MARKERS = {
    'fighter-render.log': 'PASS A07 fighter V3 native geometry and reversible damage',
    'fighter-battle.log': 'PASS A07 real confirmed battle orders',
    'fighter-studio.log': 'PASS A07 shared Studio V3',
}
BAD_LOG = re.compile(r'(?m)^\s*(?:SCRIPT ERROR:|Parse Error:|ERROR:|Assertion failed)')


def require(condition, message):
    if not condition:
        raise ValueError(message)


def frames(revision):
    names = {f'f{f}-lod{lod}' for f in range(8) for lod in (6, 8, 13)}
    names |= {f'damage-d{d}' for d in range(5)}
    names |= {'damage-d1-no-scar', 'damage-d2-no-crown', 'shared-studio', 'studio-adaptive-mobile'}
    names |= {f'action-{s}' for s in ('attack', 'crash', 'impact')}
    names |= {f'battle-{s}' for s in ('attack', 'crash', 'flight', 'impact')}
    names |= {f'view-{s}' for s in ('front', 'rear', 'side', 'top', 'underside', 'intakes', 'wing-panels', 'dorsal-covers', 'optical-coating', 'optical-coating-no-grain', 'engine-finish', 'engine-no-petals', 'exhaust-recess', 'exhaust-no-termination')}
    for side in (-1, 1):
        names |= {f'{prefix}-{side}' for prefix in ('dorsal-without', 'engine-access', 'engine-access-no-panels', 'inboard-fin', 'inboard-fin-no-mark', 'shoulder-access', 'shoulder-access-no-panels', 'top-without', 'underside-without')}
        names.add(f'top-without-FaccionFighterEspina{side}')
    names |= {'side-without-FaccionFighterDeriva1', 'side-without-FaccionFighterMorro1', 'top-no-body-livery'}
    if revision >= 18:
        names.add('view-wing-no-service')
    if revision >= 19:
        names |= {'rear-no-fin-edges', 'top-no-radome'}
    if revision >= 20:
        names.add('top-no-aft-spine')
    if revision >= 21:
        names.add('top-no-flap-skins')
    if revision >= 22:
        names |= {'exhaust-no-liners', 'exhaust-throttle', 'exhaust-throttle-off'}
    if revision >= 23:
        names |= {'optical-no-FighterWindshield', 'optical-no-FighterCanopyFairing'}
    if revision >= 24:
        names |= {'wing-profile', 'wing-profile-flat'}
    if revision >= 25:
        names.add('damage-d2-legacy-smoke')
    if revision >= 26:
        names |= {'action-impact-legacy', 'action-bullet'}
    if revision >= 27:
        names |= {'damage-d3-flat-flame', 'damage-d4-legacy-fracture'}
    if revision >= 28:
        names.add('damage-d2-spaced-smoke')
    require(len(names) == REVISIONS[revision], 'internal revision inventory mismatch')
    return {f'a07-{s}.png' for s in names}


def controls(revision):
    pairs = [('view-top', 'top-no-body-livery'), ('view-engine-finish', 'view-engine-no-petals'),
             ('view-optical-coating', 'view-optical-coating-no-grain'), ('view-exhaust-recess', 'view-exhaust-no-termination'),
             ('damage-d1', 'damage-d1-no-scar'), ('damage-d2', 'damage-d2-no-crown')]
    for side in (-1, 1):
        pairs += [('view-dorsal-covers', f'dorsal-without-{side}'),
                  (f'engine-access-{side}', f'engine-access-no-panels-{side}'),
                  (f'inboard-fin-{side}', f'inboard-fin-no-mark-{side}'),
                  (f'shoulder-access-{side}', f'shoulder-access-no-panels-{side}'),
                  ('view-top', f'top-without-{side}'), ('view-top', f'top-without-FaccionFighterEspina{side}'),
                  ('view-underside', f'underside-without-{side}')]
    pairs += [('view-side', f'side-without-{s}') for s in ('FaccionFighterDeriva1', 'FaccionFighterMorro1')]
    if revision >= 18:
        pairs.append(('view-wing-panels', 'view-wing-no-service'))
    if revision >= 19:
        pairs += [('view-rear', 'rear-no-fin-edges'), ('view-top', 'top-no-radome')]
    if revision >= 20:
        pairs.append(('view-top', 'top-no-aft-spine'))
    if revision >= 21:
        pairs.append(('view-top', 'top-no-flap-skins'))
    if revision >= 22:
        pairs += [('view-exhaust-recess', 'exhaust-no-liners'), ('exhaust-throttle', 'exhaust-throttle-off')]
    if revision >= 23:
        pairs += [('view-optical-coating', f'optical-no-{name}') for name in ('FighterWindshield', 'FighterCanopyFairing')]
    if revision >= 24:
        pairs.append(('wing-profile', 'wing-profile-flat'))
    if revision >= 25:
        pairs.append(('damage-d2', 'damage-d2-legacy-smoke'))
    if revision >= 26:
        pairs.append(('action-impact', 'action-impact-legacy'))
    if revision >= 27:
        pairs += [('damage-d3', 'damage-d3-flat-flame'), ('damage-d4', 'damage-d4-legacy-fracture')]
    if revision >= 28:
        pairs.append(('damage-d2', 'damage-d2-spaced-smoke'))
    return [(f'a07-{a}.png', f'a07-{b}.png') for a, b in pairs]


def delta(a, b, threshold):
    require(a.size == b.size, 'cannot compare different image sizes')
    r, g, b = ImageChops.difference(a, b).split()
    peak = ImageChops.lighter(ImageChops.lighter(r, g), b)
    mask = peak.point([0 if v <= threshold else 255 for v in range(256)])
    return {'pixels': mask.histogram()[255], 'bounds': mask.getbbox()}


def native_sampled_delta(a, b):
    """Match Godot _changed_pixels: even x/y, RGB channel delta > 0.04."""
    require(a.size == b.size, 'cannot compare different image sizes')
    r, g, b = ImageChops.difference(a, b).split()
    peak = ImageChops.lighter(ImageChops.lighter(r, g), b)
    width, height = peak.size
    mask = peak.point([0 if v <= 10 else 255 for v in range(256)]).tobytes()
    return sum(mask[y * width:(y + 1) * width:2].count(255) for y in range(0, height, 2))


def read_archive(path, revision, expected_sha=None):
    path = Path(path)
    with path.open('rb') as file:
        digest = hashlib.file_digest(file, 'sha256').hexdigest() if hasattr(hashlib, 'file_digest') else hashlib.sha256(file.read()).hexdigest()
    require(expected_sha is None or digest == expected_sha.lower().removeprefix('sha256:'), 'archive SHA256 mismatch')
    images, hashes, logs = {}, {}, {}
    with zipfile.ZipFile(path) as archive:
        files = {}
        for info in archive.infolist():
            if info.is_dir():
                continue
            name = PurePosixPath(info.filename).name
            require(name not in files, f'duplicate ZIP basename: {name}')
            require(info.file_size <= 12_000_000, f'oversized evidence entry: {name}')
            files[name] = info
        require(set(files) == frames(revision) | set(LOG_MARKERS) | {'import.log'}, 'missing or unexpected evidence entries')
        for name, entry in files.items():
            data = archive.read(entry)
            if name.endswith('.log'):
                logs[name] = data.decode('utf-8', errors='strict')
                continue
            hashes[name] = hashlib.sha256(data).hexdigest()
            with Image.open(io.BytesIO(data)) as image:
                size = ((1152, 648) if name.startswith('a07-battle-') else (1280, 720) if name == 'a07-shared-studio.png' else (844, 390) if name == 'a07-studio-adaptive-mobile.png' else (960, 680))
                require(image.format == 'PNG' and image.size == size and image.mode in ('RGB', 'RGBA'), f'invalid image format or dimensions: {name}')
                image.verify()
            with Image.open(io.BytesIO(data)) as image:
                if image.mode == 'RGBA':
                    require(image.getchannel('A').getextrema() == (255, 255), f'nonopaque render: {name}')
                images[name] = image.convert('RGB')
    return digest, images, hashes, logs


def fit_report(log, region, names, lods=(8, 13)):
    """Require all faction/LOD measurements from an actual native geometry gate."""
    matches = re.findall(rf'(?m)^A07 {re.escape(region)} fit lod(\d+) ([\w-]+) max position error: (\S+)$', log)
    expected = {(str(lod), name): 8 for lod in lods for name in names}
    counts = Counter((lod, name) for lod, name, _ in matches)
    try:
        errors = [float(value) for _, _, value in matches]
    except ValueError:
        errors = []
    valid = len(errors) == len(matches) and all(math.isfinite(v) and 0 <= v < 0.001 for v in errors)
    finite = [v for v in errors if math.isfinite(v)]
    return {'measurements': len(matches), 'max_position_error': max(finite, default=None),
            'limit_exclusive': 0.001, 'pass': counts == expected and valid}


def aft_fit_report(log):
    return fit_report(log, 'aft', ('FighterAftSpineSeal', 'FighterAftSpineLid'))


def audit(path, revision, expected_sha=None, threshold=12, baseline=None):
    digest, images, hashes, logs = read_archive(path, revision, expected_sha)
    log_status = {name: {'marker_present': marker in logs[name], 'error_lines': len(BAD_LOG.findall(logs[name]))} for name, marker in LOG_MARKERS.items()}
    log_status['import.log'] = {'error_lines': len(BAD_LOG.findall(logs['import.log']))}
    native_log_pass = all(row.get('marker_present', True) and not row['error_lines'] for row in log_status.values())
    fit = aft_fit_report(logs['fighter-render.log']) if revision >= 20 else None
    if fit is not None:
        native_log_pass = native_log_pass and fit['pass']
    canopy_fit = fit_report(logs['fighter-render.log'], 'canopy', ('FighterWindshield', 'FighterCanopyFairing')) if revision >= 23 else None
    if canopy_fit is not None:
        native_log_pass = native_log_pass and canopy_fit['pass']
    wing_fit = fit_report(logs['fighter-render.log'], 'wing profile', ('side-1', 'side1'), (6, 8, 13)) if revision >= 24 else None
    if wing_fit is not None:
        native_log_pass = native_log_pass and wing_fit['pass']
    comparisons = {}
    weak_controls = []
    for a, b in controls(revision):
        info = delta(images[a], images[b], threshold)
        require(info['pixels'] > 0, f'no visible change at selected threshold: {b}')
        if b in ('a07-optical-no-FighterWindshield.png', 'a07-optical-no-FighterCanopyFairing.png', 'a07-wing-profile-flat.png', 'a07-damage-d2-legacy-smoke.png', 'a07-action-impact-legacy.png', 'a07-damage-d3-flat-flame.png', 'a07-damage-d4-legacy-fracture.png', 'a07-damage-d2-spaced-smoke.png'):
            sampled = native_sampled_delta(images[a], images[b])
            info.update(native_sampled_pixels=sampled, native_minimum_exclusive=20, native_visibility_pass=sampled > 20)
            if sampled <= 20:
                weak_controls.append(b)
        comparisons[b] = info
    faction_pairs, silhouette = {}, {}
    for lod in (6, 8, 13):
        names = [f'a07-f{f}-lod{lod}.png' for f in range(8)]
        counts = [delta(images[a], images[b], threshold)['pixels'] for a, b in itertools.combinations(names, 2)]
        require(min(counts) > 0, f'indistinguishable factions at LOD{lod}')
        faction_pairs[str(lod)] = {'pairs': len(counts), 'min_changed_pixels': min(counts), 'max_changed_pixels': max(counts)}
        for name in names:
            image = images[name]
            bg = Image.new('RGB', image.size, image.getpixel((0, 0)))
            info = delta(image, bg, threshold)
            require(info['pixels'] > 1000 and info['bounds'] is not None, f'blank or tiny model: {name}')
            silhouette[name] = info
    damage = {str(d): delta(images[f'a07-damage-d{d-1}.png'], images[f'a07-damage-d{d}.png'], threshold) for d in range(1, 5)}
    require(all(row['pixels'] > 0 for row in damage.values()), 'indistinguishable damage stages')
    result = {'revision': f'3.{revision}', 'archive_sha256': digest, 'images': len(images), 'image_audit_pass': not weak_controls, 'weak_visual_controls': weak_controls, 'native_logs_report_pass': native_log_pass, 'log_status': log_status, 'threshold_max_rgb_delta': threshold, 'controls': comparisons, 'faction_pairs': faction_pairs, 'silhouette': silhouette, 'damage_deltas': damage, 'image_sha256': hashes}
    if fit is not None:
        result['aft_fit'] = fit
    if canopy_fit is not None:
        result['canopy_fit'] = canopy_fit
    if wing_fit is not None:
        result['wing_fit'] = wing_fit
    if baseline is not None:
        base_path, base_revision = baseline
        base_digest, base_images, _, _ = read_archive(base_path, base_revision)
        names = [f'a07-f0-lod{lod}.png' for lod in (6, 8, 13)] + [f'a07-view-{v}.png' for v in ('front', 'rear', 'side', 'top', 'underside')]
        result['baseline'] = {'revision': f'3.{base_revision}', 'archive_sha256': base_digest, 'same_view_deltas': {name: delta(images[name], base_images[name], threshold) for name in names}}
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--revision', type=int, choices=REVISIONS, required=True)
    parser.add_argument('--sha256')
    parser.add_argument('--threshold', type=int, choices=range(1, 256), default=12, metavar='1..255')
    parser.add_argument('--baseline', type=Path)
    parser.add_argument('--baseline-revision', type=int, choices=REVISIONS)
    parser.add_argument('--output', type=Path)
    args = parser.parse_args(argv)
    if (args.baseline is None) != (args.baseline_revision is None):
        parser.error('provide both baseline arguments')
    try:
        result = audit(args.archive, args.revision, args.sha256, args.threshold, (args.baseline, args.baseline_revision) if args.baseline else None)
        payload = json.dumps(result, indent=2) + '\n'
        if args.output:
            args.output.write_text(payload, encoding='utf-8')
        else:
            print(payload, end='')
        if not result['image_audit_pass']:
            return 1
        return 0 if result['native_logs_report_pass'] else 2
    except (ValueError, OSError, zipfile.BadZipFile, UnicodeError) as error:
        print(f'A07 evidence audit failed: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
