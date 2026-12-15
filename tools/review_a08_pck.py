"""Audit the actual unencrypted Godot 4.3 PCK, not just its sidecar manifest.
This proves packaged resource integrity/presence, not source-bytecode equivalence.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import tarfile
from zipfile import ZipFile

MAX_PACK = 128 * 1024 * 1024
MAX_ARCHIVE = 256 * 1024 * 1024
MAX_FILES = 20000
PREFIX = 'res://scripts/ui/'
MODEL = 'A08BomberV1'
FINISH = 'A08InspectionFinishV110'
SIX_MODE_EXTRA = ('A08ExhaustInspectionReview','A08NeutralPanelFinishReview','A08SeatedWingJoinReview','A08WingJoinFinishReview','BastionStudioAdapter')


def need(condition, message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def json_unique(data):
    def pairs(items):
        obj = {}
        for k, v in items:
            need(k not in obj, 'Duplicate JSON key: ' + k)
            obj[k] = v
        return obj
    return json.loads(data, object_pairs_hook=pairs)


def read_archive(path):
    path = Path(path)
    need(path.stat().st_size <= MAX_ARCHIVE, 'Oversized archive')
    with ZipFile(path) as z:
        files = z.infolist()
        need(len(files) == 1 and files[0].filename == 'artifact.tar', 'Expected exact Pages archive layout')
        need(files[0].file_size <= MAX_ARCHIVE, 'Oversized inner tar')
        with z.open(files[0]) as stream, tarfile.open(fileobj=stream, mode='r|*') as tar:
            resources = {}
            count = total = 0
            for member in tar:
                count += 1
                total += member.size
                need(count <= MAX_FILES and total <= MAX_ARCHIVE, 'Oversized tar inventory')
                name = member.name.removeprefix('./')
                if name not in ('index.pck', 'studio-version.json'):
                    continue
                need(member.isfile() and name not in resources, 'Invalid or duplicate root member: ' + name)
                limit = MAX_PACK if name == 'index.pck' else 65536
                need(0 < member.size <= limit, 'Invalid root member size: ' + name)
                resources[name] = tar.extractfile(member).read()
            need(set(resources) == {'index.pck', 'studio-version.json'}, 'Missing root pack/manifest')
            # Consume the entire ZIP member so its CRC is checked.
            while stream.read(1024 * 1024):
                pass
    return resources['index.pck'], json_unique(resources['studio-version.json'])


def inspect_pack(pack, require_finish, extra_stems=()):
    need(isinstance(extra_stems,(tuple,list)) and len(extra_stems)==len(set(extra_stems)) and all(stem in (*SIX_MODE_EXTRA,'A08VentralServiceReview','A08VentralDetailStack','A08VentralReliefReview','A08AftVentralRailsReview','A08VentralSkinDetailReview','A08DorsalControlFairingsReview','A08ControlSurfaceSatinReview','A08ForwardProfilePrototype','A08NoseSeamPrototype','A08ConformalFinPanelsPrototype','A08CombinedAirframeSculpt','A08FinPanelFinishPrototype','A08MachinedAirframeReview','A08CanopyOpticalFinishPrototype','A08IntegralAirframeReview','A08DorsalSpineFinishPrototype','A08IntegralDorsalReview','A08WingLatchGeometryPrototype','A08IntegralLatchesReview','A08WingPanelCoatingPrototype','A08CoatedAirframeReview','A08ProductionArt','UnitModels3D','A06TransportHelicopterV1','A03LoiteringArtV1','A03InspectionPlaybackV1') for stem in extra_stems), 'Invalid additional packaged script request')
    need(100 <= len(pack) <= MAX_PACK, 'Invalid PCK size')
    magic, version, major, minor, patch, flags, base = struct.unpack_from('<4sIIIIIQ', pack)
    need((magic, version, major, minor, patch, flags) == (b'GDPC', 2, 4, 3, 0, 0), 'Unsupported or encrypted PCK format')
    count, = struct.unpack_from('<I', pack, 96)
    need(100 <= base <= len(pack) and 0 < count <= MAX_FILES, 'Invalid PCK index bounds')
    pos = 100
    entries = {}
    for _ in range(count):
        need(pos + 4 <= base, 'Truncated path length')
        length, = struct.unpack_from('<I', pack, pos)
        pos += 4
        need(0 < length <= 4096 and length % 4 == 0 and pos + length + 36 <= base, 'Invalid path length')
        raw = pack[pos:pos + length]
        pos += length
        path = raw.rstrip(b'\0').decode('utf-8')
        need(path.startswith('res://') and '\0' not in path and path not in entries, 'Invalid or duplicate PCK path')
        offset, size, checksum, entry_flags = struct.unpack_from('<QQ16sI', pack, pos)
        pos += 36
        need(base + offset <= len(pack) and size <= len(pack) - base - offset, 'PCK entry exceeds package bounds')
        entries[path] = (base + offset, size, checksum, entry_flags)
    need(pos <= base, 'Index overlaps data')
    receipt = {}
    for stem in [MODEL] + ([FINISH] if require_finish else []) + list(extra_stems):
        remap = PREFIX + stem + '.gd.remap'
        compiled = PREFIX + stem + '.gdc'
        for path in (remap, compiled):
            need(path in entries, 'Missing packaged resource: ' + path)
            start, length, checksum, entry_flags = entries[path]
            need(entry_flags == 0 and length > 0, 'Encrypted/empty resource: ' + path)
            data = pack[start:start + length]
            need(hashlib.md5(data).digest() == checksum, 'Internal PCK MD5 mismatch: ' + path)
            if path == remap:
                need(data == ('[remap]\n\npath="' + compiled + '"\n').encode(), 'Incorrect script remap: ' + path)
            else:
                need(len(data) > 12 and data[:4] == b'GDSC', 'Missing compiled GDScript header: ' + path)
            receipt[path] = {'bytes': length, 'sha256': sha(data), 'internal_md5': checksum.hex()}
    return {'entry_count': count, 'data_offset': base, 'resources': receipt}


def audit(path, expected_source, expected_model, expected_revision, require_finish):
    need(re.fullmatch('[0-9a-f]{40}', expected_source) and re.fullmatch('[0-9a-f]{64}', expected_model), 'Invalid independent identity')
    need(re.fullmatch(r'[0-9]+(?:\.[0-9]+)+', expected_revision), 'Invalid revision')
    pack, manifest = read_archive(path)
    need(manifest.get('source_commit') == expected_source and manifest.get('a08_source_sha256') == expected_model and manifest.get('a08') == 'V' + expected_revision + ' EN REVISION', 'Manifest differs from reviewed source')
    digest = sha(pack)
    need(manifest.get('bundle_sha256') == digest, 'PCK hash differs from manifest')
    return {'source_commit': expected_source, 'revision': expected_revision, 'model_source_sha256': expected_model, 'bundle_sha256': digest, 'finish_required': require_finish, **inspect_pack(pack, require_finish)}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive', type=Path)
    p.add_argument('--source', required=True)
    p.add_argument('--model', required=True, type=Path)
    p.add_argument('--out', required=True, type=Path)
    args = p.parse_args()
    data = args.model.read_bytes()
    rev = re.findall(rb'const REVISION := "([0-9.]+)"', data)
    need(len(rev) == 1, 'Missing or ambiguous source revision')
    result = audit(args.archive, args.source, sha(data), rev[0].decode(), (PREFIX + FINISH + '.gd').encode() in data)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2) + '\n')
    print('PASS A08 PACKAGED SCRIPT INTEGRITY', json.dumps(result))


if __name__ == '__main__':
    main()
