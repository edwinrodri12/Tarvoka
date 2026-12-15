#!/usr/bin/env python3
"""Verify all 14 native suites and decoded frames; never grant art approval."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from PIL import Image

ORIGINAL = (
    'test_a03_loitering_art_v1', 'test_a03_inspection_playback_v1',
    'test_a03_factory_v13', 'test_a03_shared_studio_tactical',
    'test_a03_confirmed_actions', 'test_a04_shared_studio_tactical',
    'test_a04_confirmed_actions',
)
CROSS = (
    'test_a06_a08_shared_staging', 'test_a06_live_map',
    'test_a06_m08_mixed_board', 'test_m04_studio_v1',
    'test_m04_live_map_v1', 'test_m04_m08_mixed_live', 'test_m08_live_map_v1',
)
MARKERS = (
    'PASS A03 NATIVE ART: 27 variants, 22 structure meshes, 28 real GL frames',
    'PASS A03 INSPECTION PLAYBACK:', 'PASS A03 FACTORY:',
    'PASS A03 SHARED STUDIO AND TACTICAL:', 'PASS A03 CONFIRMED PUBLIC ACTIONS AND LIVE MAP',
    'PASS A04 SHARED STUDIO AND TACTICAL FACTORY', 'PASS A04 CONFIRMED PUBLIC ACTIONS AND LIVE MAP',
    'PASS A06/A08/A04 SHARED STAGING 20 live selector transitions',
    'PASS A06 LIVE MAP:', 'PASS A06/M08 MIXED BOARD:', 'PASS M04 studio:',
    'PASS M04 live map:', 'PASS M04/M08 mixed live combat:', 'PASS M08 live map:',
)
ERRORS = re.compile(r'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|Import failed|FAIL M0[48]|FAIL A06', re.I)
ANGLES = 'front rear left right top bottom three_quarter'.split()
FACTIONS = ['faction_'+str(i) for i in range(8)]
POSES = 'move_d0 impact_d1 idle_d0 idle_d1 idle_d2 idle_d3 destroy_d4 destroy_early destroy_late'.split()
FRAMES = set(ANGLES + FACTIONS + POSES + ['faction_restored', 'lod_6', 'lod_8', 'lod_13'])
INVENTORY = {'6': {'triangles': 512, 'parts': 6}, '8': {'triangles': 640, 'parts': 6}, '13': {'triangles': 2016, 'parts': 10}}
FLAGS = ('artistic_approval', 'android_runtime_tested', 'publication_verified')


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def safe_file(root, name):
    path = root / name
    require(path.resolve().is_relative_to(root) and path.is_file() and not path.is_symlink(), 'Invalid file: '+str(name))
    return path


def source_files(root):
    return {str(p.relative_to(root)) for p in (
        *root.glob('scripts/ui/A03*.gd'), *root.glob('tests/test_a03*.gd'),
        *root.glob('tools/test_a03*.cjs'), root / 'tools/run_isolated_godot_qa.py',
        *(root / 'scripts/ui' / name for name in ('UnitModels3D.gd', 'BastionStudioAdapter.gd', 'BattleTerrain3D.gd', 'Battle3DMapView.gd')),
        *(root / 'tests' / (name+'.gd') for name in ORIGINAL))}


def marker_matches(index, line):
    marker = MARKERS[index]
    if index in (0, 4, 5, 6, 7):
        return line == marker
    if index in (1, 2, 3):
        return re.fullmatch(re.escape(marker)+r' [1-9][0-9]* checks', line) is not None
    return line.startswith(marker) and bool(line[len(marker):].strip())


def verify(root, commit):
    root = Path(root).resolve()
    require(isinstance(commit, str) and re.fullmatch(r'[0-9a-f]{40}', commit), 'Invalid commit')
    def git(*args):
        return subprocess.check_output(['git', '-C', str(root), *args], text=True).strip()
    require(git('rev-parse', 'HEAD') == commit, 'Wrong checkout')
    require(not git('status', '--porcelain', '--untracked-files=no'), 'Dirty tracked checkout')
    out = root / 'build/qa/a03-complete'
    frames = root / 'build/qa/a03-v1'
    def read_json(path):
        return json.loads(safe_file(root, path.relative_to(root)).read_text())
    primary, audit, native = (read_json(p) for p in (out/'receipt.json', frames/'audit.json', frames/'receipt.json'))
    require(primary.get('source_commit') == audit.get('source_commit') == native.get('source_commit') == commit, 'Mixed source evidence')
    require(primary.get('status') == 'v16_review_native_pass' and primary.get('suites') == list(ORIGINAL) and primary.get('art_frames') == 28, 'Invalid primary receipt')
    require(audit.get('status') == 'native_evidence_pass' and native.get('failures') == 0 and native.get('revision') == '1.6.0' and native.get('variants') == 27 and native.get('inventory') == INVENTORY, 'Invalid native audit')
    for flag in FLAGS:
        require(primary.get(flag) is False, 'Missing or unverified primary approval: '+flag)
    for doc in (audit, native):
        require(doc.get('artistic_approval') is False, 'Unverified art approval')
        for flag in FLAGS[1:]:
            require(doc.get(flag, False) is False, 'Unverified external approval')
    expected_sources = source_files(root)
    require(set(primary['source_sha256']) == expected_sources, 'Source inventory mismatch')
    require(set(audit['rgba_sha256']) == set(native['frames']) == FRAMES, 'Incorrect capture inventory')
    require({p.stem for p in frames.glob('*.png')} == FRAMES, 'Incorrect files')
    hashes, pixels = {}, {}
    for tag in sorted(FRAMES):
        path = safe_file(root, (frames/(tag+'.png')).relative_to(root))
        meta = native['frames'][tag]
        hashes[str(path.relative_to(root))] = sha(path)
        require(hashes[str(path.relative_to(root))] == meta['png_sha256'], 'Capture changed: '+tag)
        with Image.open(path) as raw:
            require(raw.format == 'PNG' and raw.size == (960, 720) == (meta['width'], meta['height']), 'Invalid capture dimensions or format: '+tag)
            image = raw.convert('RGBA')
            require(image.getcolors(32) is None, 'Low-color frame: '+tag)
            pixels[tag] = hashlib.sha256(image.tobytes()).hexdigest()
        require(pixels[tag] == audit['rgba_sha256'][tag], 'Decoded capture mismatch: '+tag)
    require(pixels['faction_0'] == pixels['faction_restored'] == pixels['idle_d0'], 'Restoration mismatch')
    require(len({pixels[t] for t in FACTIONS}) == 8, 'Duplicate factions')
    require(len({pixels[t] for t in ANGLES}) >= 5, 'Duplicate angles')
    require(len({pixels[t] for t in POSES}) == 9, 'Duplicate poses')
    require((out/'concurrent-source.txt').read_text().strip() == commit, 'Wrong concurrent revision')
    for filename, names in (('outcomes.tsv', ORIGINAL), ('concurrent-outcomes.tsv', CROSS)):
        path = safe_file(root, (out/filename).relative_to(root))
        require(path.read_text().splitlines() == [name+'\t0' for name in names], 'Suite failure or missing outcome: '+filename)
    for index, name in enumerate(ORIGINAL+CROSS):
        log = safe_file(root, (out/(name+'.log')).relative_to(root))
        contents = log.read_text()
        require(any(marker_matches(index, line) for line in contents.splitlines()) and not ERRORS.search(contents), 'Missing pass or runtime error: '+name)
        hashes[str(log.relative_to(root))] = sha(log)
        test = safe_file(root, 'tests/'+name+'.gd')
        hashes[str(test.relative_to(root))] = sha(test)
    for name, expected in primary['source_sha256'].items():
        path = safe_file(root, name)
        require(sha(path) == expected, 'Source mismatch: '+name)
        hashes[name] = expected
    for path in (out/'receipt.json', out/'outcomes.tsv', out/'concurrent-outcomes.tsv', out/'concurrent-source.txt', frames/'receipt.json', frames/'audit.json'):
        hashes[str(path.relative_to(root))] = sha(safe_file(root, path.relative_to(root)))
    return {'source_commit': commit, 'status': 'fourteen_native_suites_verified', 'suites': list(ORIGINAL+CROSS), 'art_frames': 28, 'sha256': hashes, **dict.fromkeys(FLAGS, False)}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path('.'))
    parser.add_argument('--commit', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    args.output.unlink(missing_ok=True)
    result = verify(args.root, args.commit)
    args.output.write_text(json.dumps(result, indent=2)+'\n')
    print('PASS A03 FULL NATIVE EVIDENCE: fourteen suites and 28 captures; not artistic approval')
