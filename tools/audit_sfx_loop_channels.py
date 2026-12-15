"""Independent V33 stereo and actual-input proof; no release authorization."""
from array import array
import hashlib
import json
import math
from pathlib import Path
import re
import sys

REFERENCE_BLOB = 'e23ae6fc43f1ef8999550d078b78b4924ad2b109'
ORIGINAL = 'd134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661'
CANDIDATE = '6344011b783f73b41476f7f46f64b3635de8afbb6c4924585816ede61588241b'
CUES = tuple(sorted('boat_light drone_rotor engine_tracked engine_wheeled jet_heavy jet_light rotor_heavy rotor_light ship_heavy submarine'.split()))
EXTRA = ('explosion_heavy', 'rain', 'rifle')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def reference_rows(raw):
    # Exact Git blob identity of the already recorded independent offline receipt.
    header = f'blob {len(raw)}\0'.encode()
    require(hashlib.sha1(header + raw).hexdigest() == REFERENCE_BLOB, 'offline reference blob differs')
    ref = json.loads(raw)
    require(ref['source_pcm_identity_sha256'] == ORIGINAL and ref['candidate_pcm_identity_sha256'] == CANDIDATE, 'offline PCM identities differ')
    require(ref['changed_cues'] == list(CUES) and set(ref['changed_rows']) == set(CUES), 'offline cue inventory differs')
    return ref['changed_rows']


def check_inputs(row, reference):
    mode, cue = row['mode'], row['name']
    require(mode in ('v32', 'v33') and cue in (*CUES, 'mixed'), 'unknown input window')
    required = set(CUES + EXTRA) if cue == 'mixed' else {cue}
    inputs = row.get('inputs')
    require(type(inputs) is dict and set(inputs) == required, 'actual input inventory differs')
    for name, entry in inputs.items():
        require(type(entry) is dict and set(entry) == {'bytes', 'pcm_sha256'}, 'invalid actual input entry')
        size, digest = entry['bytes'], entry['pcm_sha256']
        require(type(size) is int and 0 < size <= 441000 and size % 2 == 0, 'invalid actual input bytes')
        require(type(digest) is str and re.fullmatch('[a-f0-9]{64}', digest) is not None, 'invalid actual input digest')
        if name in CUES:
            expected = reference[name]
            key = 'before_pcm_sha256' if mode == 'v32' else 'candidate_pcm_sha256'
            require(size == 2 * expected['frames'] and digest == expected[key], 'played PCM differs: '+name)
    return inputs


def channel_stats(data, start, count):
    require(type(start) is int and type(count) is int and start >= 0 and count > 0 and 2*(start+count) <= len(data), 'invalid stereo interval')
    out = {}
    for channel, offset in [('left', 0), ('right', 1)]:
        values = data[2*start+offset:2*(start+count):2]
        require(len(values) == count and all(math.isfinite(v) for v in values), 'invalid channel samples')
        mean = math.fsum(values)/count
        out[channel] = {'mean': mean,
                        'ac_rms': math.sqrt(math.fsum((v-mean)**2 for v in values)/count),
                        'peak': max(abs(v) for v in values)}
    return out


def compare_channels(before, after):
    for name in ('left', 'right'):
        old, new = before[name], after[name]
        require(abs(old['mean']) >= .003 and abs(new['mean']) <= .001 and abs(new['mean']) <= abs(old['mean'])*.10, 'per-channel DC reduction failed: '+name)
        require(old['ac_rms'] > 0 and abs(new['ac_rms']-old['ac_rms']) <= old['ac_rms']*.05, 'per-channel AC changed: '+name)


def verify(root, rows, reference):
    """Call after the original raw-window integrity audit. No native origin assertion."""
    expected = [(mode, cue) for cue in (*CUES, 'mixed') for mode in ('v32', 'v33')]
    require([(r['mode'], r['name']) for r in rows] == expected, 'stereo proof inventory differs')
    results = []
    for row in rows:
        inputs = check_inputs(row, reference)
        raw = (root / row['file']).read_bytes()
        require(len(raw) == 8*row['frames'] and hashlib.sha256(raw).hexdigest() == row['sha256'], 'capture changed after initial audit')
        data = array('f')
        data.frombytes(raw)
        if sys.byteorder != 'little':
            data.byteswap()
        steady = channel_stats(data, row['steady_start'], row['steady_count'])
        tail = channel_stats(data, row['frames']-row['tail_count'], row['tail_count'])
        require(all(v['ac_rms'] >= .0003 and v['peak'] <= .90 for v in steady.values()), 'silent or excessive steady channel')
        require(all(v['peak'] <= .0001 for v in tail.values()), 'nonquiet tail channel')
        results.append({'mode': row['mode'], 'name': row['name'], 'inputs': inputs, 'steady_channels': steady, 'tail_channels': tail, 'capture_sha256': row['sha256']})
    for i in range(0, 2*len(CUES), 2):
        compare_channels(results[i]['steady_channels'], results[i+1]['steady_channels'])
    # Mixed phases and one-shot pitch/arrival may differ. Report measured
    # channels without manufacturing a same-phase AC or mixed DC guarantee.
    before, after = results[-2:]
    require(all(before['inputs'][cue] == after['inputs'][cue] for cue in EXTRA), 'unchanged mixed inputs differ across versions')
    return {'status': 'PASS_CHANNEL_AND_INPUT_INTEGRITY_ONLY', 'reference_git_blob': REFERENCE_BLOB,
            'single_pairs': len(CUES), 'windows': results, 'release_approved': False,
            'native_origin_independently_verified': False,
            'mixed_dc_ac_comparison_claimed': False}
