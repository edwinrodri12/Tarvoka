#!/usr/bin/env python3
"""Create a non-normalized stereo WAV listening kit from verified native A/B captures."""
import argparse
import hashlib
import io
import json
import math
import os
from pathlib import Path
import struct
import tempfile
import wave
import zipfile


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def wav_from_float(raw, rate, frames):
    if type(rate) is not int or not 22050 <= rate <= 192000 or type(frames) is not int or not 0 < frames <= 8 * rate or len(raw) != frames * 8:
        raise ValueError('Invalid capture shape')
    pcm = bytearray()
    for left, right in struct.iter_unpack('<ff', raw):
        for sample in (left, right):
            if not math.isfinite(sample) or abs(sample) > .90:
                raise ValueError('Invalid or overrange capture sample')
            pcm.extend(struct.pack('<h', round(sample * 32767)))
    out = io.BytesIO()
    with wave.open(out, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(pcm)
    return out.getvalue()


def build(root, output, reference):
    # The existing independent replay validates all 22 windows, per-channel
    # statistics, cue identities, and true input versions before conversion.
    from audit_sfx_loop_mix_ab import native
    proof = native(root, require_channel_proof=True, reference=reference)
    if proof['schema'] != 2 or len(proof['windows']) != 22 or proof['release_approved'] is not False:
        raise ValueError('Unexpected replay proof')
    rows, members = [], {}
    for row in proof['windows']:
        name = row['mode'] + '_' + row['name']
        raw = (root / row['file']).read_bytes()
        if sha(raw) != row['sha256']:
            raise ValueError('Capture changed after replay: ' + name)
        data = wav_from_float(raw, int(row['rate']), row['frames'])
        path = 'wav/' + name + '.wav'
        if path in members:
            raise ValueError('Duplicate listening entry')
        members[path] = data
        rows.append(dict(cue=row['name'], version=row['mode'], path=path, input_sha256=sha(raw), wav_sha256=sha(data), frames=row['frames'], rate=int(row['rate']), gain=1.0))
    receipt = dict(schema=1, scope='Native digital capture conversion; no listening or release approval', release_approved=False, tracks=rows)
    members['receipt.json'] = (json.dumps(receipt, indent=2) + '\n').encode()
    members['README.txt'] = ('TARVOKA — comparacion V32/V33\n22 capturas estereo del mezclador Godot, 11 pares.\n'
                             'Escuchar el mismo cue en ambas versiones al mismo volumen.\n'
                             'Conversion PCM16 con ganancia 1; no normalizacion, filtros ni recortes.\n'
                             'La conversion no simula altavoces, auriculares o Android.\n'
                             'Ningun resultado supone aprobacion comercial.\n').encode()
    members['TARVOKA_SFX_AB.m3u8'] = ('#EXTM3U\n' + '\n'.join(r['path'] for r in rows) + '\n').encode()
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists() or output.is_symlink():
        raise FileExistsError(output)
    fd, temp = tempfile.mkstemp(prefix='.sfx-ab-', suffix='.zip', dir=output.parent)
    os.close(fd)
    stage = Path(temp)
    try:
        with zipfile.ZipFile(stage, 'w', compression=zipfile.ZIP_DEFLATED) as z:
            for path, data in members.items():
                item = zipfile.ZipInfo(path, date_time=(1980, 1, 1, 0, 0, 0))
                item.compress_type = zipfile.ZIP_DEFLATED
                z.writestr(item, data)
        with zipfile.ZipFile(stage) as z:
            if z.testzip() is not None or set(z.namelist()) != set(members) or len(z.namelist()) != 25:
                raise ValueError('Incomplete listening kit')
            if any(sha(z.read(p)) != sha(data) for p, data in members.items()):
                raise ValueError('Listening kit changed')
        os.link(stage, output)
    finally:
        stage.unlink(missing_ok=True)
    return receipt


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('root', type=Path)
    p.add_argument('output', type=Path)
    p.add_argument('--reference', required=True, type=Path)
    a = p.parse_args()
    build(a.root, a.output, a.reference)
    print('PASS SFX A/B listening kit: 22 actual-capture WAVs, unity gain')
