#!/usr/bin/env python3
"""Bind a complete archived five-emulator QA matrix to one signed APK.

This checks bundle provenance and receipt identity, not gameplay or runner
attestation. The official semantic auditors must still pass independently.
"""
import argparse
import io
import json
import re
import zipfile
from pathlib import Path, PurePosixPath

from analyze_android_resume_archive import archive_sha, need, sha, MAX_MEMBER
from audit_android_resume_context import digest_line
from audit_qa_apk_signatures import APK, audit_archive

ROLES = ('build', 'menu-normal', 'menu-offline', 'battle-normal', 'battle-offline', 'pending')
REFS = ('battle-reference.json', 'pending-reference.json')


def safe_path(name):
    return (isinstance(name, str) and bool(name) and '\\' not in name and '\0' not in name
            and not name.startswith('/') and all(part not in ('', '.', '..') for part in name.rstrip('/').split('/')))


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and all(safe_path(n) for n in names), 'Invalid ZIP inventory')
    return names


def read(z, name):
    need(z.getinfo(name).file_size <= MAX_MEMBER, 'Oversized metadata: ' + name)
    return z.read(name)


def source_manifest(raw):
    result = {}
    for line in raw.decode('utf-8').splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  (.+)', line)
        need(match is not None, 'Malformed source manifest')
        digest, name = match.groups()
        need(safe_path(name) and not name.endswith('/') and name not in result, 'Invalid or duplicate source path')
        result[name] = digest
    need(bool(result), 'Empty source manifest')
    return result


def reference(z, name):
    raw = read(z, name)
    need(digest_line(read(z, name.replace('.json', '.sha256')), name) == sha(raw), 'Reference digest mismatch: ' + name)
    need(isinstance(json.loads(raw), dict), 'Invalid reference: ' + name)
    return raw


def receipt(z, name, schema):
    row = json.loads(read(z, name))
    need(type(row['schema']) is int and row['schema'] == schema and row['status'] == 'PASS' and row['physical_phone'] is False,
         'Invalid receipt: ' + name)
    return row


def audit_suite(apk, artifacts):
    apk = Path(apk)
    need(set(artifacts) == set(ROLES), 'Incomplete suite roles')
    paths = [apk] + [Path(artifacts[role]) for role in ROLES]
    need(len({p.resolve() for p in paths}) == len(paths), 'Repeated artifact path')
    verified = audit_archive(apk)
    with zipfile.ZipFile(apk) as a:
        archive_entries = len(inventory(a))
        source = read(a, 'source_commit.txt')
        need(re.fullmatch(rb'[0-9a-f]{40}\n?', source), 'Invalid source commit')
        manifest = read(a, 'main-source.sha256')
        files = source_manifest(manifest)
        refs = {name: reference(a, name) for name in REFS}
        raw = a.read(APK)
        with zipfile.ZipFile(io.BytesIO(raw)) as inner:
            entries = inventory(inner)
            need(inner.testzip() is None, 'Invalid inner APK CRC')
            need(not any(PurePosixPath(n).name in REFS or 'lifecycle-input' in PurePosixPath(n).parts
                         for n in entries), 'QA reference inside APK')
    records = {'apk': dict(sha256=archive_sha(apk), entries=archive_entries)}
    for role in ROLES:
        path = Path(artifacts[role])
        with zipfile.ZipFile(path) as z:
            names = inventory(z)
            need(z.testzip() is None, 'Invalid archive CRC: ' + role)
            need(read(z, 'source_commit.txt') == source and read(z, 'main-source.sha256') == manifest,
                 'Checkout/source manifest mismatch: ' + role)
            expected_name = 'build/' + APK if role == 'build' else APK
            need(digest_line(read(z, 'apk.sha256'), expected_name) == verified['apk_sha256'],
                 'APK digest mismatch: ' + role)
            if role == 'build':
                need(read(z, 'entries.txt').decode('utf-8').splitlines() == entries, 'APK inventory differs from build')
            elif role.startswith('menu-'):
                need(read(z, 'network-mode.txt').decode().strip() == role.removeprefix('menu-'), 'Menu mode mismatch')
                need(read(z, 'requested-cycles.txt').strip() == b'3', 'Menu cycle count mismatch')
                receipt(z, 'frame-receipt.json', 1)
            elif role.startswith('battle-'):
                mode = role.removeprefix('battle-')
                need(read(z, 'android/network-mode.txt').decode().strip() == mode, 'Battle mode mismatch')
                need(reference(z, REFS[0]) == refs[REFS[0]], 'Battle reference differs from build')
                row = receipt(z, 'android/active-battle-receipt.json', 5)
                need(row['apk_sha256'] == verified['apk_sha256'] and row['network']['mode'] == mode, 'Battle receipt mismatch')
            else:
                need(reference(z, REFS[1]) == refs[REFS[1]], 'Pending reference differs from build')
                row = receipt(z, 'android/pending-order-receipt.json', 4)
                need(row['apk_sha256'] == verified['apk_sha256'] and row['reference_sha256'] == sha(refs[REFS[1]]), 'Pending receipt mismatch')
            records[role] = dict(sha256=archive_sha(path), entries=len(names))
    need(len({v['sha256'] for v in records.values()}) == len(records), 'Repeated artifact content')
    return dict(schema=1, status='PASS', checkout=source.decode().strip(),
                apk_sha256=verified['apk_sha256'], certificate_sha256=verified['v2']['certificate_sha256'],
                source_manifest_sha256=sha(manifest), source_files=len(files),
                references={name: sha(raw) for name, raw in refs.items()}, apk_entries=len(entries),
                apk_assets=sum(n.startswith('assets/') for n in entries), archives=records,
                scope='Bundle identity only; not functional certification or proof of physical device support')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk', type=Path)
    for role in ROLES:
        p.add_argument('--' + role, type=Path, required=True)
    args = vars(p.parse_args())
    apk = args.pop('apk')
    try:
        print(json.dumps(audit_suite(apk, {role: args[role.replace('-', '_')] for role in ROLES}), indent=2))
    except (OSError, ValueError, KeyError, TypeError, IndexError, zipfile.BadZipFile) as exc:
        p.exit(1, 'Android suite bundle audit failed: ' + str(exc) + '\n')


if __name__ == '__main__':
    main()
