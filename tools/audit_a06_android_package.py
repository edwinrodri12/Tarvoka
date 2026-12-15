#!/usr/bin/env python3
"""Verify A06's compiled gameplay resource chain in an exact debug APK.

This is package evidence only, not device execution, source/bytecode
semantic equivalence, signature verification or artistic approval. Run
alongside the existing Android identity, boundary and device QA checks.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from zipfile import ZipFile

SOURCES = tuple('scripts/ui/' + n + '.gd' for n in (
    'A06TransportHelicopterV1', 'A06TacticalBatch', 'A06BattleMotion',
    'A06BattleReceipts', 'UnitModels3D', 'BattleTerrain3D', 'Battle3DMapView',
    'VisualStyle')) + ('scripts/core/BattleActions.gd',)
MAX_SCRIPT = 16 * 1024 * 1024


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_sha(path):
    with Path(path).open('rb') as stream:
        result = hashlib.sha256()
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            result.update(chunk)
    return result.hexdigest()


def valid_hash(value, length):
    return isinstance(value, str) and re.fullmatch(f'[0-9a-f]{{{length}}}', value) is not None


def read_json(path):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'Duplicate identity key: ' + key)
            result[key] = value
        return result
    return json.loads(Path(path).read_text(), object_pairs_hook=unique)


def audit(apk, identity, expected_source, source_hashes):
    apk = Path(apk)
    require(valid_hash(expected_source, 40), 'Exact source commit required')
    require(identity.get('schema') == 2 and identity.get('source_commit') == expected_source,
            'APK identity source differs from requested checkout')
    require(type(identity.get('apk_bytes')) is int and identity['apk_bytes'] == apk.stat().st_size,
            'APK size differs from Android identity')
    package_sha = file_sha(apk)
    require(identity.get('apk_sha256') == package_sha, 'APK SHA differs from Android identity')
    require(identity.get('package') == 'com.edwinrodri12.tarvoka' and identity.get('abis') == ['arm64-v8a'],
            'Expected playable ARM64 TARVOKA identity')
    require(set(source_hashes) == set(SOURCES) and all(valid_hash(v, 64) for v in source_hashes.values()),
            'Incomplete exact source inventory')
    resources = {}
    with ZipFile(apk) as archive:
        names = archive.namelist()
        require(len(names) == len(set(names)), 'Duplicate APK entries')
        require('AndroidManifest.xml' in names and 'lib/arm64-v8a/libgodot_android.so' in names,
                'Missing Android manifest or runtime')
        project = {}
        for name in names:
            if not name.startswith('assets/') or name.endswith('/'):
                continue
            path = name[len('assets/'):].removeprefix('res://')
            require('\\' not in path and all(p not in ('', '.', '..') for p in path.split('/')),
                    'Ambiguous APK project path: ' + path)
            require(path not in project, 'Duplicate normalized project path: ' + path)
            project[path] = name
        require('project.binary' in project and any(p in project for p in ('scenes/Main.tscn', 'scenes/Main.tscn.remap')),
                'Missing playable project or main scene')
        for path in project:
            leaf = path.rsplit('/', 1)[-1]
            require(not path.startswith(('tests/', 'assets/tests/', 'qa_android_')) and
                    not leaf.startswith(('test_a06_', 'UnitArtStudioWeb.', 'BastionStudioAdapter.', 'CombinedArtStudioWeb.')),
                    'Studio or QA resource in playable APK: ' + path)
        for source in SOURCES:
            remap = source + '.remap'
            compiled = source[:-3] + '.gdc'
            require(source not in project, 'Unexpected raw script beside compiled package: ' + source)
            for path in (remap, compiled):
                require(path in project, 'Missing A06 gameplay resource: ' + path)
                info = archive.getinfo(project[path])
                require(0 < info.file_size <= MAX_SCRIPT, 'Empty or oversized resource: ' + path)
                data = archive.read(info)  # zip CRC verified on read
                if path == remap:
                    require(data == ('[remap]\n\npath="res://' + compiled + '"\n').encode(),
                            'Incorrect compiled resource remap: ' + path)
                else:
                    require(len(data) > 12 and data[:4] == b'GDSC', 'Invalid compiled GDScript header: ' + path)
                resources[path] = {'bytes': len(data), 'sha256': digest(data)}
    return {'status': 'a06_package_pass', 'source_commit': expected_source, 'apk_sha256': package_sha,
            'source_sha256': source_hashes, 'compiled_resources': resources,
            'scope': 'compiled resource presence, remap and APK identity; not runtime or bytecode equivalence',
            'android_runtime_tested': False, 'physical_device_tested': False, 'artistic_approval': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--identity', type=Path, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    args.output.unlink(missing_ok=True)
    root = Path(__file__).resolve().parents[1]
    try:
        head = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=root, text=True).strip()
        require(head == args.source, 'Checkout SHA differs from expected source')
        require(not subprocess.check_output(['git', 'status', '--porcelain', '--untracked-files=no'], cwd=root, text=True).strip(),
                'Tracked checkout must be clean')
        result = audit(args.apk, read_json(args.identity), head, {p: file_sha(root / p) for p in SOURCES})
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(result, indent=2) + '\n')
        print('PASS A06 APK compiled gameplay resources:', len(result['compiled_resources']))
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.CalledProcessError) as error:
        parser.exit(1, 'A06 APK audit failed: ' + str(error) + '\n')


if __name__ == '__main__':
    main()
