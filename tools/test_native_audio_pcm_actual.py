#!/usr/bin/env python3
"""Adversarially mutate a disposable copy of an exact APK, never its original."""
import argparse
import json
from pathlib import Path
import struct
import tempfile
import zipfile
from audit_native_audio_pcm import audit, pcm_resource, PREFIX, sha


def flip_pcm(raw, size):
    signature=struct.pack('<III',2,31,size)
    pos=raw.index(signature)+len(signature)
    return raw[:pos]+bytes([raw[pos]^1])+raw[pos+1:]


def run(apk, reference, music):
    original=sha(apk.read_bytes())
    audit(apk,reference,music)
    with zipfile.ZipFile(apk) as z:
        manifest=json.loads(z.read(PREFIX+'manifest.json'))
        cue='airframe_crash'; target=PREFIX+cue+'.res'; raw=z.read(target)
        bad=flip_pcm(raw,manifest['cues'][cue]['bytes'])
        manifest['cues'][cue]['pcm_sha256']=pcm_resource(bad)['pcm_sha256']
        music_row=music['resources']['attack.wav']; mp='assets/'+music_row['native_path']
        bad_music=flip_pcm(z.read(mp),music_row['frames']*2)
        rate=raw.replace(struct.pack('<III',7,3,22050),struct.pack('<III',7,3,44100),1)
        loopname='rain'; lp=PREFIX+loopname+'.res'; lr=z.read(lp)
        end=manifest['cues'][loopname]['bytes']//2
        wrongloop=lr.replace(struct.pack('<III',6,3,end),struct.pack('<III',6,3,end-1),1)
        cases=[('actual PCM tamper',{target:bad},'packaged PCM or loop differs'),
               ('PCM and manifest tamper',{target:bad,PREFIX+'manifest.json':json.dumps(manifest).encode()},'pinned SFX identity differs'),
               ('original music PCM tamper',{mp:bad_music},'packaged original PCM differs'),
               ('sample rate tamper',{target:rate},'unexpected audio integer property'),
               ('loop end tamper',{lp:wrongloop},'unexpected audio integer property')]
        with tempfile.TemporaryDirectory() as temp:
            out=Path(temp)/'mutated.apk'
            for label,changes,message in cases:
                if not all(z.read(n)!=b for n,b in changes.items()):
                    raise AssertionError('mutation did not change bytes: '+label)
                with zipfile.ZipFile(out,'w',compression=zipfile.ZIP_STORED) as w:
                    for n in z.namelist():
                        w.writestr(n,changes[n] if n in changes else z.read(n))
                try:
                    audit(out,reference,music)
                except ValueError as error:
                    if message not in str(error):
                        raise AssertionError('unexpected rejection: '+label) from error
                    print('REJECTED',label,':',error)
                else:
                    raise AssertionError('accepted '+label)
    if sha(apk.read_bytes())!=original:
        raise AssertionError('original APK changed')
    print('PASS 5/5 actual APK mutations rejected; original untouched')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--apk',type=Path,required=True); p.add_argument('--sfx-reference',type=Path,required=True); p.add_argument('--music-receipt',type=Path,required=True); a=p.parse_args()
    run(a.apk,json.loads(a.sfx_reference.read_text()),json.loads(a.music_receipt.read_text()))
