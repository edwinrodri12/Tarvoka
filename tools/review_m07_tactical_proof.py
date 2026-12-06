"""Pair M07 tactical diagnostics with their exact native art proof.

Checks archive/receipt integrity and actual frame encoding, not visual semantics.
Run the native art auditor and review the tactical frames separately.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile, BadZipFile
from review_m01_evidence import _smoke_rgb_samples, need

STAGES = {
    'player': ('M07 LIVE ORDERS:', ('m07-live-move.png', 'm07-live-impact.png', 'm07-live-sinking.png')),
    'ai_attack': ('M07 AI ATTACKS:', ('m07-ai-impact.png', 'm07-ai-sinking.png', 'm07-ai-first-impact.png')),
    'ai_navigation': ('M07 AI NAVIGATION:', ('m07-ai-navigation.png',)),
}
BASE_FRAMES = ('m07-battle-fleet.png',)
# These scenes depict different actions, so reusing the same sampled image
# is not evidence of both. Repeated impact contexts may legitimately match.
DISTINCT_ACTION_GROUPS = (
    ('m07-battle-fleet.png', 'm07-live-move.png', 'm07-live-impact.png', 'm07-live-sinking.png'),
    ('m07-ai-impact.png', 'm07-ai-sinking.png'),
    ('m07-ai-first-impact.png', 'm07-ai-sinking.png'),
    ('m07-ai-navigation.png', 'm07-ai-sinking.png'),
)
BASE_SOURCES = {
    'scripts/ui/M07LandingShipV1.gd', 'scripts/ui/M07StudioControlsV1.gd',
    'scripts/ui/BattleTerrain3D.gd', 'scripts/ui/Battle3DMapView.gd',
    'scripts/ui/Battle3DOrders.gd', 'scripts/ui/TouchBoard.gd',
    'tests/test_m07_landing_ship_v1.gd', 'tools/review_m07_evidence.py',
    'tools/test_review_m07_evidence.py', 'tools/review_m01_evidence.py',
    'scripts/ui/VisualStyle.gd', 'tools/review_m07_cross_proof.py',
    'tools/test_review_m07_cross_proof.py', 'tools/check_m07_studio.cjs',
    '.github/workflows/m07-native-qa.yml',
}
AI_SOURCES = {'scripts/core/BasicAI.gd', 'scripts/core/BattleSession.gd'}
# New receipts cover the direct role, movement, combat and observation inputs.
# Old archives remain readable unless the strict option is explicitly selected.
CORE_SOURCES = {
    'scripts/core/UnitRosterContract.gd',
    'scripts/core/BattleActions.gd',
    'scripts/core/MoveActions.gd',
    'scripts/core/Rules.gd',
    'scripts/core/UnitRoles.gd',
    'scripts/core/ModernArsenal.gd',
    'scripts/core/Domains.gd',
    'scripts/core/AIObservation.gd',
    'scripts/ui/FactionIdentity.gd',
    'scripts/core/Visibility.gd',
    'scripts/ui/CampOrderPlayback3D.gd',
    'tools/review_m07_tactical_proof.py',
    'tools/test_review_m07_tactical_proof.py',
}
HEX40 = r'[0-9a-f]{40}'
HEX64 = r'[0-9a-f]{64}'


def sha(data):
    return hashlib.sha256(data).hexdigest()


def inventory(z):
    entries = z.infolist()
    names = [entry.filename for entry in entries]
    need(len(names) == len(set(names)), 'duplicate archive member')
    need(len(entries) <= 100 and sum(e.file_size for e in entries) <= 64 * 1024**2,
         'oversized evidence archive')
    need(all(e.file_size <= 16 * 1024**2 and not e.is_dir() and
             re.fullmatch(r'[A-Za-z0-9_.-]+', e.filename) for e in entries),
         'invalid evidence archive member')
    need(z.testzip() is None, 'archive CRC mismatch')
    return set(names)


def receipt(data):
    fields, hashes = {}, {}
    for line in data.decode('utf-8').splitlines():
        if not line.strip():
            continue
        identity = re.fullmatch(r'(candidate_head|checkout)=(' + HEX40 + ')', line)
        if identity:
            key, value = identity.groups()
            need(key not in fields, 'duplicate source identity')
            fields[key] = value
            continue
        entry = re.fullmatch('(' + HEX64 + r')  ([A-Za-z0-9_./-]+)', line)
        need(entry is not None, 'invalid source receipt')
        digest, path = entry.groups()
        need(path not in hashes and not path.startswith('/') and '..' not in path.split('/'),
             'duplicate or invalid receipt path')
        hashes[path] = digest
    need(set(fields) == {'candidate_head', 'checkout'}, 'missing source identity')
    return fields, hashes


def audit(native_path, diagnostics_path, candidate, stage='ai_attack', expected_hashes=None, require_core_sources=False):
    need(re.fullmatch(HEX40, candidate) is not None and stage in STAGES, 'invalid candidate or stage')
    with ZipFile(native_path) as native, ZipFile(diagnostics_path) as diag:
        inventory(native)
        names = inventory(diag)
        proof = json.loads(native.read('native-proof.json'))
        fields, hashes = receipt(diag.read('source-identity.txt'))
        need(type(proof.get('schema')) is int and proof['schema'] == 1 and proof.get('revision') == '1.5' and
             type(proof.get('states')) is int and proof['states'] == 135,
             'invalid native proof identity')
        need(fields['candidate_head'] == proof.get('candidate_head') == candidate and
             fields['checkout'] == proof.get('source_commit'), 'mismatched candidate or checkout')
        for name, key in [('M07LandingShipV1.gd', 'art_sha256'), ('M07StudioControlsV1.gd', 'controls_sha256')]:
            need(hashes.get('scripts/ui/' + name) == proof.get(key) == sha(native.read(name)),
                 'mismatched art source: ' + name)
        need(proof.get('workload_sha256') == sha(native.read('workload.json')), 'mismatched workload')
        required_sources = BASE_SOURCES | (AI_SOURCES if stage != 'player' else set())
        need(required_sources <= hashes.keys(), 'incomplete source receipt')
        complete_core = CORE_SOURCES <= hashes.keys()
        need(not require_core_sources or complete_core, 'incomplete strict core source receipt')
        if expected_hashes is not None:
            need(hashes == expected_hashes, 'source receipt differs from expected source set')
        log = diag.read('m07.log').decode('utf-8')
        tests = diag.read('auditor-tests.log').decode('utf-8')
        need(diag.read('godot-version.txt').decode('utf-8').strip().startswith('4.3.stable.'), 'wrong Godot version')
        need(not re.search(r'(?im)^\s*(?:FAIL\b|FAILED\b|SCRIPT ERROR:|ERROR:)', log), 'failed or errored native log')
        need(log.splitlines().count('PASS M07 V1.5: 27 variants, 135 budget states and sixteen rendered views') == 1,
             'missing unique native success marker')
        counts = re.findall(r'(?m)^Ran (\d+) tests? in [\d.]+s$', tests)
        need(len(counts) == 1 and int(counts[0]) >= 72 and tests.rstrip().endswith('\nOK') and
             not re.search(r'(?m)^.*(?:\.\.\. FAIL|\.\.\. ERROR|FAILED \()', tests), 'failed or incomplete auditor tests')
        frames = list(BASE_FRAMES)
        for marker, required in STAGES.values():
            need(sum(line.startswith(marker) for line in log.splitlines()) == 1, 'missing unique tactical marker: ' + marker)
            frames.extend(required)
            if marker == STAGES[stage][0]:
                break
        need(set(frames) <= names, 'missing tactical framebuffer')
        result, sample_digests = {}, {}
        for name in frames:
            data = diag.read(name)
            pixels = _smoke_rgb_samples(data, step=3)
            colors = len(set(pixels))
            need(colors > 1, 'uniform tactical framebuffer: ' + name)
            result[name] = {'sha256': sha(data), 'sampled_colors': colors}
            sample_digests[name] = sha(bytes(channel for pixel in pixels for channel in pixel))
            result[name]['sampled_rgb_sha256'] = sample_digests[name]
        for group in DISTINCT_ACTION_GROUPS:
            seen = {}
            for name in group:
                if name not in sample_digests:
                    continue
                digest = sample_digests[name]
                need(digest not in seen, 'reused tactical framebuffer: ' + name + ' and ' + seen.get(digest, ''))
                seen[digest] = name
        return {'candidate': candidate, 'checkout': fields['checkout'], 'stage': stage,
                'native_archive_sha256': sha(Path(native_path).read_bytes()),
                'diagnostics_archive_sha256': sha(Path(diagnostics_path).read_bytes()),
                'source_receipt_paths': len(hashes), 'core_source_receipts': complete_core, 'auditor_tests': int(counts[0]), 'frames': result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('native', type=Path)
    parser.add_argument('diagnostics', type=Path)
    parser.add_argument('--candidate', required=True)
    parser.add_argument('--stage', choices=STAGES, default='ai_attack')
    parser.add_argument('--require-core-sources', action='store_true',
                        help='require new role, combat, movement and observation source hashes')
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.native, args.diagnostics, args.candidate, args.stage, require_core_sources=args.require_core_sources), indent=2))
    except (ValueError, KeyError, OSError, BadZipFile, TypeError) as error:
        parser.exit(1, 'FAIL: ' + str(error) + '\n')


if __name__ == '__main__':
    main()
