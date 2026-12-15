#!/usr/bin/env python3
"""Verify actual PCM inside the exact uncompressed Godot 4.3 WAV bake schema."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import zipfile

PREFIX = 'assets/assets/generated/sfx_pcm_v32/'
LIMIT = 2 * 1024 * 1024
# Exact supported single-resource RSRC schema, observed in the certified
# Godot 4.3 bake. Only the five-character local resource ID may vary.
HEADER = bytes.fromhex('5253524300000000000000000400000003000000060000000f000000417564696f53747265616d57415600000000000000000003000000ffffffffffffffff00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000a000000180000007265736f757263655f6c6f63616c5f746f5f7363656e65000e0000007265736f757263655f6e616d650005000000646174610007000000666f726d6174000a0000006c6f6f705f6d6f6465000b0000006c6f6f705f626567696e00090000006c6f6f705f656e6400090000006d69785f72617465000700000073746572656f00070000007363726970740000000000010000001d0000006c6f63616c3a2f2f417564696f53747265616d5741565f')
AFTER_ID = bytes.fromhex('002f010000000000000f000000417564696f53747265616d57415600')


def need(ok, label):
    if not ok:
        raise ValueError(label)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def native_pcm(raw, loop):
    """Reject unknown serialization; never search for a matching byte substring."""
    need(type(loop) is bool and 338 < len(raw) <= LIMIT, 'Invalid native resource length')
    need(raw.startswith(HEADER) and re.fullmatch(b'[a-z0-9]{5}', raw[289:294]) is not None and raw[294:322] == AFTER_ID, 'Unsupported Godot 4.3 WAV header')
    props, data_key, variant, size = struct.unpack_from('<4I', raw, 322)
    need(props == (6 if loop else 4) and data_key == 2 and variant == 31 and size > 0 and size % 2 == 0, 'Invalid PCM property')
    end = 338 + size
    padded = end + (-size % 4)
    need(padded <= len(raw) and raw[end:padded] == bytes(padded-end), 'Invalid PCM extent or padding')
    # FORMAT_16_BITS, explicit loop mode and full loop length when applicable,
    # mix_rate=22050; stereo and loop_begin defaults are omitted by this bake.
    expected = [3,3,1]
    if loop:
        expected += [4,3,1,6,3,size//2]
    expected += [7,3,22050,9,1]
    tail = struct.pack('<'+'I'*len(expected), *expected) + b'RSRC'
    need(raw[padded:] == tail, 'Unexpected WAV format, sample rate, channel/loop properties or trailing bytes')
    return {'bytes':size, 'pcm_sha256':sha(raw[338:end]), 'loop':loop}


def audit(apk, reference):
    with zipfile.ZipFile(apk) as z:
        names = z.namelist()
        need(len(names)==len(set(names)), 'Duplicate APK entries')
        name=PREFIX+'manifest.json'
        need(name in names and z.getinfo(name).file_size <= 1024*1024, 'Missing/oversized manifest')
        manifest=json.loads(z.read(name))
        cues=manifest['cues']
        need(type(cues) is dict and len(cues)==reference['count']==manifest['count']==67, 'Unexpected cue count')
        need(all(re.fullmatch(r'[a-z0-9_]+',cue) for cue in cues), 'Invalid cue name')
        wanted={PREFIX+cue+'.res' for cue in cues}
        need(wanted=={n for n in names if n.startswith(PREFIX) and n.endswith('.res')}, 'Native resource inventory mismatch')
        rows={}
        for cue, row in cues.items():
            member=PREFIX+cue+'.res'
            need(0 < z.getinfo(member).file_size <= LIMIT, 'Invalid resource size: '+cue)
            actual=native_pcm(z.read(member), row['loop'])
            need(actual==row, 'Actual native PCM differs from manifest: '+cue)
            rows[cue]=actual
    identity=sha(json.dumps({k:{'bytes':v['bytes'],'pcm_sha256':v['pcm_sha256']} for k,v in rows.items()},sort_keys=True,separators=(',',':')).encode())
    total=sum(v['bytes'] for v in rows.values()); loops=sorted(k for k,v in rows.items() if v['loop'])
    need(reference['schema']==1 and reference['sample_rate']==22050 and identity==reference['identity_sha256'] and total==reference['pcm_bytes']==manifest['pcm_bytes'] and loops==reference['loop_cues'] and len(loops)==manifest['loops']==18, 'Actual native PCM differs from certified V32 reference')
    return dict(schema=1,scope='Direct uncompressed Godot 4.3 WAV resource inspection; not runtime or device approval',apk_sha256=sha(apk.read_bytes()),count=len(rows),loops=len(loops),sample_rate=22050,pcm_bytes=total,pcm_identity_sha256=identity,cues=rows)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk',type=Path);p.add_argument('--reference',required=True,type=Path);p.add_argument('--receipt',required=True,type=Path)
    a=p.parse_args()
    result=audit(a.apk,json.loads(a.reference.read_text()))
    with a.receipt.open('x',encoding='utf-8') as f:
        json.dump(result,f,indent=2);f.write('\n')
    print('PASS actual packaged PCM: 67 cues, 18 loops, exact V32 SHA256 identity')
