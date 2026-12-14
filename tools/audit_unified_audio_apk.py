#!/usr/bin/env python3
"""Verify the exact original music WAV inventory and native imported APK bytes."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import wave
import zipfile

ROOT = 'assets/audio/v1/'
EXPECTED = {
    'attack.wav':'07cc867dec32c253624de6514f69a3ad8c796cea',
    'battle_loop.wav':'dbca5e752e8f4a1c165041be3e1018c0be6e3b4b',
    'campaign_loop.wav':'d35936f50aa78594f84468c823579fa3dce51090',
    'defeat.wav':'47e092f065d9edc2f0cc70af2660040f0b4a6a00',
    'impact.wav':'be10ae390c4e4fde66e0b72c720e9ebdf5ed3af0',
    'menu_loop.wav':'2ec63dc60ccc43fcfbd4ca327f3fb1478995d378',
    'move.wav':'2beeff7f7a3e6f591bb3e12e4cd2fbae502f2abf',
    'turn.wav':'1219ab0c82d6d4db4cee081fee71ea39c06e43cd',
    'ui_accept.wav':'0749ba5057c3686c4ca7f75e6ead3cd30d127425',
    'ui_cancel.wav':'66a965ad75e01cb91a99057ba751a1dcc77f6d0b',
    'ui_denied.wav':'69597e3247d0c78fc95d75e4a7ee6139eab5d9dc',
    'victory.wav':'3c01f31078e177000923ec167a1cace350f854de',
}


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()


def remap(raw, name):
    text=raw.decode('utf-8')
    section=text.split('[remap]',1)
    require(len(section)==2,'missing remap '+name)
    row=section[1].split('\n[',1)[0]
    require(re.search(r'(?m)^importer="wav"$',row) and re.search(r'(?m)^type="AudioStreamWAV"$',row),'wrong native resource type '+name)
    paths=re.findall(r'(?m)^path="(res://\.godot/imported/[^"\r\n]+\.sample)"$',row)
    require(len(paths)==1,'ambiguous WAV path '+name)
    path=paths[0][6:]
    require(re.fullmatch(r'\.godot/imported/'+re.escape(name)+r'-[0-9a-f]{32}\.sample',path),'wrong WAV import path '+name)
    return path


def audit(project, apk, output):
    folder=project/ROOT
    require({p.name for p in folder.glob('*.wav')}==set(EXPECTED),'original WAV inventory differs')
    rows={}
    paths=set()
    with zipfile.ZipFile(apk) as z:
        names=z.namelist()
        require(len(names)==len(set(names)) and z.testzip() is None,'invalid APK ZIP')
        actual={n[len('assets/'+ROOT):] for n in names if n.startswith('assets/'+ROOT) and n.endswith('.wav.import')}
        require(actual=={name+'.import' for name in EXPECTED},'APK WAV remap inventory differs')
        for name,pin in sorted(EXPECTED.items()):
            raw=(folder/name).read_bytes()
            require(blob(raw)==pin,'original WAV blob differs '+name)
            with wave.open(str(folder/name),'rb') as w:
                require((w.getnchannels(),w.getsampwidth(),w.getframerate(),w.getcomptype())==(1,2,22050,'NONE'),'original WAV format differs '+name)
                frames=w.getnframes()
                pcm=w.readframes(frames)
            require(frames>0 and len(pcm)==frames*2,'invalid PCM '+name)
            local=(folder/(name+'.import')).read_bytes()
            packaged=z.read('assets/'+ROOT+name+'.import')
            a,b=remap(local,name),remap(packaged,name)
            require(a==b and a not in paths,'remap identity differs '+name)
            paths.add(a)
            native=(project/a).read_bytes()
            actual_bytes=z.read('assets/'+a)
            require(native[:4] in (b'RSRC',b'RSCC') and native==actual_bytes,'native imported audio differs '+name)
            rows[name]={'original_git_blob':pin,'original_sha256':sha(raw),'pcm_sha256':sha(pcm),'frames':frames,
                        'native_path':a,'native_bytes':len(native),'native_sha256':sha(native)}
    result={'status':'PASS_ORIGINAL_MUSIC_APK_RESOURCES','count':len(rows),'pcm_frames':sum(x['frames'] for x in rows.values()),'resources':rows,'apk_sha256':sha(apk.read_bytes())}
    output.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print('PASS packaged original music/audio: %d exact imported native resources, %d PCM frames'%(len(rows),result['pcm_frames']))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--project',type=Path,default=Path('.'))
    p.add_argument('--apk',type=Path,required=True)
    p.add_argument('--output',type=Path,required=True)
    a=p.parse_args()
    audit(a.project,a.apk,a.output)
