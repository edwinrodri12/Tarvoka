#!/usr/bin/env python3
"""Read-only auditor for native TARVOKA M02 CI artifacts (Python 3.10+, Pillow).

Verify the exact archived evidence, independently recompute raster checks, and
reject missing, inconsistent, or tampered files. Not a Godot execution, a
commercial art signoff, or a WebGL/Android release approval.
"""
import argparse
import hashlib
import io
import itertools
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

BUDGETS = {
    '1.2.1': {6: (14, 424), 8: (24, 1200), 13: (53, 1916)},
    '1.2.2': {6: (14, 424), 8: (24, 1200), 13: (53, 1916)},
    '1.3.0': {6: (14, 424), 8: (24, 1200), 13: (72, 3960)},
    '1.3.1': {6: (14, 424), 8: (24, 1200), 13: (72, 3960)},
    '1.4.0': {6: (14, 424), 8: (24, 1200), 13: (86, 4400)},
    '1.4.1': {6: (14, 424), 8: (24, 1200), 13: (86, 4400)},
    '1.4.2': {6: (14, 424), 8: (24, 1200), 13: (93, 4648)},
    '1.4.4': {6: (14, 424), 8: (24, 1200), 13: (93, 4648)},
    '1.4.3': {6: (14, 424), 8: (24, 1200), 13: (86, 4400)},
    '1.4.5': {6: (14, 424), 8: (24, 1200), 13: (93, 4648)},
    '1.4.6': {6: (14, 424), 8: (24, 1200), 13: (105, 5416)},
}
LOGS = {'import.log': 'Godot Engine v4.3.', 'native.log': 'PASS M02 NATIVE V1:',
        'studio.log': 'PASS M02 SHARED STUDIO:', 'tactical.log': 'PASS M02 TACTICAL:'}
BASE_FRAMES = ({f'faction_{i}.png' for i in range(-1, 8)} |
               {f'view_{i}.png' for i in range(6)} |
               {f'damage_{i}.png' for i in range(1, 5)} |
               {'action_move.png', 'action_attack.png', 'action_impact.png', 'sinking.png'})
REVERSE = {'reverse_damage_2.png', 'reverse_damage_3.png'}
MACROS = {'macro_bow.png', 'macro_bridge.png', 'macro_port.png', 'macro_starboard.png'}

class EvidenceError(ValueError):
    pass

def require(ok, message):
    if not ok:
        raise EvidenceError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def unique_json(data):
    def pairs(items):
        out = {}
        for key, value in items:
            require(key not in out, f'duplicate JSON key: {key}')
            out[key] = value
        return out
    return json.loads(data, object_pairs_hook=pairs)

def change_mask(a, b):
    r, g, blue = ImageChops.difference(a, b).split()
    return ImageChops.lighter(ImageChops.lighter(r, g), blue).point([0]*12+[255]*244)

def verify_distinct(images, names, label, minimum=35):
    """Reject re-encoded duplicates and nominally different, near-identical images."""
    require(len({sha(images[n].tobytes()) for n in names}) == len(names), f'duplicate {label} raster')
    lowest = None
    for a, b in itertools.combinations(sorted(names), 2):
        count = change_mask(images[a], images[b]).histogram()[255]
        require(count >= minimum, f'near-duplicate {label} raster: {a}, {b} ({count} changed pixels)')
        if lowest is None or count < lowest['changed_pixels']:
            lowest = {'frames': [a,b], 'changed_pixels': count}
    return lowest

def diff(a, b):
    """Match the native workflow threshold; separately count newly warm changes."""
    mask = change_mask(a, b)
    changed = mask.histogram()[255]
    rr, gg, bb = b.split()
    warm = sum(1 for flag, r, g, blue in zip(mask.tobytes(), rr.tobytes(), gg.tobytes(), bb.tobytes())
               if flag and r > 130 and r > g+20 and g > blue+10)
    return {'changed_pixels': changed, 'warm_changed_pixels': warm,
            'bbox': list(mask.getbbox()) if changed else None}

def audit(blob, revision, source, archive_sha=None, historical=False):
    require(revision in BUDGETS, 'unsupported revision')
    require(re.fullmatch(r'[a-f0-9]{40}', source), 'invalid expected source SHA')
    require(len(blob) <= 64*1024*1024, 'archive too large')
    archive_digest = sha(blob)
    if archive_sha is not None:
        require(re.fullmatch(r'[a-f0-9]{64}', archive_sha), 'invalid expected archive SHA')
        require(archive_digest == archive_sha, 'archive SHA256 mismatch')
    frames = BASE_FRAMES | (REVERSE if revision != '1.2.1' else set()) | (MACROS if revision in ('1.3.0', '1.3.1', '1.4.0', '1.4.1', '1.4.2', '1.4.3', '1.4.4', '1.4.5', '1.4.6') else set())
    expected = frames | set(LOGS) | {'receipt.json', 'frames.json'} | ({'damage-pixels.json'} if revision != '1.2.1' else set())
    with zipfile.ZipFile(io.BytesIO(blob)) as z:
        entries = z.infolist()
        names = [x.filename for x in entries]
        require(len(names) == len(set(names)), 'duplicate archive entry')
        require(set(names) == expected, f'archive inventory mismatch: missing={sorted(expected-set(names))}, extra={sorted(set(names)-expected)}')
        require(all(not x.is_dir() and x.file_size <= 8*1024*1024 for x in entries), 'invalid entry size/type')
        require(sum(x.file_size for x in entries) <= 64*1024*1024, 'expanded archive too large')
        require(z.testzip() is None, 'archive CRC mismatch')
        receipt = unique_json(z.read('receipt.json'))
        require(receipt.get('revision') == revision and receipt.get('source_commit') == source, 'receipt source/revision mismatch')
        require(type(receipt.get('failures')) is int and receipt['failures'] == 0, 'native failures')
        variants = receipt.get('variants')
        require(isinstance(variants, list) and len(variants) == 27, 'expected exactly 27 variants')
        seen = set()
        for v in variants:
            require(all(type(v.get(k)) is int for k in ('lod', 'faction', 'meshes', 'triangles')), 'invalid variant fields')
            key = (v['lod'], v['faction'])
            require(key not in seen and key[0] in BUDGETS[revision] and -1 <= key[1] <= 7, 'duplicate or unexpected variant')
            seen.add(key)
            require((v['meshes'], v['triangles']) == BUDGETS[revision][key[0]], f'budget drift: {key}')
        for name, marker in LOGS.items():
            log = z.read(name).decode('utf-8')
            require(any(line.startswith(marker) for line in log.splitlines()), f'missing native PASS marker: {name}')
            require(not re.search(r'(?m)^\s*(?:SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|Import failed)', log), f'engine error: {name}')
        manifest = unique_json(z.read('frames.json'))
        require(set(manifest) == frames, 'frame manifest inventory mismatch')
        images = {}
        for name in sorted(frames):
            raw = z.read(name)
            require(sha(raw) == manifest[name], f'frame hash mismatch: {name}')
            with Image.open(io.BytesIO(raw)) as im:
                require(im.format == 'PNG' and im.size == (960, 720), f'invalid native frame: {name}')
                require(im.convert('RGBA').getchannel('A').getextrema() == (255,255), f'nonopaque native frame: {name}')
                rgb = im.convert('RGB')
                require(len(rgb.resize((160,120)).quantize(colors=64).getcolors()) >= 8, f'blank/flat frame: {name}')
                images[name] = rgb
        damage_pairs = {'D1': ('faction_0.png', 'damage_1.png'), 'D2': ('damage_1.png', 'damage_2.png'),
                        'D3': ('damage_2.png', 'damage_3.png')}
        if REVERSE <= frames:
            damage_pairs['D3_reverse'] = ('reverse_damage_2.png', 'reverse_damage_3.png')
        damage = {key: diff(images[a], images[b]) for key, (a,b) in damage_pairs.items()}
        if revision != '1.2.1':
            recorded = unique_json(z.read('damage-pixels.json'))
            require(set(recorded) == set(damage), 'damage receipt inventory mismatch')
            for key, actual in damage.items():
                require(recorded[key] == {k:v for k,v in actual.items() if k != 'bbox'}, f'damage receipt inconsistent: {key}')
        blockers = []
        for key, actual in damage.items():
            if actual['changed_pixels'] < 35 or (key.startswith('D3') and actual['warm_changed_pixels'] < 20):
                blockers.append(f'visually indistinct damage: {key}')
        if 'D3_reverse' not in damage:
            blockers.append('missing reverse damage evidence')
        actions = {key: diff(images[a], images[b]) for key,(a,b) in {
            'move': ('faction_0.png','action_move.png'), 'attack': ('faction_0.png','action_attack.png'),
            'impact': ('damage_2.png','action_impact.png'), 'sink': ('damage_4.png','sinking.png'),
            'destroyed': ('damage_3.png','damage_4.png')}.items()}
        for key, actual in actions.items():
            if actual['changed_pixels'] < 35:
                blockers.append(f'visually indistinct action: {key}')
        # File hashes prove integrity, not visual uniqueness: encoding and metadata
        # can differ with identical pixels. Test actual decoded RGB evidence.
        separation = {
            'factions': verify_distinct(images, [f'faction_{i}.png' for i in range(-1,8)], 'faction'),
            'views': verify_distinct(images, [f'view_{i}.png' for i in range(6)], 'inspection'),
        }
        if MACROS <= frames:
            separation['macros'] = verify_distinct(images, sorted(MACROS), 'macro')
        report = {'revision': revision, 'source_commit': source, 'archive_sha256': archive_digest,
                  'archive_identity_pinned': archive_sha is not None, 'frames': len(frames), 'variants': len(seen),
                  'budgets': BUDGETS[revision], 'damage': damage, 'actions': actions, 'raster_separation': separation,
                  'evidence_integrity': 'pass', 'native_raster_gate': 'fail' if blockers else 'pass',
                  'raster_blockers': blockers, 'release_approved': False}
        if blockers and not historical:
            raise EvidenceError('; '.join(blockers))
        return report

def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--revision', required=True, choices=BUDGETS)
    p.add_argument('--source', required=True)
    p.add_argument('--archive-sha256')
    p.add_argument('--historical', action='store_true', help='Report raster blockers without failing (not release approval)')
    p.add_argument('--output', type=Path)
    a = p.parse_args()
    try:
        require(a.archive.stat().st_size <= 64*1024*1024, 'archive too large')
        result = audit(a.archive.read_bytes(), a.revision, a.source, a.archive_sha256, a.historical)
        output = json.dumps(result, indent=2)+'\n'
        if a.output:
            a.output.write_text(output, encoding='utf-8')
        print(output, end='')
        return 0
    except (EvidenceError, OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile) as e:
        print(f'M02 evidence rejected: {e}', file=sys.stderr)
        return 1

if __name__ == '__main__':
    sys.exit(main())
