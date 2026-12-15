#!/usr/bin/env python3
"""Read-only PCM audit of the twelve legacy TARVOKA WAVs."""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path
import struct
import wave
import zipfile

PINS = {
    'attack': '07cc867dec32c253624de6514f69a3ad8c796cea',
    'battle_loop': 'dbca5e752e8f4a1c165041be3e1018c0be6e3b4b',
    'campaign_loop': 'd35936f50aa78594f84468c823579fa3dce51090',
    'defeat': '47e092f065d9edc2f0cc70af2660040f0b4a6a00',
    'impact': 'be10ae390c4e4fde66e0b72c720e9ebdf5ed3af0',
    'menu_loop': '2ec63dc60ccc43fcfbd4ca327f3fb1478995d378',
    'move': '2beeff7f7a3e6f591bb3e12e4cd2fbae502f2abf',
    'turn': '1219ab0c82d6d4db4cee081fee71ea39c06e43cd',
    'ui_accept': '0749ba5057c3686c4ca7f75e6ead3cd30d127425',
    'ui_cancel': '66a965ad75e01cb91a99057ba751a1dcc77f6d0b',
    'ui_denied': '69597e3247d0c78fc95d75e4a7ee6139eab5d9dc',
    'victory': '3c01f31078e177000923ec167a1cace350f854de',
}


def git_blob(raw):
    return hashlib.sha1(f'blob {len(raw)}\0'.encode() + raw).hexdigest()


def inspect(raw, name):
    if not 44 <= len(raw) <= 2 * 1024 * 1024:
        raise ValueError(f'{name}: invalid WAV size')
    with wave.open(io.BytesIO(raw), 'rb') as w:
        if (w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) != (1, 2, 22050, 'NONE'):
            raise ValueError(f'{name}: unexpected PCM format')
        frames = w.getnframes()
        pcm = w.readframes(frames)
    if frames <= 0 or len(pcm) != 2 * frames:
        raise ValueError(f'{name}: truncated or empty PCM')
    samples = [x[0] for x in struct.iter_unpack('<h', pcm)]
    peak = max(map(abs, samples))
    if peak == 0 or peak >= 32767:
        raise ValueError(f'{name}: silence or full-scale sample')
    db = lambda x: round(20 * math.log10(x / 32768), 2) if x else None
    return dict(name=name, git_blob=git_blob(raw), sha256=hashlib.sha256(raw).hexdigest(),
                bytes=len(raw), frames=frames, seconds=round(frames / 22050, 6),
                peak_dbfs=db(peak), rms_dbfs=db(math.sqrt(math.fsum(x*x for x in samples)/frames)),
                dc=math.fsum(samples)/frames/32768, clipped_samples=0,
                boundary_jump_pcm=abs(samples[-1]-samples[0]),
                role='music_fallback' if name.endswith('_loop') else
                     'director_effect' if name in {'turn','ui_accept','ui_cancel','ui_denied','victory','defeat'} else
                     'legacy_tactical_reference_check_required')


def audit(repo):
    folder = repo / 'assets/audio/v1'
    if {p.stem for p in folder.glob('*.wav')} != set(PINS):
        raise ValueError('legacy WAV inventory changed')
    rows, originals = [], {}
    for name, pin in sorted(PINS.items()):
        path = folder / (name + '.wav')
        if path.is_symlink() or path.stat().st_size > 2 * 1024 * 1024:
            raise ValueError(f'{name}: unsafe source')
        raw = path.read_bytes()
        if git_blob(raw) != pin:
            raise ValueError(f'{name}: legacy blob changed')
        rows.append(inspect(raw, name))
        originals[path.name] = raw
    return dict(schema=1, scope='PCM engineering only; no artistic or distribution approval',
                sample_rate=22050, channels=1, bits=16, count=len(rows),
                total_bytes=sum(r['bytes'] for r in rows), tracks=rows), originals


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo', type=Path)
    p.add_argument('--receipt', required=True, type=Path)
    p.add_argument('--audition', type=Path, help='new ZIP containing unmodified WAVs and receipt')
    a = p.parse_args()
    result, originals = audit(a.repo)
    data = json.dumps(result, indent=2) + '\n'
    with a.receipt.open('x', encoding='utf-8') as f:
        f.write(data)
    if a.audition:
        with zipfile.ZipFile(a.audition, 'x', compression=zipfile.ZIP_DEFLATED) as z:
            for name, raw in originals.items():
                z.writestr('wav/' + name, raw)
            z.writestr('receipt.json', data)
    print(f"PASS legacy WAV: {result['count']} pinned original files, {result['total_bytes']} bytes")


if __name__ == '__main__':
    main()
