"""Cross-check M08 native battle evidence and Android debug export from one PR checkout."""
import argparse
import hashlib
import io
import json
import re
import struct
from pathlib import Path
from zipfile import ZipFile

LIMIT = 256 * 1024 * 1024
MODULES = ('M08SurfaceDroneV1', 'M08BattleMotionV1', 'M08BattleReceiptsV1',
           'BattleTerrain3D', 'Battle3DMapView')
TESTS = ('tests/test_m08_confirmed_motion_v1.gd', 'tests/test_m08_live_map_v1.gd')
PREFIX = 'scripts/ui/'


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def archive(data):
    require(len(data) <= LIMIT, 'archive size')
    with ZipFile(io.BytesIO(data)) as z:
        entries = [x for x in z.infolist() if not x.is_dir()]
        names = [x.filename for x in entries]
        require(len(names) == len(set(names)), 'duplicate archive entry')
        require(all('\\' not in n and all(p not in ('', '.', '..') for p in n.split('/')) for n in names), 'archive path')
        require(sum(x.file_size for x in entries) <= LIMIT, 'expanded size')
        require(z.testzip() is None, 'archive CRC')
        return {x.filename: z.read(x) for x in entries}


def read_archive(path, expected):
    require(path.stat().st_size <= LIMIT, 'input size')
    data = path.read_bytes()
    require(sha(data) == expected, 'input SHA256')
    return archive(data)


def review(apk_bytes, identity, motion, commit):
    require(re.fullmatch('[0-9a-f]{40}', commit) and identity['source_commit'] == commit, 'APK checkout')
    require(motion['m08-confirmed-motion/checkout.txt'].decode().strip() == commit, 'motion checkout')
    require(identity['event'] == 'pull_request' and identity['schema'] == 2, 'identity scope')
    require(identity['package'] == 'com.edwinrodri12.tarvoka' and identity['launch_orientation'] == 'landscape', 'package identity')
    require(identity['abis'] == ['arm64-v8a'] and identity['physical_android_validation'] is False, 'ABI or physical claim')
    require(identity['apk_bytes'] == len(apk_bytes) and identity['apk_sha256'] == sha(apk_bytes), 'APK digest')
    source = {}
    for line in motion['m08-confirmed-motion/source-sha256.txt'].decode().splitlines():
        digest, path = line.split(maxsplit=1)
        require(re.fullmatch('[0-9a-f]{64}', digest) and path not in source, 'source identity')
        source[path] = digest
    require(set(source) == {PREFIX+n+'.gd' for n in MODULES} | set(TESTS), 'exact native source inventory')
    for name, marker in [('native.log', 'PASS M08 confirmed motion:'), ('live.log', 'PASS M08 live map:')]:
        log = motion['m08-confirmed-motion/'+name].decode()
        require(marker in log and not re.search(r'SCRIPT ERROR:|ERROR:|Parse Error:|FAIL M08', log), 'native result '+name)
    files = archive(apk_bytes)
    compiled = {}
    for n in MODULES:
        name = 'assets/'+PREFIX+n
        code = files[name+'.gdc']
        require(code.startswith(b'GDSC') and len(code)>12, 'compiled module '+n)
        require(files[name+'.gd.remap'] == ('[remap]\n\npath="res://'+PREFIX+n+'.gdc"\n').encode(), 'compiled remap '+n)
        compiled[n] = sha(code)
    native = {n: b for n,b in files.items() if n.startswith('lib/')}
    require(set(native) == {'lib/arm64-v8a/libc++_shared.so','lib/arm64-v8a/libgodot_android.so'}, 'native ABI inventory')
    for b in native.values():
        require(b[:6] == b'\x7fELF\x02\x01' and struct.unpack_from('<H',b,18)[0] == 183, 'ARM64 ELF')
    require(not any(n.startswith('assets/tests/') for n in files), 'test scripts shipped')
    return {'scope':'same-checkout native battle test and debug APK inventory; not device runtime or bytecode-to-source equivalence',
            'checkout':commit, 'apk_sha256':sha(apk_bytes), 'apk_bytes':len(apk_bytes),
            'apk_entries':len(files), 'source_sha256':source, 'compiled_sha256':compiled}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for name in ('apk','identity','motion'):
        p.add_argument(name,type=Path)
        p.add_argument(name+'_sha256')
    p.add_argument('commit')
    a=p.parse_args()
    apk=read_archive(a.apk,a.apk_sha256)
    identity=read_archive(a.identity,a.identity_sha256)
    motion=read_archive(a.motion,a.motion_sha256)
    require(set(apk)=={'TARVOKA-debug.apk'} and set(identity)=={'TARVOKA-debug.identity.json'}, 'outer inventory')
    print(json.dumps(review(apk['TARVOKA-debug.apk'],json.loads(identity['TARVOKA-debug.identity.json']),motion,a.commit),indent=2))


if __name__=='__main__':
    main()
