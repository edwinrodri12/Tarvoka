#!/usr/bin/env python3
"""Read actual Godot 4.3 mono PCM from packaged uncompressed AudioStreamWAVs.
Strictly limited to the certified serialization profile, not a generic RSRC parser.
Does not approve binary differences or replace the exact cross-ABI gate.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import zipfile

PREFIX='assets/assets/generated/sfx_pcm_v32/'
WAVS=set('attack battle_loop campaign_loop defeat impact menu_loop move turn ui_accept ui_cancel ui_denied victory'.split())
NAMES=('resource_local_to_scene','resource_name','data','format','loop_mode','loop_begin','loop_end','mix_rate','stereo','script')


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def pcm_resource(raw):
    """Parse the complete known layout; reject unfamiliar types, properties and tails."""
    pos=0
    def take(n):
        nonlocal pos
        require(0<=n<=len(raw)-pos,'truncated audio resource')
        b=raw[pos:pos+n]; pos+=n; return b
    def u32(): return struct.unpack('<I',take(4))[0]
    def string():
        n=u32(); require(1<=n<=128,'invalid resource string length')
        b=take(n); require(b[-1:]==b'\0' and b'\0' not in b[:-1],'invalid resource string')
        return b[:-1].decode('ascii')
    require(take(4)==b'RSRC' and tuple(u32() for _ in range(5))==(0,0,4,3,6),'unsupported audio resource header')
    require(string()=='AudioStreamWAV','not AudioStreamWAV')
    require(take(64)==b'\0'*8+struct.pack('<I',3)+b'\xff'*8+b'\0'*44,'unsupported resource flags')
    require(u32()==len(NAMES) and tuple(string() for _ in NAMES)==NAMES,'unexpected property table')
    require(u32()==0 and u32()==1,'unexpected resource dependencies')
    require(re.fullmatch(r'local://AudioStreamWAV_[a-z0-9]{5}',string()) is not None,'unexpected local resource identifier')
    offset=struct.unpack('<Q',take(8))[0]; require(offset==pos,'invalid resource offset')
    require(string()=='AudioStreamWAV','wrong internal audio type')
    count=u32(); require(count in (4,6),'unsupported audio property count')
    require(u32()==2 and u32()==31,'unexpected PCM property')
    size=u32(); require(0<size<=2*1024*1024 and size%2==0,'invalid PCM size')
    pcm=take(size); require(take(-size%4)==b'\0'*(-size%4),'invalid PCM padding')
    def integer(key,value): require((u32(),u32(),u32())==(key,3,value),'unexpected audio integer property')
    integer(3,1)  # 16-bit PCM
    if count==6:
        integer(4,1); integer(6,size//2)  # forward loop; begin defaults to zero
    integer(7,22050)
    require((u32(),u32())==(9,1) and take(4)==b'RSRC' and pos==len(raw),'unexpected audio resource trailer')
    return {'bytes':size,'pcm_sha256':sha(pcm),'loop':count==6,'sample_rate':22050,'channels':1,'container_sha256':sha(raw)}


def audit(apk, reference, music):
    with zipfile.ZipFile(apk) as z:
        names=z.namelist(); require(len(names)==len(set(names)) and z.testzip() is None,'invalid APK ZIP')
        manifest=json.loads(z.read(PREFIX+'manifest.json'))
        cues=manifest['cues']
        require(manifest['schema']==reference['schema']==1 and reference['sample_rate']==22050,'invalid PCM reference')
        require(set(n for n in names if n.startswith(PREFIX) and n.endswith('.res'))=={PREFIX+k+'.res' for k in cues},'SFX inventory differs')
        rows={}; containers={}; loops=0
        for name,expected in sorted(cues.items()):
            require(re.fullmatch('[a-z0-9_]+',name) is not None,'invalid cue name')
            row=pcm_resource(z.read(PREFIX+name+'.res'))
            require(all(row[k]==expected[k] for k in ('bytes','pcm_sha256','loop')),'packaged PCM or loop differs: '+name)
            rows[name]={k:row[k] for k in ('bytes','pcm_sha256')}; containers[name]=row['container_sha256']; loops+=row['loop']
        identity=sha(json.dumps(rows,sort_keys=True,separators=(',',':')).encode())
        total=sum(row['bytes'] for row in rows.values())
        require(identity==reference['identity_sha256'] and len(rows)==reference['count']==manifest['count']==67 and total==reference['pcm_bytes']==manifest['pcm_bytes'] and loops==manifest['loops']==18,'pinned SFX identity differs')
        require(music['status']=='PASS_ORIGINAL_MUSIC_APK_RESOURCES' and set(music['resources'])=={n+'.wav' for n in WAVS},'invalid original music receipt')
        observed={}
        for name,expected in sorted(music['resources'].items()):
            remap=z.read('assets/assets/audio/v1/'+name+'.import').decode()
            paths=re.findall(r'(?m)^path="res://(\.godot/imported/[^"\r\n]+\.sample)"$',remap)
            require(paths==[expected['native_path']] and re.fullmatch(r'\.godot/imported/'+re.escape(name)+r'-[0-9a-f]{32}\.sample',paths[0]) is not None,'music remap mismatch: '+name)
            row=pcm_resource(z.read('assets/'+paths[0]))
            require(row['bytes']==expected['frames']*2 and row['pcm_sha256']==expected['pcm_sha256'],'packaged original PCM differs: '+name)
            observed[name]=row
        frames=sum(row['bytes']//2 for row in observed.values())
        require(frames==music['pcm_frames']==1528948,'music frame total differs')
    return {'status':'PASS_ACTUAL_PACKAGED_PCM','apk_sha256':sha(apk.read_bytes()),'sfx_count':len(rows),'sfx_pcm_bytes':total,'sfx_loops':loops,'sfx_identity_sha256':identity,'sfx_container_sha256':containers,'music_count':len(observed),'music_pcm_frames':frames,'music':observed,'full_binary_parity_certified':False,'physical_audio_tested':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('--apk',type=Path,required=True); p.add_argument('--sfx-reference',type=Path,required=True); p.add_argument('--music-receipt',type=Path,required=True); p.add_argument('--output',type=Path,required=True); a=p.parse_args()
    result=audit(a.apk,json.loads(a.sfx_reference.read_text()),json.loads(a.music_receipt.read_text()))
    a.output.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n'); print('PASS actual packaged PCM: 67 SFX and 12 original audio resources')
