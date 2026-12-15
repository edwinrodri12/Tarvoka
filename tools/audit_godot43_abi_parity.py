#!/usr/bin/env python3
"""Exact APK asset parity except Godot 4.3's documented unused token field.
Upstream: https://github.com/godotengine/godot/issues/96854
https://github.com/godotengine/godot/pull/96855
Do not rewrite APK bytes or allow a general .gdc exception.
"""
import argparse
import ctypes as C
import ctypes.util
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

MAX_TOKEN_BYTES = 16 * 1024 * 1024
ABIS = ('x86_64', 'arm64-v8a')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def zstd():
    name = ctypes.util.find_library('zstd')
    need(name is not None, 'libzstd required for strict token verification')
    lib = C.CDLL(name)
    for symbol, args, result in (
        ('ZSTD_findFrameCompressedSize', [C.c_void_p, C.c_size_t], C.c_size_t),
        ('ZSTD_getFrameContentSize', [C.c_void_p, C.c_size_t], C.c_ulonglong),
        ('ZSTD_decompress', [C.c_void_p, C.c_size_t, C.c_void_p, C.c_size_t], C.c_size_t),
        ('ZSTD_isError', [C.c_size_t], C.c_uint),
    ):
        fn = getattr(lib, symbol)
        fn.argtypes, fn.restype = args, result
    return lib


def token_payload(raw, lib):
    need(16 <= len(raw) <= MAX_TOKEN_BYTES and raw[:4] == b'GDSC', 'invalid GDSC envelope')
    version, size = struct.unpack_from('<II', raw, 4)
    need(version == 100 and 20 <= size <= MAX_TOKEN_BYTES, 'unsupported Godot 4.3 token envelope')
    compressed = raw[12:]
    need(compressed[:4] == b'\x28\xb5\x2f\xfd', 'expected one standard Zstandard frame')
    frame_size = lib.ZSTD_findFrameCompressedSize(compressed, len(compressed))
    need(not lib.ZSTD_isError(frame_size) and frame_size == len(compressed), 'trailing or invalid Zstandard frame')
    need(lib.ZSTD_getFrameContentSize(compressed, len(compressed)) == size, 'declared token size differs from frame')
    out = C.create_string_buffer(size)
    got = lib.ZSTD_decompress(out, size, compressed, len(compressed))
    need(not lib.ZSTD_isError(got) and got == size, 'token decompression failed')
    return out.raw


def unused_padding_only(path, left, right, lib):
    need(path.startswith('assets/') and path.endswith('.gdc'), 'not a packaged GDScript token file')
    a, b = token_payload(left, lib), token_payload(right, lib)
    need(len(a) == len(b) and a[:12] == b[:12] and a[16:] == b[16:], 'token data outside unused bytes differs')
    need(a[12:16] != b[12:16], 'no differing unused bytes; unexplained compressed representation')
    return {'token_version': 100, 'payload_bytes': len(a), 'unused_offset': 12,
            'unused_length': 4, 'x86_64_unused_hex': a[12:16].hex(),
            'arm64_unused_hex': b[12:16].hex(),
            'normalized_token_sha256': sha(a[:12] + b'\0' * 4 + a[16:]),
            'x86_64_raw_sha256': sha(left), 'arm64_raw_sha256': sha(right)}


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and z.testzip() is None, 'malformed or duplicate APK ZIP entries')
    need(all(not n.startswith('/') and '\\' not in n and '..' not in n.split('/') for n in names), 'unsafe APK path')
    rows = {n: {'bytes': z.getinfo(n).file_size, 'sha256': sha(z.read(n))}
            for n in sorted(names) if n.startswith('assets/') and not n.endswith('/')}
    need(rows and all(any(needle in n for n in rows) for needle in ('M06SubmarineV1', 'M06BattleActionsV1')), 'missing actual naval assets')
    return rows


def audit(paths, source, output):
    need(re.fullmatch('[0-9a-f]{40}', source) is not None, 'invalid exact source SHA')
    lib = zstd()
    with zipfile.ZipFile(paths[0]) as az, zipfile.ZipFile(paths[1]) as bz:
        a, b = inventory(az), inventory(bz)
        left, right = sorted(set(a) - set(b)), sorted(set(b) - set(a))
        changed = sorted(n for n in set(a) & set(b) if a[n] != b[n])
        accepted, rejected = {}, {}
        for name in changed:
            try:
                accepted[name] = unused_padding_only(name, az.read(name), bz.read(name), lib)
            except ValueError as error:
                rejected[name] = {'reason': str(error), 'x86_64': a[name], 'arm64-v8a': b[name]}
    passed = not left and not right and not rejected
    exact = len(set(a) & set(b)) - len(changed)
    report = {'status': 'PASS_GODOT43_UNUSED_TOKEN_PADDING_ONLY' if passed else 'FAIL_UNEXPLAINED_ABI_ASSETS',
              'source_commit': source, 'upstream_issue': 'godotengine/godot#96854',
              'assets': dict(zip(ABIS, (len(a), len(b)))), 'identical_count': exact,
              'unused_padding_only_count': len(accepted), 'equivalent_count': exact + len(accepted),
              'only_x86_64': left, 'only_arm64': right, 'accepted_unused_padding': accepted,
              'unexpected_differences': rejected, 'apk_sha256': {abi: sha(p.read_bytes()) for abi, p in zip(ABIS, paths)},
              'full_binary_parity': passed and not changed, 'physical_device': False, 'audio_output_tested': False}
    output.write_text(json.dumps(report, indent=2, sort_keys=True) + '\n')
    output.with_name('cross-abi-inventory.json').write_text(json.dumps(dict(zip(ABIS, (a, b))), indent=2, sort_keys=True) + '\n')
    print(json.dumps({k: v for k, v in report.items() if k != 'accepted_unused_padding'}, indent=2))
    need(passed, 'ABI mismatch outside documented Godot 4.3 unused token padding')
    return report


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('root', type=Path)
    p.add_argument('source', type=Path)
    p.add_argument('output', type=Path)
    x = p.parse_args()
    audit([x.root / abi / f'TARVOKA-combined-audio-{abi}.apk' for abi in ABIS], x.source.read_text().strip(), x.output)
