"""Offline native infantry evidence comparison; requires Pillow, not Godot.

Validates archive integrity, image decode/content and stable resource receipts.
Does not certify artistic approval, provenance of supplied ZIPs, or device FPS.
"""
import argparse
import hashlib
import io
import json
import warnings
import zipfile
from pathlib import Path, PurePosixPath

from PIL import Image, ImageStat

METRICS = 'infantry-v2/family-performance.json'
FIELDS = ('visible_triangles', 'visible_meshes', 'visible_surfaces',
          'active_material_resources', 'active_albedo_normal_textures',
          'decoded_texture_bytes')
ROLES = ('infantry_antitank', 'infantry_commando', 'infantry_defense',
         'infantry_engineer', 'infantry_logistic', 'infantry_medic',
         'infantry_sniper', 'infantry_urban', 'line', 'scout')
EXPECTED = {f'{role}:{faction}:{lod}' for role in ROLES
            for faction in range(8) for lod in (8, 13)}
MACROS = ('infantry-v2/v66_medic_hip_pouch.png',
          'infantry-v2/v76_medic_protected_case.png',
          'infantry-v2/v78_medic_shoulder_rear_macro_-1.png',
          'infantry-v2/v78_medic_shoulder_rear_macro_1.png')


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


def inspect(path):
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
        need(METRICS in names and all(name in names for name in MACROS),
             'missing family metrics or required medical macro')
        raw = archive.read(METRICS)
        models = receipt(raw)
        images = {}
        for item in entries:
            if item.is_dir():
                continue
            data = archive.read(item)  # verifies ZIP CRC even for non-PNG evidence
            if item.filename.endswith('.png'):
                images[item.filename] = image_evidence(data, item.filename)
        need(len(images) >= 465 and sum(n.startswith('infantry-v2/') for n in images) >= 300,
             'missing expected native family image coverage')
    return {'archive_sha256': file_sha(path), 'metrics_sha256': sha(raw),
            'models': models, 'images': images}


def compare(before, after, allow_medic_hero_resources=False):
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('baseline', type=Path)
    parser.add_argument('candidate', type=Path)
    parser.add_argument('--allow-medic-hero-resources', action='store_true',
                        help='allow disclosed changes only to medic LOD13 resource counts')
    args = parser.parse_args()
    print(json.dumps(compare(inspect(args.baseline), inspect(args.candidate),
                             args.allow_medic_hero_resources), indent=2, sort_keys=True))


if __name__ == '__main__':
    main()
