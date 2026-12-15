#!/usr/bin/env python3
"""Synthetic fail-closed fixtures for the single permitted Godot 4.3 field."""
import ctypes as C
import struct
import tempfile
import zipfile
from pathlib import Path
from audit_godot43_abi_parity import audit, unused_padding_only, zstd

LIB = zstd()
LIB.ZSTD_compressBound.argtypes, LIB.ZSTD_compressBound.restype = [C.c_size_t], C.c_size_t
LIB.ZSTD_compress.argtypes = [C.c_void_p, C.c_size_t, C.c_void_p, C.c_size_t, C.c_int]
LIB.ZSTD_compress.restype = C.c_size_t
NAME = 'assets/scripts/M06SubmarineV1.gdc'


def pack(payload, version=100):
    limit = LIB.ZSTD_compressBound(len(payload))
    buf = C.create_string_buffer(limit)
    got = LIB.ZSTD_compress(buf, limit, payload, len(payload), 3)
    assert not LIB.ZSTD_isError(got)
    return b'GDSC' + struct.pack('<II', version, len(payload)) + buf.raw[:got]


def reject(fn):
    try:
        fn()
    except ValueError:
        return
    raise AssertionError('invalid difference accepted')


def run():
    payload = b'A' * 12 + b'\0' * 4 + b'B' * 40
    a = pack(payload)
    b = pack(payload[:12] + b'WXYZ' + payload[16:])
    assert unused_padding_only(NAME, a, b, LIB)['unused_offset'] == 12
    for index in (0, 4, 8, 11, 16, 19, len(payload) - 1):
        altered = bytearray(payload[:12] + b'WXYZ' + payload[16:]); altered[index] ^= 1
        reject(lambda: unused_padding_only(NAME, a, pack(bytes(altered)), LIB))
    for bad in (b[:-1], b + b'junk', b + b[12:], b[:4] + struct.pack('<I', 101) + b[8:], b[:8] + struct.pack('<I', 2**31) + b[12:], b[:8] + struct.pack('<I', len(payload) + 1) + b[12:], a):
        reject(lambda: unused_padding_only(NAME, a, bad, LIB))
    reject(lambda: unused_padding_only('assets/music.res', a, b, LIB))
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp); x = root / 'x.apk'; y = root / 'a.apk'; out = root / 'report.json'
        baseline = {NAME: a, 'assets/scripts/M06BattleActionsV1.gdc': a, 'assets/music.res': b'pcm'}
        def apk(path, rows):
            with zipfile.ZipFile(path, 'w') as z:
                for n, raw in rows.items():
                    z.writestr(n, raw)
        apk(x, baseline); apk(y, {**baseline, NAME: b})
        result = audit([x, y], 'a' * 40, out)
        assert result['equivalent_count'] == 3 and result['identical_count'] == 2 and not result['full_binary_parity']
        for changed in ({**baseline, NAME: b, 'assets/music.res': b'changed'}, {**baseline, NAME: b, 'assets/extra.res': b'extra'}, {k: v for k, v in baseline.items() if k != 'assets/music.res'}):
            apk(y, changed)
            reject(lambda: audit([x, y], 'a' * 40, out))
    print('PASS Godot 4.3 parity: 2 permitted cases, 18 rejected differences')


if __name__ == '__main__':
    run()
