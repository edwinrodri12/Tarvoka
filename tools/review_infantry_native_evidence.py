"""Offline native infantry evidence comparison; requires Pillow, not Godot.

Validates archive integrity, image decode/content and stable resource receipts.
Does not certify artistic approval, provenance of supplied ZIPs, or device FPS.
"""
import argparse
import hashlib
import io
import json
import re
from statistics import median
import warnings
import zipfile
from pathlib import Path, PurePosixPath

from PIL import Image, ImageChops, ImageStat

METRICS = 'infantry-v2/family-performance.json'
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces',
          'active_material_resources', 'active_albedo_normal_textures',
          'decoded_texture_bytes')
ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
# Approved art/UI identities, not a declaration of tactical availability.
CORE_ROLES = ('line', 'infantry_commando', 'infantry_sniper', 'infantry_engineer',
              'infantry_logistic', 'infantry_medic')
EXPECTED = {f'{role}:{faction}:{lod}' for role in ROLES
            for faction in range(8) for lod in (8, 13)}
MACROS = ('infantry-v2/v66_medic_hip_pouch.png',
          'infantry-v2/v76_medic_protected_case.png',
          'infantry-v2/v78_medic_shoulder_rear_macro_-1.png',
          'infantry-v2/v78_medic_shoulder_rear_macro_1.png')


# The legacy branch archived 465+ images and medical-specific macros.
# Current main intentionally has a different, exact native suite of 199 PNGs.
# Never silently accept the smaller set under the legacy contract.
CURRENT_COUNTS = {
    "infantry-v1": 17, "infantry-v2": 38, "infantry-v6": 34,
    "infantry-v12": 8, "infantry-v123-opaque": 10,
    "engineer-v13": 10, "engineer-v14": 10, "engineer-v15": 10,
    "engineer-v16": 10, "engineer-v17": 52,
}
CURRENT_V2_NAMES = {"infantry-v2/g01_baseline_v1.png"} | {
    f"infantry-v2/v2_{role}_f0_{angle}.png" for role in ROLES for angle in ("front", "back")
} | {f"infantry-v2/v2_line_f{f}_front.png" for f in range(1, 8)} | {
    f"infantry-v2/v3_tactical_{role}_f0.png" for role in ROLES
}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique(items):
    result = {}
    for key, value in items:
        need(key not in result, f'duplicate JSON key: {key}')
        result[key] = value
    return result


def sha(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(block)
    return h.hexdigest()


def receipt(raw):
    doc = json.loads(raw, object_pairs_hook=unique)
    need(type(doc) is dict and type(doc.get('schema')) is int and doc['schema'] == 1,
         'unknown metrics schema')
    models = doc.get('models')
    need(type(models) is dict and type(doc.get('configurations')) is int and
         doc['configurations'] == len(EXPECTED) and set(models) == EXPECTED,
         'missing or unexpected role/faction/LOD configurations')
    result = {}
    for key, row in models.items():
        role, faction, lod = key.split(':')
        need(type(row) is dict and row.get('role') == role and
             type(row.get('faction')) is int and row['faction'] == int(faction) and
             type(row.get('lod')) is int and row['lod'] == int(lod),
             f'configuration identity mismatch: {key}')
        for index, field in enumerate(FIELDS):
            value = row.get(field)
            need(type(value) is int and value >= (1 if index < 4 else 0),
                 f'invalid metric {key}/{field}')
        result[key] = {field: row[field] for field in FIELDS}
    return result


def part_receipts(doc, models):
    """Validate complete visible MeshInstance3D groups against aggregate costs."""
    if 'part_receipt_version' not in doc:
        return None  # older exact receipts did not record part breakdown
    need(type(doc['part_receipt_version']) is int and doc['part_receipt_version'] == 1,
         'unknown native part receipt version')
    result = {}
    for key, metrics in models.items():
        groups = doc['models'][key].get('visible_part_groups')
        need(type(groups) is dict and 0 < len(groups) <= metrics['visible_meshes'],
             'invalid visible part groups: ' + key)
        for name, row in groups.items():
            need(isinstance(name, str) and bool(name) and len(name) <= 512 and
                 type(row) is dict and set(row) == {'mesh_count', 'triangles'} and
                 type(row['mesh_count']) is int and row['mesh_count'] > 0 and
                 type(row['triangles']) is int and row['triangles'] >= 0,
                 'invalid part receipt: ' + key + '/' + name)
        need(sum(row['mesh_count'] for row in groups.values()) == metrics['visible_meshes'] and
             sum(row['triangles'] for row in groups.values()) == metrics['visible_triangles'],
             'part receipt totals differ: ' + key)
        result[key] = groups
    return result


def image_evidence(raw, name):
    with warnings.catch_warnings():
        warnings.simplefilter('error', Image.DecompressionBombWarning)
        with Image.open(io.BytesIO(raw)) as img:
            need(img.format == 'PNG' and img.mode in ('RGB', 'RGBA') and
                 0 < img.width <= 4096 and 0 < img.height <= 4096,
                 f'invalid image format: {name}')
            size = img.size
            img.verify()
        with Image.open(io.BytesIO(raw)) as img:
            img.load()
            if img.mode == 'RGBA':
                need(img.getchannel('A').getextrema() == (255, 255),
                     f'nonopaque native screenshot: {name}')
            rgb = img.convert('RGB')
            rgb.thumbnail((96, 96), Image.Resampling.BOX)
            contrast = max(ImageStat.Stat(rgb).stddev)
    need(contrast >= 1.0, f'blank or near-uniform image: {name}')
    return {'size': list(size), 'sha256': sha(raw), 'contrast': round(contrast, 6)}


def inspect(path, profile="legacy"):
    need(profile in ("legacy", "current-native-v1"), "unknown evidence profile")
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        need(0 < len(entries) <= 2000 and
             sum(item.file_size for item in entries) <= 1024 ** 3 and
             all(item.file_size <= 32 * 1024 ** 2 for item in entries),
             'archive exceeds evidence bounds')
        names = [item.filename for item in entries]
        need(len(names) == len(set(names)), 'duplicate archive entry')
        for name in names:
            p = PurePosixPath(name)
            need(not p.is_absolute() and '..' not in p.parts and '\\' not in name,
                 f'unsafe archive entry: {name}')
        need(METRICS in names, 'missing family metrics or required medical macro')
        if profile == "legacy":
            need(all(name in names for name in MACROS), 'missing family metrics or required medical macro')
        raw = archive.read(METRICS)
        models = receipt(raw)
        source_commit = None
        parts = None
        if profile == "current-native-v1":
            doc = json.loads(raw, object_pairs_hook=unique)
            source_commit = doc.get("source_commit")
            need(doc.get("capture_profile") == profile and doc.get("factory") == "UnitModels3D.build"
                 and isinstance(source_commit, str) and re.fullmatch(r"[0-9a-f]{40}", source_commit),
                 "wrong current native evidence identity")
            parts = part_receipts(doc, models)
        images = {}
        for item in entries:
            if item.is_dir():
                continue
            data = archive.read(item)  # verifies ZIP CRC even for non-PNG evidence
            if item.filename.endswith('.png'):
                images[item.filename] = image_evidence(data, item.filename)
        if profile == "legacy":
            need(len(images) >= 465 and sum(n.startswith('infantry-v2/') for n in images) >= 300,
                 'missing expected native family image coverage')
        else:
            counts = {}
            for name in images:
                path_parts = PurePosixPath(name).parts
                need(len(path_parts) == 2 and path_parts[0] in CURRENT_COUNTS, "unexpected current native capture")
                counts[path_parts[0]] = counts.get(path_parts[0], 0) + 1
            need(counts == CURRENT_COUNTS, "wrong current native capture coverage")
            need({name for name in images if name.startswith("infantry-v2/")} == CURRENT_V2_NAMES,
                 "missing current role/faction/LOD capture")
    return {'archive_sha256': file_sha(path), 'metrics_sha256': sha(raw),
            'profile': profile, 'source_commit': source_commit,
            'models': models, 'images': images, 'part_groups': parts}


FAMILY_COMPOSITES = {'infantry-v2/v15_six_official_front.png',
                     'infantry-v2/v15_six_official_rear.png'}


def pixel_delta(old, new):
    """Exact RGB difference; PNG metadata/compression is not a visual change."""
    with Image.open(io.BytesIO(old)) as a, Image.open(io.BytesIO(new)) as b:
        need(a.size == b.size, 'pixel comparison requires identical dimensions')
        diff = ImageChops.difference(a.convert('RGB'), b.convert('RGB'))
        red, green, blue = diff.split()
        maximum = ImageChops.lighter(ImageChops.lighter(red, green), blue)
        histogram = maximum.histogram()
        pixels = a.width * a.height
        changed = pixels - histogram[0]
        return {'changed_pixels': changed, 'total_pixels': pixels,
                'changed_fraction': changed / pixels,
                'max_channel_delta': maximum.getextrema()[1],
                'mean_absolute_channel_delta': sum(ImageStat.Stat(diff).mean) / 3,
                'bounds': maximum.getbbox()}


def visual_scope(before_path, after_path, before, after, max_other_changed_pixels=None):
    """Name-based grouping only; report pixels, never infer artistic equivalence."""
    changed = sorted(name for name in before['images'] if
                     before['images'][name]['sha256'] != after['images'][name]['sha256'])
    report = {'medical_named_changes': 0, 'family_composites': [], 'other_images': []}
    with zipfile.ZipFile(before_path) as a, zipfile.ZipFile(after_path) as b:
        for name in changed:
            if 'medic' in PurePosixPath(name).name.lower():
                report['medical_named_changes'] += 1
                continue
            old, new = a.read(name), b.read(name)
            need(sha(old) == before['images'][name]['sha256'] and
                 sha(new) == after['images'][name]['sha256'],
                 f'archive changed during comparison: {name}')
            row = {'image': name, **pixel_delta(old, new)}
            bucket = 'family_composites' if name in FAMILY_COMPOSITES else 'other_images'
            report[bucket].append(row)
            if bucket == 'other_images' and max_other_changed_pixels is not None:
                need(row['changed_pixels'] <= max_other_changed_pixels,
                     f'outside medical scope: {name}: {row["changed_pixels"]} changed pixels')
    return report


def resource_summary(evidence):
    """Report paired LOD costs, not a device FPS or GPU memory estimate."""
    models = evidence['models']
    need(set(models) == EXPECTED, 'incomplete family summary configurations')

    def stats(values):
        return {'min': min(values), 'median': median(values), 'max': max(values)}

    roles = {}
    for role in ROLES:
        rows = {}
        for field in FIELDS:
            tactical = [models[f'{role}:{f}:8'][field] for f in range(8)]
            hero = [models[f'{role}:{f}:13'][field] for f in range(8)]
            rows[field] = {'lod8': stats(tactical), 'lod13': stats(hero),
                           'lod8_minus_lod13': stats([a-b for a, b in zip(tactical, hero)]),
                           'lod8_higher_factions': [f for f in range(8) if tactical[f] > hero[f]]}
        tactical = [models[f'{role}:{f}:8']['visible_triangles'] for f in range(8)]
        hero = [models[f'{role}:{f}:13']['visible_triangles'] for f in range(8)]
        need(all(n > 0 for n in hero), 'invalid hero triangle count')
        reductions = [round(100*(b-a)/b, 2) for a,b in zip(tactical,hero)]
        roles[role] = {'metrics': rows, 'triangle_reduction_percent': stats(reductions),
                       'triangle_nonreduced_factions': [f for f in range(8) if tactical[f] >= hero[f]]}
    parts = evidence.get('part_groups')
    if parts is not None:
        for role in ROLES:
            hot = {}
            for lod in (8, 13):
                groups = [parts[f'{role}:{f}:{lod}'] for f in range(8)]
                names = set().union(*(set(g) for g in groups))
                rows = []
                for name in names:
                    triangles = [g.get(name, {}).get('triangles', 0) for g in groups]
                    meshes = [g.get(name, {}).get('mesh_count', 0) for g in groups]
                    rows.append({'part': name, 'triangles': stats(triangles), 'mesh_count': stats(meshes),
                                 'factions_present': [f for f in range(8) if meshes[f] > 0]})
                rows.sort(key=lambda row: (-row['triangles']['max'], row['part']))
                hot[f'lod{lod}'] = rows[:20]
            roles[role]['largest_visible_part_groups'] = hot
    order = sorted(ROLES, key=lambda r: (-roles[r]['metrics']['visible_triangles']['lod8']['max'], r))
    return {'schema': 1, 'profile': evidence.get('profile', 'legacy'),
            'source_commit': evidence.get('source_commit'),
            'metrics_sha256': evidence['metrics_sha256'],
            'image_set_sha256': sha(json.dumps({name: row['sha256'] for name, row in evidence['images'].items()},
                                              sort_keys=True, separators=(',', ':')).encode('utf-8')),
            'configurations': len(models), 'fields': list(FIELDS), 'roles': roles,
            'part_breakdown_available': parts is not None,
            'core_lod8_triangle_cost_order': [role for role in order if role in CORE_ROLES],
            'archived_lod8_triangle_cost_order': [role for role in order if role not in CORE_ROLES],
            'measurement_scope': 'visible rest-pose MeshInstance3D resources; not FPS, draw calls or GPU memory',
            'budget_status': 'unrated: no approved device budget supplied'}


def compare(before, after, allow_medic_hero_resources=False):
    need(before.get("profile", "legacy") == after.get("profile", "legacy"), "different evidence profiles")
    missing = sorted(set(before['images']) - set(after['images']))
    need(not missing, f'missing baseline images: {missing}')
    changed_dimensions = sorted(name for name in before['images']
                                if before['images'][name]['size'] != after['images'][name]['size'])
    need(not changed_dimensions, f'changed capture dimensions: {changed_dimensions}')
    changes = []
    for key in sorted(EXPECTED):
        for field in FIELDS:
            old, new = before['models'][key][field], after['models'][key][field]
            if old != new:
                changes.append({'configuration': key, 'field': field, 'before': old, 'after': new})
    forbidden = [item for item in changes if not (allow_medic_hero_resources and
                 item['configuration'].startswith('infantry_medic:') and
                 item['configuration'].endswith(':13'))]
    need(not forbidden, f'unexpected resource drift: {forbidden[:12]}')
    changed_images = sorted(name for name in before['images']
                            if before['images'][name]['sha256'] != after['images'][name]['sha256'])
    return {'configurations': len(EXPECTED), 'resource_fields': len(FIELDS),
            'resource_changes': changes, 'baseline_png': len(before['images']),
            'candidate_png': len(after['images']),
            'new_images': sorted(set(after['images']) - set(before['images'])),
            'changed_image_count': len(changed_images),
            'medical_macros_changed': [name for name in MACROS if name in changed_images],
            'baseline_archive_sha256': before['archive_sha256'],
            'candidate_archive_sha256': after['archive_sha256']}


def engineer_lod8_delta(before, after):
    """Require the exact reviewed 480-triangle reduction, not a broad exemption.

    Inputs are validated current-native-v1 receipts from inspect(). This is a
    resource-scope gate, not a replacement for the isolated native raster audit.
    """
    need(before.get('profile') == after.get('profile') == 'current-native-v1',
         'engineer delta requires current native profile')
    targets = {f'infantry_engineer:{f}:8' for f in range(8)}
    parts = {f'{prefix}_{side}': triangles for prefix, triangles in (
        ('V2_OrejeraMoldeada', 168), ('V7_PunteraBotaReforzada', 168),
        ('V7_ProteccionOido', 216), ('V9_CubiertaAuricularPerfil', 216))
        for side in (-1, 1)}
    need(set(before['models']) == set(after['models']) == EXPECTED,
         'incomplete engineer comparison configurations')
    old_groups, new_groups = before.get('part_groups'), after.get('part_groups')
    need(isinstance(old_groups, dict) and isinstance(new_groups, dict) and
         set(old_groups) == set(new_groups) == EXPECTED, 'missing complete component receipts')
    need(set(before['images']) == set(after['images']) and len(before['images']) == 199,
         'different engineer comparison capture set')
    need(all(before['images'][name]['size'] == after['images'][name]['size']
             for name in before['images']), 'changed capture dimensions')
    changed = []
    group_changes = []
    for key in sorted(EXPECTED):
        a, b = before['models'][key], after['models'][key]
        for field in FIELDS:
            if key in targets and field == 'visible_triangles':
                need((a[field], b[field]) == (33548, 33068), f'wrong engineer reduction: {key}')
                changed.append({'configuration': key, 'field': field, 'before': a[field], 'after': b[field]})
            else:
                need(a[field] == b[field], f'unexpected resource drift: {key}/{field}')
        old, new = old_groups[key], new_groups[key]
        need(set(old) == set(new), f'component names changed: {key}')
        if key in targets:
            need(set(parts) <= set(old), f'missing reviewed components: {key}')
        for label in sorted(old):
            if key in targets and label in parts:
                need(old[label] == {'mesh_count': 1, 'triangles': 252} and
                     new[label] == {'mesh_count': 1, 'triangles': parts[label]},
                     f'wrong reviewed component: {key}/{label}')
                group_changes.append({'configuration': key, 'part': label,
                                      'before': 252, 'after': parts[label]})
            else:
                need(old[label] == new[label], f'unexpected component drift: {key}/{label}')
    need(len(changed) == 8 and len(group_changes) == 64, 'incomplete reviewed changes')
    return {'profile': 'current-native-v1', 'baseline_source_commit': before['source_commit'],
            'candidate_source_commit': after['source_commit'],
            'baseline_metrics_sha256': before['metrics_sha256'],
            'candidate_metrics_sha256': after['metrics_sha256'],
            'configurations': len(EXPECTED), 'unchanged_metrics': len(EXPECTED)*len(FIELDS)-len(changed),
            'compared_component_groups': sum(len(rows) for rows in old_groups.values()),
            'resource_changes': changed, 'component_changes': group_changes,
            'saved_triangles_per_model': 480, 'capture_count': len(before['images']),
            'changed_image_hashes': sum(before['images'][name]['sha256'] != after['images'][name]['sha256']
                                        for name in before['images']),
            'measurement_scope': 'resource isolation only; native raster and device performance are separate gates'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--profile', choices=("legacy", "current-native-v1"), default="legacy",
                        help="explicit archive contract; the default legacy gate is unchanged")
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument('--engineer-lod8-accessories', action='store_true',
                       help='require exact reviewed 480-triangle LOD8 reduction and component isolation')
    modes.add_argument('--allow-medic-hero-resources', action='store_true',
                        help='allow disclosed changes only to medic LOD13 resource counts')
    parser.add_argument('--max-other-changed-pixels', type=int, default=None,
                        help='optional per-image limit outside named medic/family captures; default reports only')
    args = parser.parse_args()
    if args.max_other_changed_pixels is not None and args.max_other_changed_pixels < 0:
        parser.error('--max-other-changed-pixels must be nonnegative')
    before, after = inspect(args.baseline, args.profile), inspect(args.candidate, args.profile)
    if args.engineer_lod8_accessories:
        if args.max_other_changed_pixels is not None:
            parser.error('--max-other-changed-pixels is a separate medical-scope check')
        print(json.dumps(engineer_lod8_delta(before, after), indent=2, sort_keys=True))
        return
    report = compare(before, after, args.allow_medic_hero_resources)
    report['visual_scope'] = visual_scope(args.baseline, args.candidate, before, after,
                                          args.max_other_changed_pixels)
    print(json.dumps(report, indent=2, sort_keys=True))


if __name__ == '__main__':
    main()
