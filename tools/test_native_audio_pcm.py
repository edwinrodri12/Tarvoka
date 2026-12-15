#!/usr/bin/env python3
"""Host adversarial checks for the exact Godot 4.3 PCM serialization profile."""
import struct
from audit_native_audio_pcm import NAMES, pcm_resource, sha


def ints(*values):
    return struct.pack('<'+'I'*len(values),*values)


def string(value):
    raw=value.encode('ascii')+b'\0'
    return ints(len(raw))+raw


def fixture(pcm=b'\x12\x34\x56\x78\x90\xab',loop=False,identifier='abc12'):
    header=(b'RSRC'+ints(0,0,4,3,6)+string('AudioStreamWAV')+b'\0'*8+ints(3)+b'\xff'*8+b'\0'*44+ints(len(NAMES))+b''.join(string(n) for n in NAMES)+ints(0,1)+string('local://AudioStreamWAV_'+identifier))
    body=(string('AudioStreamWAV')+ints(6 if loop else 4,2,31,len(pcm))+pcm+b'\0'*(-len(pcm)%4)+ints(3,3,1))
    if loop:
        body+=ints(4,3,1,6,3,len(pcm)//2)
    return header+struct.pack('<Q',len(header)+8)+body+ints(7,3,22050,9,1)+b'RSRC'


def reject(raw):
    try:
        pcm_resource(raw)
    except (ValueError,UnicodeError):
        return
    raise AssertionError('invalid native audio accepted')


def run():
    pcm=b'\x12\x34\x56\x78\x90\xab'
    good=fixture(pcm); looping=fixture(pcm,True)
    a=pcm_resource(good); b=pcm_resource(looping)
    assert a['pcm_sha256']==b['pcm_sha256']==sha(pcm) and not a['loop'] and b['loop']
    renamed=pcm_resource(fixture(pcm,identifier='xyz09'))
    assert renamed['pcm_sha256']==a['pcm_sha256'] and renamed['container_sha256']!=a['container_sha256']
    assert pcm_resource(fixture(b'\x00'+pcm[1:]))['pcm_sha256']!=a['pcm_sha256']
    reject(good[:-1]); reject(good+b'\x00'); reject(b'RSCC'+good[4:])
    reject(good.replace(string('data'),string('fake'),1))
    reject(good.replace(ints(2,31,len(pcm)),ints(2,30,len(pcm)),1))
    reject(good.replace(ints(7,3,22050),ints(7,3,44100),1))
    reject(good.replace(ints(9,1)+b'RSRC',ints(9,2)+b'RSRC',1))
    reject(looping.replace(ints(6,3,len(pcm)//2),ints(6,3,1),1))
    reject(good.replace(pcm+b'\0\0',pcm+b'\0\x01',1))
    reject(good.replace(struct.pack('<Q',303),struct.pack('<Q',304),1))
    print('PASS strict native AudioStreamWAV PCM: 4 valid identities and 10 malformed resources rejected')


if __name__=='__main__':
    run()
