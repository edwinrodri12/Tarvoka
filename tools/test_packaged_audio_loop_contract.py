#!/usr/bin/env python3
"""Demonstrate the gap in count-only loop verification on disposable APK copies."""
import argparse
import json
import struct
import tempfile
import zipfile
from pathlib import Path
from audit_native_audio_pcm import PREFIX, audit, pcm_resource, sha
from audit_packaged_audio_loop_contract import check
from test_native_audio_pcm import fixture


def with_loop(raw, enabled):
    row = pcm_resource(raw)
    pos = raw.index(struct.pack('<III', 2, 31, row['bytes'])) + 12
    pcm = raw[pos:pos + row['bytes']]
    assert sha(pcm) == row['pcm_sha256']
    return fixture(pcm, loop=enabled)


def run(apk, reference, music):
    original_hash = sha(apk.read_bytes())
    check(apk, reference, music)
    with zipfile.ZipFile(apk) as z, tempfile.TemporaryDirectory() as temp:
        target = Path(temp) / 'changed.apk'
        manifest = json.loads(z.read(PREFIX + 'manifest.json'))
        rain = PREFIX + 'rain.res'; pistol = PREFIX + 'pistol.res'
        assert manifest['cues']['rain']['loop'] and not manifest['cues']['pistol']['loop']
        manifest['cues']['rain']['loop'] = False
        manifest['cues']['pistol']['loop'] = True
        swaps = {rain: with_loop(z.read(rain), False), pistol: with_loop(z.read(pistol), True),
                 PREFIX + 'manifest.json': json.dumps(manifest).encode()}
        path = 'assets/' + music['resources']['attack.wav']['native_path']
        tests = [('swapped continuous roles', swaps, 'individual SFX loop roles differ'),
                 ('unexpected original loop', {path: with_loop(z.read(path), True)}, 'unexpected imported WAV loop flag')]
        for label, replacements, message in tests:
            with zipfile.ZipFile(target, 'w', compression=zipfile.ZIP_STORED) as mutated:
                for name in z.namelist():
                    mutated.writestr(name, replacements[name] if name in replacements else z.read(name))
            # Count/PCM-only verifier accepts this coherent metadata alteration.
            assert audit(target, reference, music)['status'] == 'PASS_ACTUAL_PACKAGED_PCM'
            try:
                check(target, reference, music)
            except ValueError as error:
                assert message in str(error), (label, error)
                print('REJECTED', label)
            else:
                raise AssertionError('accepted ' + label)
    assert sha(apk.read_bytes()) == original_hash
    print('PASS 2/2 role mutations rejected; exact original untouched')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apk', type=Path, required=True)
    p.add_argument('--sfx-reference', type=Path, required=True)
    p.add_argument('--music-receipt', type=Path, required=True)
    a = p.parse_args()
    run(a.apk, json.loads(a.sfx_reference.read_text()), json.loads(a.music_receipt.read_text()))
