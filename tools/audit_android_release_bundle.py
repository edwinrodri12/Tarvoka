#!/usr/bin/env python3
"""Replay exact Android debug artifact evidence, never certify a store release."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import tempfile
import zipfile

import audit_android_audio_package as audio
import audit_android_campaign_package as campaign
import verify_android_native_elf as native

MIB = 1024 * 1024
APK_NAME = 'TARVOKA-debug.apk'
IDENTITY_NAME = 'TARVOKA-debug.identity.json'


def need(ok, reason):
    if not ok:
        raise ValueError(reason)


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def exact_hash(value, digits):
    return isinstance(value, str) and re.fullmatch('[0-9a-f]{%d}' % digits, value) is not None


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, 'Duplicate JSON key: ' + key)
        result[key] = value
    return result


def read_json(data):
    value = json.loads(data, object_pairs_hook=unique_object)
    need(isinstance(value, dict), 'Expected JSON object')
    return value


def artifact(path, expected_digest, name, limit, destination=None):
    need(exact_hash(expected_digest, 64), 'Invalid expected artifact SHA256')
    path = Path(path)
    need(0 < path.stat().st_size <= limit + MIB, 'Artifact ZIP size outside bounds')
    need(digest(path) == expected_digest, 'Artifact ZIP SHA256 mismatch: ' + name)
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        need(len(entries) == 1 and entries[0].filename == name, 'Unexpected artifact inventory: ' + name)
        item = entries[0]
        need(0 < item.file_size <= limit and not item.flag_bits & 1, 'Oversized or encrypted artifact entry')
        with archive.open(item) as stream:
            if destination is None:
                return stream.read()  # Reading to EOF also validates CRC.
            with Path(destination).open('xb') as output:
                shutil.copyfileobj(stream, output, length=MIB)
    return None


def verify_identity(receipt, policy, apk):
    need(type(receipt.get('schema')) is int and receipt['schema'] == 2, 'Unsupported receipt schema')
    for field in ('source_commit', 'run_id', 'run_attempt', 'event'):
        need(receipt.get(field) == policy[field], 'Build receipt differs: ' + field)
    need(receipt.get('package') == 'com.edwinrodri12.tarvoka', 'Wrong package')
    need(receipt.get('label') == 'TARVOKA' and receipt.get('launch_orientation') == 'landscape', 'Wrong launcher identity')
    need(receipt.get('abis') == ['arm64-v8a'], 'Wrong ABI')
    need(type(receipt.get('version_code')) is int and receipt['version_code'] > 0, 'Invalid version code')
    need(isinstance(receipt.get('version_name'), str) and bool(receipt['version_name']), 'Invalid version name')
    need(receipt.get('launcher_verified_pngs') == 12, 'Missing launcher receipt')
    need(receipt.get('physical_android_validation') is False, 'Unexpected physical certification claim')
    need(receipt.get('debug_signing_mode') == 'ephemeral', 'Expected isolated ephemeral debug build')
    need(exact_hash(receipt.get('certificate_sha256'), 64), 'Invalid recorded certificate fingerprint')
    need(type(receipt.get('apk_bytes')) is int and receipt['apk_bytes'] == apk.stat().st_size, 'APK size mismatch')
    need(receipt.get('apk_sha256') == policy['apk_sha256'] == digest(apk), 'APK SHA256 mismatch')


def verify(apk_zip, identity_zip, policy, page_size):
    required = {'source_commit', 'run_id', 'run_attempt', 'event', 'apk_zip_sha256', 'identity_zip_sha256', 'apk_sha256'}
    need(set(policy) == required, 'Unexpected or missing policy field')
    need(exact_hash(policy['source_commit'], 40), 'Invalid expected source SHA')
    for field in ('run_id', 'run_attempt'):
        need(isinstance(policy[field], str) and re.fullmatch('[1-9][0-9]*', policy[field]), 'Invalid ' + field)
    need(policy['event'] in ('pull_request', 'workflow_dispatch'), 'Unsupported build event')
    need(all(exact_hash(policy[field], 64) for field in ('apk_zip_sha256', 'identity_zip_sha256', 'apk_sha256')), 'Invalid artifact digest policy')
    need(page_size in (4096, 16384), 'Unsupported page size')
    identity = read_json(artifact(identity_zip, policy['identity_zip_sha256'], IDENTITY_NAME, 64*1024))
    with tempfile.TemporaryDirectory(prefix='tarvoka-bundle-') as tmp:
        apk = Path(tmp)/APK_NAME
        artifact(apk_zip, policy['apk_zip_sha256'], APK_NAME, 256*MIB, apk)
        verify_identity(identity, policy, apk)
        audio_report = audio.inspect(apk, require_credits=True)
        campaign_report = campaign.inspect(apk)
        elf_report = native.inspect_page_size(apk, page_size)
        for report in (audio_report, campaign_report, elf_report):
            need(report.get('apk_sha256') == policy['apk_sha256'], 'Component audit APK identity mismatch')
        need(len(audio_report['clips']) == 12 and len(audio_report['scripts']) == 8, 'Audio/credits inventory mismatch')
        need(campaign_report['campaign_scenes'] == 50 and campaign_report['script_count_including_main'] == 31, 'Campaign inventory mismatch')
    return {'scope': 'exact_debug_artifact_structural_replay', 'policy': policy, 'identity': identity,
            'audio': audio_report, 'campaign': campaign_report, 'native_alignment': elf_report,
            'requested_structural_gates_pass': elf_report['static_alignment_pass'] is True,
            'commercial_release_certified': False, 'physical_android_certified': False,
            'limits': ['Expected digests and checkout SHA must come from independently trusted CI metadata.',
                       'Receipt signature and manifest statements are not revalidated by Android SDK tools.',
                       'No proof of live gameplay, audible quality, asset rights or store approval.']}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk-zip', type=Path, required=True)
    parser.add_argument('--identity-zip', type=Path, required=True)
    parser.add_argument('--policy', type=Path, required=True)
    parser.add_argument('--page-size', type=int, choices=(4096, 16384), required=True)
    parser.add_argument('--out', type=Path, required=True)
    args = parser.parse_args()
    try:
        need(not args.out.exists() and not args.out.is_symlink(), 'Output must be a new file')
        need(args.policy.stat().st_size <= 64*1024, 'Oversized policy')
        result = verify(args.apk_zip, args.identity_zip, read_json(args.policy.read_bytes()), args.page_size)
        with args.out.open('x', encoding='utf-8') as stream:
            json.dump(result, stream, indent=2)
            stream.write('\n')
        if not result['requested_structural_gates_pass']:
            parser.exit(1, 'Requested native alignment gate failed; report retained\n')
        print('PASS exact debug artifact replay; no commercial or device certification')
    except (OSError, ValueError, RuntimeError, KeyError, TypeError, zipfile.BadZipFile) as error:
        parser.exit(1, 'Android release bundle audit failed: ' + str(error) + '\n')


if __name__ == '__main__':
    main()
