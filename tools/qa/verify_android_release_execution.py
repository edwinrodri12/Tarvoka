#!/usr/bin/env python3
"""Recheck a completed local release preflight transaction against trusted inputs.
Not a runner attestation: a forged set of mutually consistent receipts is not
proof that signature or bundletool gates actually ran.
"""
import argparse
import json
from pathlib import Path

from audit_android_release_receipts import audit, fingerprint, receipt, require, sha256
from run_android_release_preflight import HERE, OUTPUTS, SOURCES


def verify(candidate, jar, certificate, jar_pin, previous, output, source_dir=HERE):
    candidate, jar, output, source_dir = map(Path, (candidate, jar, output, source_dir))
    require(fingerprint(jar_pin) and jar.is_file() and sha256(jar) == jar_pin, 'Bundletool pin mismatch')
    require(output.is_dir() and not output.is_symlink(), 'Expected completed receipt directory')
    require({p.name for p in output.iterdir()} == set(OUTPUTS), 'Incomplete or unexpected receipt inventory')
    files = {name: output / name for name in OUTPUTS}
    require(all(p.is_file() and not p.is_symlink() for p in files.values()), 'Receipt must be a regular nonsymlink file')
    marker, marker_sha = receipt(files['execution.json'])
    require(set(marker) == {'schema', 'status', 'aab_sha256', 'direct_gate_sources', 'receipts', 'scope'}, 'Unexpected execution marker fields')
    require(marker['scope'] == 'Trusted local static and signature gate execution; no Android runtime or Play approval', 'Unexpected execution scope')
    expected_sources = {name: sha256(source_dir / name) for name in SOURCES}
    require(marker['direct_gate_sources'] == expected_sources, 'Trusted source digest mismatch')
    hashes = {name: sha256(files[name]) for name in OUTPUTS[:3]}
    require(marker['receipts'] == hashes, 'Execution receipt digest mismatch')
    bound = audit(candidate, files[OUTPUTS[0]], files[OUTPUTS[1]], certificate, jar_pin, previous)
    stored, stored_sha = receipt(files[OUTPUTS[2]])
    # JSON serialization distinguishes booleans from numbers and 1 from 1.0.
    require(json.dumps(stored, sort_keys=True) == json.dumps(bound, sort_keys=True), 'Stored binding differs from recomputed binding')
    require(stored_sha == hashes[OUTPUTS[2]] and bound['static_receipt_sha256'] == hashes[OUTPUTS[0]] and bound['signature_receipt_sha256'] == hashes[OUTPUTS[1]], 'Receipt changed during verification')
    require(marker['aab_sha256'] == bound['aab_sha256'] == sha256(candidate), 'Candidate digest mismatch')
    require(sha256(jar) == jar_pin and expected_sources == {name: sha256(source_dir / name) for name in SOURCES}, 'Trusted input changed during verification')
    require({p.name for p in output.iterdir()} == set(OUTPUTS) and all(p.is_file() and not p.is_symlink() for p in files.values()), 'Receipt inventory changed during verification')
    require(marker_sha == sha256(files['execution.json']) and hashes == {name: sha256(files[name]) for name in OUTPUTS[:3]}, 'Receipt changed during verification')
    return dict(schema=1, status='PASS', aab_sha256=bound['aab_sha256'], execution_sha256=marker_sha,
                receipts=hashes, direct_gate_sources=expected_sources, version_code=bound['version_code'],
                game_asset_entries=bound['game_asset_entries'], game_asset_inventory_sha256=bound['game_asset_inventory_sha256'],
                scope='Local receipt consistency against trusted inputs only; no execution attestation or runtime approval')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate', type=Path)
    p.add_argument('--bundletool', required=True, type=Path)
    p.add_argument('--bundletool-sha256', required=True)
    p.add_argument('--upload-certificate-sha256', required=True)
    p.add_argument('--previous-version-code', required=True, type=int)
    p.add_argument('--output', required=True, type=Path)
    args = p.parse_args()
    try:
        print(json.dumps(verify(args.candidate, args.bundletool, args.upload_certificate_sha256,
                                args.bundletool_sha256, args.previous_version_code, args.output), indent=2))
    except (OSError, ValueError, TypeError) as exc:
        p.exit(1, 'Execution receipt verification failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
