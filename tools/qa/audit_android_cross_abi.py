#!/usr/bin/env python3
"""Compare archived ARM64 and x86_64 QA APKs from one declared checkout.

Scope: signed bytes, native identity, resource paths, GDScript tokenizer
payloads and explicitly classified export metadata. Not a device/loader test.
"""
import argparse
import ctypes
import ctypes.util
import io
import json
import re
import struct
import zipfile
from pathlib import Path
from functools import lru_cache

from audit_qa_apk_signatures import APK, audit_apk, audit_archive, need
from audit_android_ci_receipt import strict_json

ARM_APK = 'TARVOKA-debug.apk'
UID_CACHE = 'assets/.godot/uid_cache.bin'
UID_ALPHABET = 'abcdefghijklmnopqrstuvwxy012345678'
UID_LINE = re.compile(rb'^uid="(uid://[a-y0-8]+)"$', re.M)
SCENE_ID = re.compile(rb'PackedScene_[a-z0-9]{5}\x00')
MAX_SCRIPT = 16 * 1024 * 1024


@lru_cache(maxsize=1)
def zstd():
    library = ctypes.util.find_library('zstd')
    need(bool(library), 'libzstd required for compressed tokenizer')
    lib = ctypes.CDLL(library)
    lib.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
    lib.ZSTD_decompress.restype = ctypes.c_size_t
    lib.ZSTD_findFrameCompressedSize.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    lib.ZSTD_findFrameCompressedSize.restype = ctypes.c_size_t
    return lib


def gdc_payload(raw):
    # Godot 4.3-stable, gdscript_tokenizer_buffer.cpp, TOKENIZER_VERSION 100.
    # Reader uses words at 0,4,8,16, starts identifiers at 20; writer never
    # initializes word 12. Compare everything except exactly that word.
    need(len(raw) >= 12 and raw[:8] == b'GDSCd\0\0\0', 'Unsupported GDScript tokenizer version')
    size = struct.unpack_from('<I', raw, 8)[0]
    need(len(raw) <= MAX_SCRIPT and size <= MAX_SCRIPT, 'Oversized GDScript tokenizer')
    if size:
        lib = zstd()
        data = raw[12:]
        need(lib.ZSTD_findFrameCompressedSize(data, len(data)) == len(data), 'Invalid or concatenated Zstd frame')
        buf = ctypes.create_string_buffer(size)
        need(lib.ZSTD_decompress(buf, size, data, len(data)) == size, 'GDScript decompression failed')
        payload = buf.raw
    else:
        payload = raw[12:]
    need(len(payload) >= 20, 'Truncated GDScript tokenizer payload')
    return payload[:12] + b'\0'*4 + payload[16:]


def uid_text(uid):
    need(0 < uid < 2**63, 'Invalid resource UID')
    chars = ''
    while uid:
        uid, digit = divmod(uid, 34)
        chars = UID_ALPHABET[digit] + chars
    return 'uid://' + chars


def uid_cache(raw):
    need(4 <= len(raw) <= 1024*1024, 'Invalid UID cache size')
    count = struct.unpack_from('<I', raw)[0]
    need(count <= (len(raw)-4)//12, 'Invalid UID cache count')
    at, result, ids = 4, {}, set()
    for _ in range(count):
        need(at+12 <= len(raw), 'Truncated UID cache entry')
        uid, size = struct.unpack_from('<QI', raw, at); at += 12
        need(0 < size <= len(raw)-at, 'Invalid UID path length')
        path = raw[at:at+size].decode('utf-8'); at += size
        need(path.startswith('res://') and '\\' not in path and all(p not in ('','.','..') for p in path[6:].split('/')),
             'Invalid UID resource path')
        need(path not in result and uid not in ids, 'Duplicate UID cache entry')
        result[path] = uid_text(uid); ids.add(uid)
    need(at == len(raw), 'Trailing UID cache bytes')
    return result


def verify_uid_imports(z, cache):
    imports = {}
    for name in z.namelist():
        if name.startswith('assets/') and name.endswith('.import'):
            raw = z.read(name)
            matches = UID_LINE.findall(raw)
            need(len(matches) == 1, 'Missing or ambiguous import UID: '+name)
            path = 'res://' + name[len('assets/'):-len('.import')]
            imports[path] = matches[0].decode('ascii')
    need(imports == cache, 'UID cache/import mapping mismatch')


def native_inventory(z, abi, machine):
    libs = {}
    for name in z.namelist():
        if name.startswith('lib/') and name.endswith('.so'):
            need(re.fullmatch(r'lib/'+re.escape(abi)+r'/[^/]+\.so', name), 'Unexpected native ABI path')
            with z.open(name) as stream:
                header = stream.read(64)
            need(len(header) == 64 and header[:7] == b'\x7fELF\x02\x01\x01' and struct.unpack_from('<HH', header, 16) == (3,machine),
                 'Native library ELF identity mismatch: '+name)
            libs[name.rsplit('/',1)[1]] = z.getinfo(name).file_size
    need('libgodot_android.so' in libs, 'Missing Godot native library')
    return libs


def assets(a, b):
    names = {n for n in a.namelist() if n.startswith('assets/') and not n.endswith('/')}
    need(names == {n for n in b.namelist() if n.startswith('assets/') and not n.endswith('/')}, 'Asset inventory differs')
    ca, cb = uid_cache(a.read(UID_CACHE)), uid_cache(b.read(UID_CACHE))
    need(set(ca) == set(cb), 'UID cache path inventory differs')
    verify_uid_imports(a, ca); verify_uid_imports(b, cb)
    groups = dict(exact=[], tokenizer_equal=[], import_uid_only=[], uid_cache=[], scene_id_only=[])
    scripts = 0
    for name in sorted(names):
        x,y = a.read(name),b.read(name)
        if name.endswith('.gdc'):
            scripts += 1
            need(gdc_payload(x) == gdc_payload(y), 'GDScript tokenizer payload differs: '+name)
        if x == y:
            key = 'exact'
        elif name.endswith('.gdc'):
            key = 'tokenizer_equal'
        elif name.endswith('.import') and UID_LINE.sub(b'uid="<uid>"',x) == UID_LINE.sub(b'uid="<uid>"',y):
            key = 'import_uid_only'
        elif name == UID_CACHE:
            key = 'uid_cache'
        elif (name.endswith('.scn') and x.startswith(b'RSRC') and y.startswith(b'RSRC')
              and len(SCENE_ID.findall(x)) == len(SCENE_ID.findall(y)) == 1
              and SCENE_ID.sub(b'PackedScene_00000\0',x) == SCENE_ID.sub(b'PackedScene_00000\0',y)):
            key = 'scene_id_only'
        else:
            raise ValueError('Unclassified resource byte difference: '+name)
        groups[key].append(name)
    need(scripts > 0, 'No compiled GDScript resources')
    return dict(assets=len(names), scripts=scripts, uid_paths=len(ca), counts={k:len(v) for k,v in groups.items()},
                differing_paths={k:v for k,v in groups.items() if k!='exact'})


def single_member(path, name):
    with zipfile.ZipFile(path) as z:
        need(z.namelist() == [name] and z.testzip() is None, 'Invalid archive: '+str(path))
        return z.read(name)


def audit(arm_archive, receipt_archive, emulator_archive):
    arm = single_member(arm_archive, ARM_APK)
    identity = strict_json(single_member(receipt_archive, 'TARVOKA-debug.identity.json'))
    arm_sig = audit_apk(arm); emu_sig = audit_archive(emulator_archive)
    with zipfile.ZipFile(emulator_archive) as z:
        emu = z.read(APK); commit = z.read('source_commit.txt').decode('ascii').strip()
    need(re.fullmatch(r'[0-9a-f]{40}', commit) and identity['source_commit'] == commit, 'Checkout receipt mismatch')
    expected = dict(schema=2, package='com.edwinrodri12.tarvoka', abis=['arm64-v8a'], launch_orientation='landscape',
                    apk_bytes=len(arm), apk_sha256=arm_sig['apk_sha256'], certificate_sha256=arm_sig['v2']['certificate_sha256'],
                    physical_android_validation=False)
    need(all(type(identity[k]) is type(v) and identity[k]==v for k,v in expected.items()), 'ARM64 identity receipt mismatch')
    with zipfile.ZipFile(io.BytesIO(arm)) as a, zipfile.ZipFile(io.BytesIO(emu)) as b:
        for z in (a,b):
            need(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None, 'Invalid inner APK ZIP')
        libs_a, libs_b = native_inventory(a,'arm64-v8a',183), native_inventory(b,'x86_64',62)
        need(set(libs_a)==set(libs_b), 'Native library inventory differs')
        dex = {n for n in a.namelist() if re.fullmatch(r'classes\d*\.dex',n)}
        need(bool(dex) and dex=={n for n in b.namelist() if re.fullmatch(r'classes\d*\.dex',n)} and all(a.read(n)==b.read(n) for n in dex), 'DEX payload differs')
        report = assets(a,b)
    return dict(schema=1,status='PASS',checkout=commit,arm64=arm_sig,x86_64=emu_sig,
                arm64_receipt_run=identity['run_id'],signing_mode=identity['debug_signing_mode'],
                arm64_libraries=libs_a,x86_64_libraries=libs_b,identical_dex=len(dex),**report,
                scope='Archived cross-ABI byte comparison; classified scene/UID differences are not runtime equivalence; no physical device test')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('arm_archive','receipt_archive','emulator_archive'):
        p.add_argument(name,type=Path)
    args=p.parse_args()
    try:
        print(json.dumps(audit(args.arm_archive,args.receipt_archive,args.emulator_archive),indent=2))
    except (OSError,ValueError,KeyError,TypeError,struct.error,zipfile.BadZipFile) as exc:
        p.exit(1,'Cross-ABI APK audit failed: '+str(exc)+'\n')


if __name__=='__main__':
    main()
