"""Offline integrity check for the exact exported Guard PCK, not render approval."""
import argparse
import hashlib
import json
import re
from pathlib import Path

from review_m07_v16_package import inventory, compiled_receipts, unique_json, need
from guard_pages_closure import REQUIRED, PRESET

ADAPTER = 'scripts/ui/BastionStudioAdapter.gd'
INTEGRAL = 'scripts/ui/InfantryGuardIntegralReview.gd'
INTEGRAL_ENTRY = '?unidad=g01&arte=acabado-integral'
SOURCE_PATTERN = re.compile(r'scripts/ui/InfantryGuard[A-Za-z0-9_]*\.gd')
HEX = re.compile(r'[a-f0-9]{64}')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def verify(pack, manifest, receipt):
    need(isinstance(manifest, dict) and isinstance(receipt, dict), 'invalid receipt/manifest')
    need(set(receipt) == {'source_commit', 'files'}, 'invalid closure receipt')
    commit = receipt['source_commit']
    need(isinstance(commit, str) and re.fullmatch(r'[a-f0-9]{40}', commit) and manifest.get('source_commit') == commit, 'source identity')
    digest = sha(pack)
    need(manifest.get('bundle_sha256') == digest, 'package SHA mismatch')
    files = receipt['files']
    need(isinstance(files, dict) and REQUIRED | {PRESET} <= files.keys(), 'missing twelve-layer closure')
    need(all(isinstance(k, str) and SOURCE_PATTERN.fullmatch(k) and isinstance(v, str) and HEX.fullmatch(v) for k, v in files.items()), 'invalid closure path or digest')
    need(manifest.get('guard_dependency_sha256') == files and type(manifest.get('guard_dependency_count')) is int and manifest['guard_dependency_count'] == len(files), 'closure identity mismatch')
    need(manifest.get('guard_preset_sha256') == files[PRESET] and manifest.get('guard_arm_sha256') == files['scripts/ui/InfantryGuardArmTextileReview.gd'], 'preset identity mismatch')
    need(manifest.get('guard_preset_entry') == '?unidad=g01&arte=cuerpo-completo', 'missing body entry')
    need(isinstance(manifest.get('guard_studio_sha256'), str) and HEX.fullmatch(manifest['guard_studio_sha256']), 'adapter source identity missing')
    if INTEGRAL in files:
        need(manifest.get('guard_integral_entry') == INTEGRAL_ENTRY and manifest.get('guard_integral_sha256') == files[INTEGRAL], 'integral entry identity mismatch')
    else:
        need('guard_integral_entry' not in manifest and 'guard_integral_sha256' not in manifest, 'integral capability without compiled closure')
    entries = inventory(pack)
    stems = [Path(p).stem for p in sorted(files)] + [Path(ADAPTER).stem]
    compiled = compiled_receipts(pack, entries, stems)
    # A stale plaintext copy alongside a compiled script is ambiguous.
    for path in [*files, ADAPTER]:
        need('res://' + path not in entries, 'plaintext script alongside compiled resource: ' + path)
    return {'source_commit': commit, 'bundle_sha256': digest, 'entry_count': len(entries), 'source_count': len(files), 'compiled_count': len(compiled), 'integral': INTEGRAL in files, 'compiled': compiled, 'scope': 'PCK index, checksums, remaps and bytecode header integrity; not source-to-bytecode equivalence, rendered quality or deployment'}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('pck', type=Path)
    p.add_argument('manifest', type=Path)
    p.add_argument('closure_receipt', type=Path)
    args = p.parse_args()
    # Reject unbounded inputs before loading them into memory.
    need(0 < args.pck.stat().st_size <= 128 * 1024 * 1024, 'invalid PCK size')
    for path in (args.manifest, args.closure_receipt):
        need(0 < path.stat().st_size <= 1024 * 1024, 'oversized identity receipt')
    print(json.dumps(verify(args.pck.read_bytes(), unique_json(args.manifest.read_bytes()), unique_json(args.closure_receipt.read_bytes())), indent=2, sort_keys=True))


if __name__ == '__main__':
    main()
