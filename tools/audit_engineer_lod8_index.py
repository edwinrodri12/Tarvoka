"""Replay the native Engineer LOD8 index evidence independently of Godot."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path

from PIL import Image

VERSIONS = ('before', 'baseline_repeat', 'after', 'baseline_restored')
SOURCE_FILES = {
    'scripts/ui/InfantryEngineerLod8IndexReview.gd',
    'tests/test_engineer_lod8_index_review.gd',
    'scripts/ui/UnitModels3D.gd',
    'scripts/ui/InfantryEngineerOuterArmorV17.gd',
    'tests/test_engineer_v17_outer_armor.gd',
}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def unique(pairs):
    out = {}
    for key, value in pairs:
        need(key not in out, f'duplicate JSON key: {key}')
        out[key] = value
    return out


def sha(data):
    return hashlib.sha256(data).hexdigest()


def verify_alias_retention(receipt, baseline, indexed):
    alias = receipt['alias_retention']
    need(alias['baseline_selected_encoded_bytes'] == baseline and
         alias['indexed_resources_live']['encoded_bytes'] == indexed,
         'alias lifetime differs from measured selection')
    original = alias['original_resources_still_live']
    need(original == alias['original_resources_after_model_free'] and
         type(original['count']) is int and original['count'] >= 0 and
         type(original['encoded_bytes']) is int and original['encoded_bytes'] >= 0,
         'unexpected retained original resources')
    need(alias['original_refs_in_model'] == {'count': 0, 'encoded_bytes': 0, 'locations': []},
         'original mesh alias still retained inside model')
    total = original['encoded_bytes'] + indexed
    need(alias['selected_live_encoded_bytes'] == total < baseline and
         alias['selected_encoded_byte_delta'] == total-baseline,
         'alias installation did not reduce live selected buffers')
    need(alias['indexed_resources_after_model_free'] == {'count': 0, 'encoded_bytes': 0},
         'indexed alias leak')
    edits = alias['alias_edits']
    need(all(type(edits[k]) is int and edits[k] > 0
             for k in ('mesh_slots', 'metadata_slots', 'unique_resources')),
         'incomplete alias edit accounting')
    history = receipt['alias_history']
    need(len(history) == 2 and {r['faction'] for r in history} == {0, 5},
         'missing alias history factions')
    states = ['rest', 'historical', 'repair', 'damaged_move', 'destroyed', 'rest']
    for row in history:
        need(row['states'] == states and row['exact_matches'] == len(states) and
             row['repeat_matches'] == len(states) and row['installed'] == edits,
             'alias history or pose mismatch')
        for field in ('repeat_diffs', 'candidate_diffs'):
            need(len(row[field]) == len(states) and all(
                diff == {'rgba_equal': True, 'added': [], 'removed': [], 'changed': []}
                for diff in row[field]), 'alias all-mesh state differs')
    return {'retention': alias, 'native_history_comparisons': sum(r['exact_matches'] for r in history),
            'saved_live_selected_encoded_bytes': baseline-total}


def history_png_names():
    return {f'history/f{f}_{i}_{kind}.png' for f in (0, 5) for i in range(6)
            for kind in ('baseline', 'repeat', 'candidate')}


def verify_history_rasters(z):
    rows = []
    for f in (0, 5):
        for i in range(6):
            images, hashes = [], {}
            for kind in ('baseline', 'repeat', 'candidate'):
                name = f'history/f{f}_{i}_{kind}.png'
                payload = z.read(name)
                with Image.open(io.BytesIO(payload)) as raw:
                    need(raw.format == 'PNG' and raw.size == (840, 700) and
                         raw.mode in ('RGB', 'RGBA'), 'invalid history raster')
                    img = raw.convert('RGBA')
                need(img.getchannel('A').getextrema() == (255, 255) and
                     any(lo != hi for lo, hi in img.convert('RGB').getextrema()),
                     'transparent or blank history raster')
                images.append(img.tobytes())
                hashes[kind] = sha(payload)
            need(images[0] == images[1] == images[2], f'history raster drift: faction {f} state {i}')
            rows.append({'faction': f, 'state_index': i, 'rgba_sha256': sha(images[0]),
                         'png_sha256': hashes, 'exact_comparisons': 2})
    return {'png_count': 36, 'exact_comparisons': 24, 'states': rows}


def audit(archive, expected_commit, source_root=None, require_retention=False,
          require_alias_retention=False):
    need(re.fullmatch(r'[0-9a-f]{40}', expected_commit), 'invalid expected commit')
    with zipfile.ZipFile(archive) as z:
        names = z.namelist()
        need(len(names) == len(set(names)) and z.testzip() is None, 'invalid ZIP members or CRC')
        raw = z.read('native-receipt.json')
        receipt = json.loads(raw, object_pairs_hook=unique)
        need(receipt.get('schema') == 1 and receipt.get('source_commit') == expected_commit, 'wrong native source identity')
        hashes = {}
        for line in z.read('source.sha256').decode('utf-8').splitlines():
            match = re.fullmatch(r'([0-9a-f]{64})  (.+)', line)
            need(match is not None, 'invalid source hash line')
            digest, name = match.groups()
            need(name in SOURCE_FILES and name not in hashes, 'unexpected source hash path')
            hashes[name] = digest
        need(set(hashes) == SOURCE_FILES, 'incomplete source hash set')
        if source_root is not None:
            for name, digest in hashes.items():
                need(sha((Path(source_root)/name).read_bytes()) == digest, f'source hash mismatch: {name}')
        expected_png = {f'{v}_f{f}.png' for v in VERSIONS for f in range(8)}
        if require_alias_retention or 'alias_retention' in receipt:
            expected_png |= history_png_names()
        need({n for n in names if n.endswith('.png')} == expected_png, 'wrong PNG coverage')
        rows = receipt['records']
        need(len(rows) == 8 and {r['faction'] for r in rows} == set(range(8)), 'wrong faction coverage')
        results = []
        for row in sorted(rows, key=lambda r: r['faction']):
            f = row['faction']
            fields = ('faction', 'before_bytes', 'after_bytes', 'before_vertices', 'after_vertices',
                      'unique_resources', 'replaced_instances', 'excluded_shield_instances')
            need(all(type(row[k]) is int and row[k] >= 0 for k in fields), 'invalid native integer fields')
            need(row['before_bytes'] == 20*row['before_vertices'] and
                 row['after_bytes'] == 20*row['after_vertices']+2*row['before_vertices'], 'inconsistent encoded byte accounting')
            need(0 < row['after_bytes'] < row['before_bytes'] and 0 < row['after_vertices'] < row['before_vertices'] and
                 0 < row['unique_resources'] <= row['replaced_instances'] and row['excluded_shield_instances'] > 0,
                 'no verified resource saving or exclusions')
            need(row['reasons'].get('accepted') == row['unique_resources'], 'accepted resource count mismatch')
            diag = row['diagnostic']
            need(all(diag[k] is True for k in ('aa_equal', 'ab_equal', 'restore_equal')) and
                 diag['ray_before'] == diag['ray_after'] and bool(diag['ray_before']), 'native comparison failed')
            images, png_hashes, samples = [], {}, []
            for version in VERSIONS:
                name = f'{version}_f{f}.png'
                payload = z.read(name)
                with Image.open(io.BytesIO(payload)) as raw_image:
                    need(raw_image.format == 'PNG' and raw_image.size == (840, 700) and raw_image.mode in ('RGB', 'RGBA'), 'invalid native PNG')
                    image = raw_image.convert('RGBA')
                need(image.getchannel('A').getextrema() == (255, 255), 'transparent image')
                need(any(lo != hi for lo, hi in image.convert('RGB').getextrema()), 'blank image')
                images.append(image.tobytes())
                png_hashes[name] = sha(payload)
                samples.append(bytes(image.getpixel((545, 325))).hex())
            need(all(image == images[0] for image in images[1:]), f'actual raster difference: faction {f}')
            need(samples == diag['pixel_rgba'], 'diagnostic pixel sample mismatch')
            results.append({**{k: row[k] for k in fields}, 'saved_encoded_bytes': row['before_bytes']-row['after_bytes'],
                            'exact_comparisons': 3, 'rgba_sha256': sha(images[0]), 'png_sha256': png_hashes})
        retention = receipt.get('retention')
        need(not (require_retention or require_alias_retention) or isinstance(retention, dict), 'missing retention receipt')
        if retention is not None:
            before = retention['baseline_selected_encoded_bytes']
            indexed = retention['indexed_resources_live']['encoded_bytes']
            original = retention['original_resources_still_live']['encoded_bytes']
            need(all(type(v) is int and v >= 0 for v in (before, indexed, original)), 'invalid lifetime byte counts')
            need(before == results[0]['before_bytes'] and indexed == results[0]['after_bytes'] and original <= before,
                 'lifetime counts differ from baseline selection')
            need(retention['selected_live_encoded_bytes'] == original+indexed and
                 retention['selected_encoded_byte_delta'] == original+indexed-before, 'wrong retained byte arithmetic')
            need(retention['indexed_resources_after_model_free'] == {'count': 0, 'encoded_bytes': 0}, 'indexed resource leak')
        alias = None
        if require_alias_retention or 'alias_retention' in receipt:
            alias = verify_alias_retention(receipt, results[0]['before_bytes'], results[0]['after_bytes'])
            alias['independent_history_rasters'] = verify_history_rasters(z)
        return {'source_commit': expected_commit, 'source_files_checked': source_root is not None,
                'source_sha256': hashes, 'native_receipt_sha256': sha(raw), 'factions': results,
                'exact_comparisons': 24, 'png_count': len(expected_png), 'retention': retention, 'alias_proof': alias,
                'scope': 'selected encoded buffers and exact raster evidence; not device RAM, GPU allocation or FPS'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--source-root', type=Path)
    parser.add_argument('--require-retention', action='store_true')
    parser.add_argument('--require-alias-retention', action='store_true')
    args = parser.parse_args()
    print(json.dumps(audit(args.archive, args.expected_commit, args.source_root, args.require_retention, args.require_alias_retention), indent=2, sort_keys=True))
