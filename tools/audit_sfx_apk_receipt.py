#!/usr/bin/env python3
"""Replay the build-time SFX inventory receipt against the archived Android APK.

This checks package bytes and manifest identity, not physical audio output.
The build-time audit must still compare each resource to its fresh native bake.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import zipfile
from audit_sfx_pack import PREFIX, MAX_RESOURCE, need, verify_pcm_reference


def replay(apk, manifest, reference, receipt):
    need(type(manifest) is dict and manifest.get('schema') == 1, 'invalid manifest')
    cues = manifest.get('cues')
    need(type(cues) is dict and 0 < len(cues) <= 256, 'invalid cue inventory')
    need(all(re.fullmatch(r'[a-z0-9_]+', name) for name in cues), 'invalid cue names')
    identity = verify_pcm_reference(manifest, reference)
    expected = {PREFIX + name + '.res' for name in cues}
    resources = {}
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        need(len(names) == len(set(names)), 'duplicate APK entries')
        observed = {n[7:] for n in names if n.startswith('assets/' + PREFIX) and n.endswith('.res')}
        need(observed == expected, 'archived APK SFX inventory differs')
        for name in sorted(expected):
            member = 'assets/' + name
            size = archive.getinfo(member).file_size
            need(4 <= size <= MAX_RESOURCE, 'invalid archived resource size: ' + name)
            data = archive.read(member)
            need(len(data) == size and data[:4] == b'RSRC', 'invalid archived native resource: ' + name)
            resources[name] = {'bytes': size, 'sha256': hashlib.sha256(data).hexdigest()}
    rebuilt = {'schema': 1, 'package': apk.name, 'count': len(expected),
               'pcm_bytes': manifest['pcm_bytes'], 'loops': manifest['loops'],
               'resources': resources, 'reference_comparison': True,
               'pcm_identity_sha256': identity}
    # Compare canonical JSON, not Python numeric equality (bool/int/float aliases).
    need(json.dumps(receipt, sort_keys=True) == json.dumps(rebuilt, sort_keys=True),
         'archived APK differs from original SFX receipt')
    digest = hashlib.sha256()
    with apk.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            digest.update(chunk)
    return {'status': 'PASS', 'apk_sha256': digest.hexdigest(), **rebuilt}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ('apk', 'manifest', 'reference', 'receipt', 'output'):
        parser.add_argument('--' + arg, type=Path, required=True)
    args = parser.parse_args()
    def read(path):
        return json.loads(path.read_text(encoding='utf-8'))
    try:
        report = replay(args.apk, read(args.manifest), read(args.reference), read(args.receipt))
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
    except (OSError, ValueError, TypeError, KeyError, RuntimeError, zipfile.BadZipFile) as error:
        parser.exit(1, 'SFX archived APK replay failed: ' + str(error) + '\n')
    print(f"PASS archived APK SFX replay: {report['count']} exact resources, {report['pcm_bytes']} PCM bytes")


if __name__ == '__main__':
    main()
