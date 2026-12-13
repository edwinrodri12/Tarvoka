#!/usr/bin/env python3
"""Independently compare native WAV PCM with the Godot baked-bank manifest."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import wave
import zipfile

RATE = 22050
MAX_CUES = 256
MAX_WAV = 512 * 1024


def require(ok, message):
    if not ok:
        raise ValueError(message)


def unique_json(path):
    def pairs(items):
        obj = {}
        for key, value in items:
            require(key not in obj, 'duplicate JSON key: ' + key)
            obj[key] = value
        return obj
    return json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=pairs)


def wav_row(name, data):
    require(re.fullmatch(r'[a-z0-9_]+\.wav', name) is not None, 'invalid WAV name: ' + name)
    require(44 <= len(data) <= MAX_WAV, 'invalid WAV size: ' + name)
    with wave.open(io.BytesIO(data), 'rb') as stream:
        require((stream.getnchannels(), stream.getsampwidth(), stream.getframerate(), stream.getcomptype()) == (1, 2, RATE, 'NONE'), 'unexpected WAV format: ' + name)
        frames = stream.getnframes()
        pcm = stream.readframes(frames)
        require(frames > 0 and len(pcm) == 2 * frames, 'truncated or empty PCM: ' + name)
    return {'bytes': len(pcm), 'pcm_sha256': hashlib.sha256(pcm).hexdigest()}


def native_inventory(path):
    rows = {}
    if path.is_dir():
        members = sorted(path.glob('*.wav'))
        require(0 < len(members) <= MAX_CUES, 'invalid native WAV inventory')
        for member in members:
            require(member.stat().st_size <= MAX_WAV, 'oversized WAV: ' + member.name)
            rows[member.stem] = wav_row(member.name, member.read_bytes())
    else:
        with zipfile.ZipFile(path) as archive:
            members = archive.infolist()
            require(0 < len(members) <= MAX_CUES, 'invalid WAV archive inventory')
            for member in members:
                name = member.filename
                require(re.fullmatch(r'[a-z0-9_]+\.wav', name) is not None, 'unexpected archive member: ' + name)
                cue = name[:-4]
                require(cue not in rows and member.file_size <= MAX_WAV, 'duplicate or oversized WAV: ' + name)
                rows[cue] = wav_row(name, archive.read(member))
    return rows


def identity_digest(rows):
    # Stable order and representation, independent of WAV container metadata.
    return hashlib.sha256(json.dumps(rows, sort_keys=True, separators=(',', ':')).encode('utf-8')).hexdigest()


def check_reference(rows, reference):
    require(type(reference) is dict and reference.get('schema') == 1 and reference.get('sample_rate') == RATE, 'invalid reference metadata')
    require(reference.get('count') == len(rows) and reference.get('pcm_bytes') == sum(row['bytes'] for row in rows.values()), 'reference totals differ')
    require(reference.get('identity_sha256') == identity_digest(rows), 'native PCM differs from certified reference')


def validate(rows, manifest):
    require(type(manifest) is dict and manifest.get('schema') == 1, 'invalid manifest schema')
    cues = manifest.get('cues')
    require(type(cues) is dict and set(cues) == set(rows), 'native/baked cue inventory differs')
    loops = 0
    for name, expected in rows.items():
        actual = cues[name]
        require(type(actual) is dict and type(actual.get('bytes')) is int and type(actual.get('loop')) is bool, 'invalid manifest row: ' + name)
        require(actual['bytes'] == expected['bytes'], 'PCM byte count differs: ' + name)
        require(actual.get('pcm_sha256') == expected['pcm_sha256'], 'PCM hash differs: ' + name)
        loops += actual['loop']
    total = sum(row['bytes'] for row in rows.values())
    require(manifest.get('count') == len(rows) and manifest.get('pcm_bytes') == total and manifest.get('loops') == loops, 'manifest totals differ')
    return {'count': len(rows), 'pcm_bytes': total, 'loops': loops}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--wavs', type=Path, required=True)
    parser.add_argument('--manifest', type=Path)
    parser.add_argument('--reference', type=Path, help='optional pinned native PCM identity; update deliberately when the bank changes')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    rows = native_inventory(args.wavs)
    report = {'schema': 1, 'sample_rate': RATE, 'count': len(rows), 'pcm_bytes': sum(row['bytes'] for row in rows.values()), 'cues': rows, 'baked_comparison': False}
    report['identity_sha256'] = identity_digest(rows)
    report['reference_comparison'] = False
    if args.reference:
        check_reference(rows, unique_json(args.reference))
        report['reference_comparison'] = True
    if args.manifest:
        report.update(validate(rows, unique_json(args.manifest)))
        report['baked_comparison'] = True
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report, indent=2, sort_keys=True) + '\n', encoding='utf-8')
    print(f"PASS native WAV identity: {len(rows)} cues, {report['pcm_bytes']} PCM bytes; baked comparison={report['baked_comparison']}")


if __name__ == '__main__':
    main()
