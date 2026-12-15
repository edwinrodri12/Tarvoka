#!/usr/bin/env python3
"""Replay strict ABI gate on a real immutable APK pair and disposable mutations."""
import argparse
import hashlib
import json
import tempfile
import zipfile
from pathlib import Path
from audit_godot43_abi_parity import ABIS, audit, token_payload, zstd
from test_godot43_abi_parity import pack


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(root, source, output):
    paths = [root / abi / f'TARVOKA-combined-audio-{abi}.apk' for abi in ABIS]
    before = [digest(p) for p in paths]
    baseline = audit(paths, source, output)
    script = 'assets/scripts/audio/AudioDirector.gdc'
    audio = 'assets/assets/generated/sfx_pcm_v32/rain.res'
    lib = zstd()
    rejections = []
    with zipfile.ZipFile(paths[1]) as original, tempfile.TemporaryDirectory() as temp:
        work = Path(temp)
        target = work / 'mutated.apk'
        report = work / 'receipt.json'
        raw = original.read(script)
        payload = bytearray(token_payload(raw, lib)); payload[-1] ^= 1
        sample = bytearray(original.read(audio)); sample[len(sample)//2] ^= 1
        cases = [('real token payload', script, pack(bytes(payload))),
                 ('trailing compressed bytes', script, raw + b'junk'),
                 ('real audio asset', audio, bytes(sample)),
                 ('missing actual resource', audio, None)]
        for label, member, replacement in cases:
            with zipfile.ZipFile(target, 'w', compression=zipfile.ZIP_STORED) as mutated:
                for name in original.namelist():
                    if name == member:
                        if replacement is not None:
                            mutated.writestr(name, replacement)
                    else:
                        mutated.writestr(name, original.read(name))
            try:
                audit([paths[0], target], source, report)
            except ValueError:
                rejected = json.loads(report.read_text())
                assert rejected['status'] == 'FAIL_UNEXPLAINED_ABI_ASSETS'
                assert member in rejected['unexpected_differences'] or member in rejected['only_x86_64']
                rejections.append(label)
            else:
                raise AssertionError('mutated real APK accepted: ' + label)
    assert before == [digest(p) for p in paths]
    result = {'status': 'PASS_REAL_ABI_PAIR_ADVERSARIAL_REPLAY', 'source_commit': source,
              'apk_sha256': dict(zip(ABIS, before)), 'equivalent_count': baseline['equivalent_count'],
              'identical_count': baseline['identical_count'], 'unused_padding_only_count': baseline['unused_padding_only_count'],
              'rejected_mutations': rejections, 'original_apks_unchanged': True,
              'physical_device': False, 'audio_output_tested': False}
    output.with_name('abi-adversarial-replay.json').write_text(json.dumps(result, indent=2) + '\n')
    print('PASS real ABI pair: %d/%d mutations rejected' % (len(rejections), len(cases)))


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('root', type=Path)
    p.add_argument('source', type=Path)
    p.add_argument('output', type=Path)
    a = p.parse_args()
    run(a.root, a.source.read_text().strip(), a.output)
