#!/usr/bin/env python3
"""Cross-bind existing static and JAR-signature receipts to one release AAB.

This checks consistency, not authenticity: receipts must originate from the
trusted gates. No device, Play Console or generated-APK certification.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

PACKAGE = 'com.edwinrodri12.tarvoka'
MAX_RECEIPT = 2 * 1024 * 1024


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha256(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def fingerprint(value):
    return isinstance(value, str) and re.fullmatch(r'[0-9a-f]{64}', value) is not None


def integer(value):
    return type(value) is int


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, 'Duplicate JSON key: ' + key)
        result[key] = value
    return result


def reject_constant(value):
    raise ValueError('Invalid JSON constant: ' + value)


def receipt(path):
    with Path(path).open('rb') as stream:
        raw = stream.read(MAX_RECEIPT + 1)
    require(len(raw) <= MAX_RECEIPT, 'Oversized receipt')
    data = json.loads(raw, object_pairs_hook=unique_object, parse_constant=reject_constant)
    require(isinstance(data, dict), 'Expected receipt object')
    require(integer(data.get('schema')) and data['schema'] == 1 and data.get('status') == 'PASS',
            'Receipt schema or status is not PASS')
    return data, hashlib.sha256(raw).hexdigest()


def audit(candidate, static_path, signature_path, certificate, bundletool_sha, previous):
    candidate = Path(candidate)
    require(candidate.suffix == '.aab' and candidate.is_file(), 'Expected release AAB file')
    require(fingerprint(certificate) and fingerprint(bundletool_sha), 'Expected independent SHA-256 pins')
    require(integer(previous) and 0 <= previous < 2100000000, 'Invalid previous version code')
    digest = sha256(candidate)
    static, static_sha = receipt(static_path)
    signed, signed_sha = receipt(signature_path)
    require(static.get('sha256') == signed.get('aab_sha256') == digest, 'Receipts do not bind to candidate AAB')
    require(signed.get('upload_certificate_sha256') == certificate, 'Unexpected upload certificate')
    count = signed.get('signed_entries')
    require(integer(count) and count >= 2, 'Invalid signed payload count')
    require(static.get('bundletool_sha256') == bundletool_sha and static.get('bundletool_validated') is True,
            'Missing pinned bundletool validation')
    require(static.get('issues') == [] and 'native_alignment' not in static, 'Static preflight is not an AAB PASS')
    m = static.get('manifest')
    require(isinstance(m, dict) and m.get('issues') == [] and m.get('package') == PACKAGE,
            'Invalid manifest receipt')
    version, target, minimum = (m.get(k) for k in ('version_code', 'target_sdk', 'min_sdk'))
    require(all(integer(v) for v in (version, target, minimum)) and previous < version <= 2100000000
            and 1 <= minimum <= target and target >= 36, 'Invalid release version or SDK policy')
    require(m.get('debuggable') is False and m.get('test_only') is False, 'Non-release manifest')
    require(static.get('bundle_page_alignment') in ('PAGE_ALIGNMENT_16K', 'PAGE_ALIGNMENT_64K'),
            'Invalid bundle page alignment')
    delivery = static.get('game_delivery')
    require(isinstance(delivery, dict) and delivery.get('module') == 'installTime'
            and delivery.get('delivery') == 'install-time' and delivery.get('package') == PACKAGE,
            'Missing install-time asset delivery receipt')
    require(fingerprint(delivery.get('manifest_sha256')) and fingerprint(delivery.get('asset_inventory_sha256')),
            'Invalid asset delivery digest')
    entries, size = delivery.get('asset_entries'), delivery.get('asset_bytes')
    counts = delivery.get('module_counts')
    require(integer(entries) and entries >= 3 and integer(size) and size > 0
            and isinstance(counts, dict) and {'installTime'} <= counts.keys() <= {'base', 'installTime'}
            and all(integer(v) and v > 0 for v in counts.values()) and counts['installTime'] >= 3
            and sum(counts.values()) == entries, 'Invalid asset delivery inventory')
    native = static.get('native_libraries')
    required = {'base/lib/arm64-v8a/libgodot_android.so', 'base/lib/arm64-v8a/libc++_shared.so'}
    require(isinstance(native, dict) and required <= native.keys(), 'Missing ARM64 native receipts')
    for name, row in native.items():
        require(re.fullmatch(r'[A-Za-z0-9_]+/lib/(arm64-v8a|x86_64)/[^/]+\.so', name) is not None,
                'Invalid native library path')
        require(isinstance(row, dict) and row.get('passed') is True, 'Native alignment did not pass')
        align = row.get('alignments')
        require(isinstance(align, list) and bool(align) and all(integer(x) and x >= 16384 and x & (x - 1) == 0 for x in align),
                'Invalid native segment alignments')
    require(sha256(candidate) == digest, 'AAB changed during receipt validation')
    return dict(schema=1, status='PASS', aab_sha256=digest, static_receipt_sha256=static_sha,
                signature_receipt_sha256=signed_sha, upload_certificate_sha256=certificate,
                bundletool_sha256=bundletool_sha, previous_version_code=previous, version_code=version,
                signed_entries=count, native_libraries=len(native), game_asset_entries=entries,
                game_asset_inventory_sha256=delivery['asset_inventory_sha256'],
                scope='Receipt consistency only; requires trusted gate execution; no runtime or Play approval')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('candidate', type=Path)
    p.add_argument('static_receipt', type=Path)
    p.add_argument('signature_receipt', type=Path)
    p.add_argument('--upload-certificate-sha256', required=True)
    p.add_argument('--bundletool-sha256', required=True)
    p.add_argument('--previous-version-code', required=True, type=int)
    a = p.parse_args()
    try:
        print(json.dumps(audit(a.candidate, a.static_receipt, a.signature_receipt,
                               a.upload_certificate_sha256, a.bundletool_sha256, a.previous_version_code), indent=2))
        return 0
    except (OSError, ValueError, TypeError) as exc:
        p.exit(1, 'Release receipt validation failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    raise SystemExit(main())
