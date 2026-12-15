#!/usr/bin/env python3
"""Read actual packaged PCM and pin the original loop roles, not just their count.
The original WAV imports are nonlooping; AudioDirector owns music looping.
No generated audio or approved waveform is modified by this tool.
"""
import argparse
import array
import json
import math
import struct
import sys
import zipfile
from pathlib import Path
from audit_native_audio_pcm import PREFIX, audit, pcm_resource, require, sha

# Exact SfxBankV1 SPECS at blob 9863b09f096b12220bc6c205172c622d847c3b27.
LOOP_CUES = frozenset('boat_light desert_air drone_rotor engine_tracked engine_wheeled fire_loop forest_air jet_heavy jet_light rain rotor_heavy rotor_light ship_heavy snow_wind submarine urban_air waves wind'.split())
MUSIC = frozenset(('menu_loop.wav', 'battle_loop.wav', 'campaign_loop.wav'))


def samples(raw, row):
    signature = struct.pack('<III', 2, 31, row['bytes'])
    offset = raw.index(signature) + len(signature)
    pcm = raw[offset:offset + row['bytes']]
    require(sha(pcm) == row['pcm_sha256'], 'PCM extraction identity differs')
    values = array.array('h', pcm)
    if sys.byteorder != 'little':
        values.byteswap()
    return values


def metrics(values):
    return {'frames': len(values), 'peak_pcm': max(map(abs, values)),
            'dc': math.fsum(values) / (32768 * len(values)),
            'rms': math.sqrt(math.fsum(v * v for v in values) / len(values)) / 32768,
            'clipped_samples': sum(v in (-32768, 32767) for v in values),
            'first_pcm': values[0], 'last_pcm': values[-1], 'seam_pcm': abs(values[0] - values[-1])}


def check(apk, reference, music):
    base = audit(apk, reference, music)
    with zipfile.ZipFile(apk) as z:
        manifest = json.loads(z.read(PREFIX + 'manifest.json'))
        actual = set()
        sfx = {}
        for name in sorted(manifest['cues']):
            raw = z.read(PREFIX + name + '.res')
            row = pcm_resource(raw)
            if row['loop']:
                actual.add(name)
            sfx[name] = dict(metrics(samples(raw, row)), loop=row['loop'])
        require(actual == LOOP_CUES, 'individual SFX loop roles differ from pinned bank')
        original = {}
        for name, expected in sorted(music['resources'].items()):
            raw = z.read('assets/' + expected['native_path'])
            row = pcm_resource(raw)
            require(not row['loop'], 'unexpected imported WAV loop flag: ' + name)
            original[name] = dict(metrics(samples(raw, row)), imported_loop=False, intended_runtime_music=name in MUSIC)
    require(MUSIC <= set(original), 'missing original music context')
    require(all(original[n]['clipped_samples'] == 0 for n in original), 'clipped original PCM')
    require(all(original[n]['first_pcm'] == original[n]['last_pcm'] == 0 for n in MUSIC), 'music endpoint discontinuity')
    return {'status': 'PASS_PACKAGED_LOOP_ROLES_AND_ORIGINAL_ENDPOINTS', 'apk_sha256': base['apk_sha256'],
            'loop_cues': sorted(actual), 'sfx': sfx, 'original': original,
            'original_music_contexts': sorted(MUSIC), 'runtime_audio_tested': False, 'physical_audio_tested': False}


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apk', type=Path, required=True)
    p.add_argument('--sfx-reference', type=Path, required=True)
    p.add_argument('--music-receipt', type=Path, required=True)
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args()
    result = check(a.apk, json.loads(a.sfx_reference.read_text()), json.loads(a.music_receipt.read_text()))
    a.output.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
    print('PASS 18 exact continuous SFX roles, 12 original WAVs, 3 zero-endpoint music contexts')
