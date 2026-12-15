#!/usr/bin/env python3
"""Stage only A03 dependencies into the historical combined Web Studio."""
import argparse
import json
import re
from pathlib import Path

from a03_distribution_contract import digest, need, source_identity

FILES = tuple('scripts/ui/' + stem + '.gd' for stem in (
    'A03LoiteringArtV1', 'A03InspectionPlaybackV1', 'A03BattleActionsV1')) + tuple(
    'tools/' + name for name in (
        'a03_distribution_contract.py', 'stage_a03_studio_overlay.py',
        'review_a08_pck.py', 'a03_browser_contract.cjs',
        'test_a03_browser_contract.cjs', 'check_a03_shared_webgl.cjs',
        'check_a08_shared_webgl.cjs', 'test_a03_art_geometry.cjs'))
SHARED = ('scripts/ui/UnitModels3D.gd', 'scripts/ui/BastionStudioAdapter.gd',
          'scripts/ui/BattleTerrain3D.gd')


def validate_commit(commit):
    need(isinstance(commit, str) and re.fullmatch('[0-9a-f]{40}', commit),
         'Expected exact overlay source commit')


def stage(source, target, commit):
    validate_commit(commit)
    source, target = Path(source).resolve(), Path(target).resolve()
    need(source != target, 'Overlay source and target must differ')
    # Fail before copying if any file or gameplay wiring is absent.
    identity = source_identity(source)
    need(identity and 'a03_map_sha256' in identity, 'Incomplete original A03 checkout')
    for path in SHARED:
        need((target / path).read_bytes() == (source / path).read_bytes(),
             'A03 shared source differs before overlay: ' + path)
    payload = {path: (source / path).read_bytes() for path in FILES}
    need(all(payload.values()), 'Empty A03 overlay dependency')
    for path, data in payload.items():
        dest = target / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
        need(dest.read_bytes() == data, 'A03 overlay write mismatch: ' + path)
    receipt = {'source_commit': commit, 'original_identity': identity,
               'files': {path: digest(data) for path, data in payload.items()}}
    verify(target, receipt, commit)
    return receipt


def verify(target, receipt, commit):
    validate_commit(commit)
    need(receipt.get('source_commit') == commit, 'A03 overlay source mismatch')
    files = receipt.get('files', {})
    need(set(files) == set(FILES), 'Incomplete A03 overlay receipt')
    target = Path(target)
    for path in FILES:
        need(digest((target / path).read_bytes()) == files[path],
             'A03 overlay changed: ' + path)
    assembled = source_identity(target, assembled_studio=True)
    original = receipt.get('original_identity', {})
    need('a03_map_sha256' in original, 'Missing original tactical source identity')
    for key in ('a03', 'a03_source_sha256', 'a03_playback_sha256', 'a03_actions_sha256'):
        need(assembled.get(key) == original.get(key), 'A03 source identity differs: ' + key)
    # Shared factory, adapter and terrain can receive other units' legitimate
    # overlays; attest the final assembled versions instead of replacing them.
    return assembled


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('phase', choices=('stage', 'verify'))
    parser.add_argument('--source', type=Path)
    parser.add_argument('--target', type=Path, default=Path('.'))
    parser.add_argument('--commit', required=True)
    parser.add_argument('--receipt', type=Path, required=True)
    args = parser.parse_args()
    if args.phase == 'stage':
        args.receipt.unlink(missing_ok=True)
        need(args.source is not None, 'Source checkout required')
        result = stage(args.source, args.target, args.commit)
        args.receipt.write_text(json.dumps(result, indent=2) + '\n')
    else:
        verify(args.target, json.loads(args.receipt.read_text()), args.commit)
    print('PASS A03 exact Studio overlay: ' + args.phase)


if __name__ == '__main__':
    main()
