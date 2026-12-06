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


def verify_multi_index(receipt, rows, allow_shared=False):
    """Check measured unique resource lifetime and arithmetic, not device RAM."""
    multi = receipt['multi_index']
    need(type(multi) is dict, 'invalid simultaneous index evidence')

    def integer(key, lower=0):
        value = multi.get(key)
        need(type(value) is int and value >= lower, f'invalid simultaneous {key}')
        return value

    def payload(key, positive=False):
        value = multi.get(key)
        need(type(value) is dict and set(value) == {'count', 'encoded_bytes'},
             f'invalid simultaneous {key}')
        count, size = value['count'], value['encoded_bytes']
        need(type(count) is int and type(size) is int and count >= 0 and size >= 0 and
             (count == 0) == (size == 0) and (not positive or count > 0),
             f'invalid simultaneous {key} payload')
        return count, size

    factions = multi.get('factions')
    need(type(factions) is list and len(factions) == 8 and
         all(type(f) is int for f in factions) and set(factions) == set(range(8)) and
         integer('units') == 8, 'wrong simultaneous faction coverage')
    before_sum = sum(r['before_bytes'] for r in rows)
    after_sum = sum(r['after_bytes'] for r in rows)
    resources = sum(r['unique_resources'] for r in rows)
    need(integer('individual_before', 1) == before_sum and
         integer('individual_after', 1) == after_sum,
         'simultaneous per-model totals differ from measured faction selection')
    n0, baseline = payload('baseline_unique', True)
    no, original = payload('original_live')
    ni, indexed = payload('indexed_live', True)
    n1, after_one = payload('indexed_after_one_free')
    nf, after_all = payload('indexed_after_all_free')
    nor, original_after = payload('original_after_all_free')
    need(0 < n0 <= resources and 0 < baseline <= before_sum and
         0 < ni <= resources and 0 < indexed <= after_sum and
         0 <= no <= n0 and 0 <= original <= baseline,
         'simultaneous deduplication or retention exceeds selection')
    total = original + indexed
    delta = multi.get('selected_encoded_byte_delta')
    need(integer('selected_live_encoded_bytes', 1) == total and
         type(delta) is int and delta == total-baseline < 0,
         'no verified simultaneous net buffer reduction')
    need(integer('damage_isolation_checks') == 4, 'incomplete simultaneous damage isolation')
    release_ok = (0 < n1 <= ni and 0 < after_one <= indexed) if allow_shared else (0 < n1 < ni and 0 < after_one < indexed)
    need(release_ok and nf == after_all == 0 and
         nor <= no and original_after <= original,
         'simultaneous release or surviving resource accounting failed')
    integer('prepare_us')
    integer('install_us')
    return {'units': 8, 'baseline_unique_encoded_bytes': baseline,
            'selected_live_encoded_bytes': total,
            'saved_live_selected_encoded_bytes': baseline-total,
            'damage_isolation_checks': 4, 'indexed_after_all_free': 0,
            'host_prepare_us': multi['prepare_us'], 'host_install_us': multi['install_us'],
            'scope': 'native receipt arithmetic and lifetime; not Android RAM or FPS'}


def verify_shared_index(receipt, rows):
    """Check exact-sharing receipt against the paired unshared native run."""
    unshared = receipt['multi_index']
    shared = receipt['multi_shared_index']
    baseline = verify_multi_index(receipt, rows)
    result = verify_multi_index({'multi_index': shared}, rows, allow_shared=True)
    need(shared['baseline_unique'] == unshared['baseline_unique'] and
         shared['original_live'] == unshared['original_live'] and
         shared['individual_before'] == unshared['individual_before'] and
         shared['individual_after'] == unshared['individual_after'],
         'shared run differs from paired baseline selection')
    need(shared['indexed_live']['count'] < unshared['indexed_live']['count'] and
         shared['indexed_live']['encoded_bytes'] < unshared['indexed_live']['encoded_bytes'] and
         result['selected_live_encoded_bytes'] < baseline['selected_live_encoded_bytes'],
         'shared indexing does not improve net selected resources')
    session = shared['session']
    need(type(session) is dict and set(session) == {'hits', 'misses', 'entries', 'scratch_bytes'} and
         all(type(v) is int and v > 0 for v in session.values()), 'invalid shared session evidence')
    accepted = sum(r['unique_resources'] for r in rows)
    need(session['hits'] == accepted-shared['indexed_live']['count'] and
         session['hits']+session['misses'] >= accepted and
         session['entries'] <= min(512, session['misses'], shared['indexed_live']['count']) and
         session['scratch_bytes'] <= 8*1024*1024, 'wrong shared resource accounting or scratch bound')
    pixels = receipt['shared_pixels']
    need(type(pixels) is dict and pixels.get('factions') == [0, 5] and
         all(type(f) is int for f in pixels['factions']) and
         type(pixels.get('exact_pixel_comparisons')) is int and pixels['exact_pixel_comparisons'] == 4 and
         type(pixels.get('shared_resource_count')) is int and
         0 < pixels['shared_resource_count'] <= shared['indexed_live']['count'],
         'missing actual two-faction shared-resource pixel proof')
    return {**result, 'session': session, 'native_reported_shared_pixel_comparisons': 4,
            'shared_resource_count': pixels['shared_resource_count'],
            'additional_saved_encoded_bytes': baseline['selected_live_encoded_bytes']-result['selected_live_encoded_bytes'],
            'paired_unshared_prepare_us': baseline['host_prepare_us'],
            'scope': 'native reported shared comparisons and buffer lifetime; shared PNG pairs not yet archived'}


def shared_png_names():
    return {f'history/shared_f{f}_{mode}_{kind}.png'
            for f in (0, 5) for mode in ('rest', 'damaged_move')
            for kind in ('baseline', 'candidate')}


def verify_shared_rasters(z):
    rows = []
    for f in (0, 5):
        for mode in ('rest', 'damaged_move'):
            images, hashes = [], {}
            for kind in ('baseline', 'candidate'):
                name = f'history/shared_f{f}_{mode}_{kind}.png'
                payload = z.read(name)
                with Image.open(io.BytesIO(payload)) as raw:
                    need(raw.format == 'PNG' and raw.size == (840, 700) and
                         raw.mode in ('RGB', 'RGBA'), 'invalid shared raster: ' + name)
                    img = raw.convert('RGBA')
                need(img.getchannel('A').getextrema() == (255, 255) and
                     any(lo != hi for lo, hi in img.convert('RGB').getextrema()),
                     'transparent or blank shared raster: ' + name)
                images.append(img.tobytes())
                hashes[kind] = sha(payload)
            need(images[0] == images[1], f'shared raster drift: faction {f} {mode}')
            rows.append({'faction': f, 'mode': mode, 'rgba_sha256': sha(images[0]),
                         'png_sha256': hashes, 'exact_comparisons': 1})
    return {'png_count': 8, 'exact_comparisons': 4, 'states': rows}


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
          require_alias_retention=False, require_multi_index=False, require_shared_index=False,
          require_shared_rasters=False):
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
        pixel_receipt = receipt.get('shared_pixels', {})
        need(type(pixel_receipt) is dict, 'invalid shared pixel receipt')
        has_shared_rasters = 'archived_pairs' in pixel_receipt
        if has_shared_rasters:
            need(type(pixel_receipt['archived_pairs']) is int and pixel_receipt['archived_pairs'] == 4,
                 'wrong shared raster pair count')
            expected_png |= shared_png_names()
        need(not require_shared_rasters or has_shared_rasters, 'missing archived shared raster proof')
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
        need(not require_multi_index or 'multi_index' in receipt, 'missing simultaneous index evidence')
        multi = verify_multi_index(receipt, results) if 'multi_index' in receipt else None
        has_shared = 'multi_shared_index' in receipt
        need(has_shared == ('shared_pixels' in receipt), 'partial shared index evidence')
        need(not require_shared_index or has_shared, 'missing shared index evidence')
        shared = verify_shared_index(receipt, results) if has_shared else None
        if has_shared_rasters:
            need(shared is not None, 'shared raster receipt without resource proof')
            shared['independent_shared_rasters'] = verify_shared_rasters(z)
        return {'source_commit': expected_commit, 'source_files_checked': source_root is not None,
                'source_sha256': hashes, 'native_receipt_sha256': sha(raw), 'factions': results,
                'exact_comparisons': 24, 'png_count': len(expected_png), 'retention': retention, 'alias_proof': alias, 'multi_index_proof': multi, 'shared_index_proof': shared,
                'scope': 'selected encoded buffers and exact raster evidence; not device RAM, GPU allocation or FPS'}


def multi_self_test():
    from copy import deepcopy
    rows = [{'before_bytes': 1000, 'after_bytes': 400, 'unique_resources': 10}
            for _ in range(8)]
    sample = {'multi_index': {
        'factions': [0, 5, 1, 6, 2, 7, 3, 4], 'units': 8,
        'baseline_unique': {'count': 50, 'encoded_bytes': 5000},
        'original_live': {'count': 10, 'encoded_bytes': 1000},
        'indexed_live': {'count': 80, 'encoded_bytes': 3200},
        'indexed_after_one_free': {'count': 70, 'encoded_bytes': 2800},
        'indexed_after_all_free': {'count': 0, 'encoded_bytes': 0},
        'original_after_all_free': {'count': 10, 'encoded_bytes': 1000},
        'individual_before': 8000, 'individual_after': 3200,
        'selected_live_encoded_bytes': 4200, 'selected_encoded_byte_delta': -800,
        'damage_isolation_checks': 4, 'prepare_us': 10, 'install_us': 20}}
    need(verify_multi_index(sample, rows)['saved_live_selected_encoded_bytes'] == 800,
         'synthetic valid multi receipt rejected')
    invalid = [
        ('factions', [0, 0, 1, 2, 3, 4, 5, 6]),
        ('units', 8.0), ('damage_isolation_checks', 3),
        ('individual_before', 8001), ('selected_encoded_byte_delta', -799),
        ('selected_live_encoded_bytes', 4199),
        ('baseline_unique', {'count': 81, 'encoded_bytes': 5000}),
        ('indexed_live', {'count': 80, 'encoded_bytes': 3201}),
        ('original_live', {'count': 51, 'encoded_bytes': 1000}),
        ('indexed_after_one_free', {'count': 80, 'encoded_bytes': 3200}),
        ('indexed_after_all_free', {'count': 1, 'encoded_bytes': 10}),
        ('original_after_all_free', {'count': 11, 'encoded_bytes': 1100}),
        ('prepare_us', -1), ('install_us', True)]
    for key, value in invalid:
        bad = deepcopy(sample)
        bad['multi_index'][key] = value
        try:
            verify_multi_index(bad, rows)
        except ValueError:
            continue
        raise AssertionError(f'invalid synthetic multi receipt accepted: {key}')
    print(f'PASS: {1+len(invalid)} synthetic simultaneous index receipt controls')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--expected-commit', required=True)
    parser.add_argument('--source-root', type=Path)
    parser.add_argument('--require-retention', action='store_true')
    parser.add_argument('--require-alias-retention', action='store_true')
    parser.add_argument('--require-multi-index', action='store_true')
    parser.add_argument('--require-shared-index', action='store_true')
    parser.add_argument('--require-shared-rasters', action='store_true')
    args = parser.parse_args()
    print(json.dumps(audit(args.archive, args.expected_commit, args.source_root, args.require_retention, args.require_alias_retention, args.require_multi_index, args.require_shared_index, args.require_shared_rasters), indent=2, sort_keys=True))
