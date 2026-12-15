#!/usr/bin/env python3
"""Adversarial replay using a disposable copy of a real archived Web PCK."""
import argparse
import copy
import hashlib
import json
import struct
import tempfile
from pathlib import Path
from audit_native_audio_pcm import sha, pcm_resource
from audit_web_pck_audio_identity import PREFIX, audit, index


def offsets(raw):
    result = {}
    count, = struct.unpack_from('<I', raw, 96)
    pos = 100
    for _ in range(count):
        n, = struct.unpack_from('<I', raw, pos)
        name = raw[pos + 4:pos + 4 + n].rstrip(b'\0').decode()
        pos += 4 + n
        result[name] = pos
        pos += 36
    return result


def run(path, reference, receipt):
    raw = path.read_bytes()
    before = sha(raw)
    result = audit(path, reference, receipt)
    assert result['count'] == 67 and result['indexed_resources'] >= 67
    with path.open('rb') as pack:
        rows = index(pack)
    entries = offsets(raw)
    name = PREFIX + 'rain.res'
    off, size, _ = rows[name]
    res = raw[off:off + size]
    pcm = pcm_resource(res)
    sample = off + res.index(struct.pack('<III', 2, 31, pcm['bytes'])) + 12
    def change_byte(position):
        changed = bytearray(raw); changed[position] ^= 1; return changed
    def fix_md5(changed):
        changed[entries[name] + 16:entries[name] + 32] = hashlib.md5(changed[off:off + size]).digest()
        return changed
    def overlap():
        changed = bytearray(raw)
        other = PREFIX + 'wind.res'
        changed[entries[other]:entries[other] + 8] = raw[entries[name]:entries[name] + 8]
        return changed
    def unsupported_flags():
        changed = bytearray(raw)
        struct.pack_into('<I', changed, entries[name] + 32, 1)
        return changed
    with tempfile.TemporaryDirectory() as d:
        target = Path(d) / 'altered.pck'
        cases = [('unrepaired checksum', lambda: change_byte(sample), 'checksum differs'),
                 ('PCM mutation with repaired MD5', lambda: fix_md5(change_byte(sample)), 'actual packaged PCM or loop differs'),
                 ('overlapping member', overlap, 'overlapping PCK data ranges'),
                 ('unsupported flags', unsupported_flags, 'invalid PCK data bounds or flags')]
        for label, mutate, expected in cases:
            target.write_bytes(mutate())
            try:
                audit(target, reference, receipt)
            except ValueError as error:
                assert expected in str(error), (label, error)
                print('REJECTED', label)
            else:
                raise AssertionError('accepted ' + label)
        wrong = copy.deepcopy(receipt)
        wrong['resources']['assets/generated/sfx_pcm_v32/rain.res']['sha256'] = '0' * 64
        try:
            audit(path, reference, wrong)
        except ValueError as error:
            assert 'build receipt differs' in str(error)
            print('REJECTED altered build receipt')
        else:
            raise AssertionError('accepted altered receipt')
    assert sha(path.read_bytes()) == before
    print('PASS actual PCK: 1 valid, 5 mutations rejected, original unchanged')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--pck', type=Path, required=True)
    p.add_argument('--reference', type=Path, required=True)
    p.add_argument('--build-receipt', type=Path, required=True)
    a = p.parse_args()
    run(a.pck, json.loads(a.reference.read_text()), json.loads(a.build_receipt.read_text()))
