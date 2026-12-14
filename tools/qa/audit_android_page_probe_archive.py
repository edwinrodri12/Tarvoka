#!/usr/bin/env python3
"""Independently replay complete, instrumented API36 battle recovery evidence.
An archive pass is not hardware or patch-efficacy certification.
"""
import argparse
import hashlib
import io
import json
import math
import re
import zipfile
from pathlib import Path
from PIL import Image

PKG = 'com.edwinrodri12.tarvoka.playableqa'
PREFIX = 'scenario/battle/'
PHASES = ('before_home','before_resume','after_resume','after_frame')
COMMANDS = ('logcat','layers','windows','activities')
FIRST = '1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471'
SECOND = 'fedc1746e38e6ef9d3fbc7adc0c7aa8bd510e7e36bb38e00c7c5265344fbb712'
THIRD = '996cc7b38026758e4c0e84d68345d57d4673ff03dc9d955f9217d02a2e8fcd9c'
SAVES = {'first-auto':FIRST,'first-manual':FIRST,'resume-auto':FIRST,'resume-manual':FIRST,
         'second-auto':SECOND,'second-manual':FIRST,'cold-auto':SECOND,'cold-manual':FIRST,
         'third-auto':THIRD,'third-manual':FIRST}


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def layers(raw):
    """BLAST identities only, no inference from unrelated activity or bounds layers."""
    pattern = r'SurfaceView\['+re.escape(PKG)+r'/[^\]\n]+\]\(BLAST\)#([1-9][0-9]*)\b'
    return sorted(set(int(x) for x in re.findall(pattern,raw)))


def layer_transition(rows):
    need(set(rows)==set(PHASES), 'Incomplete phase layer inventory')
    old, paused, resumed, final = (rows[p] for p in PHASES)
    return (len(old)==1 and not paused and len(resumed)==1 and resumed==final and old!=resumed)


def png(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=='PNG' and im.size==(2280,1080),'Invalid physical PNG')
        rgb=im.convert('RGB')
        return dict(sha256=sha(raw),black=rgb.getextrema()==((0,0),(0,0),(0,0)))


def audit(path, archive_pin, apk_pin, dwell):
    need(re.fullmatch(r'[0-9a-f]{64}',archive_pin) and re.fullmatch(r'[0-9a-f]{64}',apk_pin),'Invalid pins')
    need(type(dwell) is int and dwell in (3,15),'Invalid requested dwell')
    need(path.stat().st_size<=256*1024**2,'Oversized archive')
    need(sha(path.read_bytes())==archive_pin,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and len(names)<=1024 and sum(i.file_size for i in z.infolist())<=512*1024**2,'Invalid archive inventory')
        need(all(not n.startswith('/') and '\\' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names),'Unsafe archive path')
        need(z.testzip() is None,'Archive CRC failure')
        def read(name):
            entry=z.getinfo(PREFIX+name)
            need(entry.file_size<=64*1024**2,'Oversized evidence member')
            return z.read(entry)
        def obj(name):return json.loads(read(name))
        receipt=obj('active-battle-receipt.json')
        need(receipt['schema']==2 and receipt['status']=='PASS' and receipt['apk_sha256']==apk_pin and receipt['physical_phone'] is False,'Missing exact battle PASS')
        pid,cold=receipt['original_pid'],receipt['cold_pid']
        need(all(isinstance(x,str) and re.fullmatch(r'[1-9][0-9]*',x) for x in (pid,cold)) and pid!=cold,'Invalid process transition')
        trial=receipt['page_size_trial']; before=obj('page-device-before.json'); after=obj('page-device-after.json')
        need(before==after==trial['before']==trial['after'],'Device changed')
        need(before['sdk']=='36' and before['page_size']=='4096' and before['machine']=='x86_64' and before['boot']=='1' and '1' in before['qemu'] and before['abis64'].split(',')[0]=='x86_64','Wrong device')
        installed=obj('page-installed-before.json')
        need(installed==obj('page-installed-after.json')==trial['installed'] and installed['package']==PKG and installed['primary_abi']=='x86_64' and installed['installed_apk_sha256']==apk_pin,'Wrong installed candidate')
        elapsed=obj('probe-dwell.json')
        need(elapsed==receipt['background_probe'] and elapsed['requested_seconds']==dwell and elapsed['original_pid']==pid and type(elapsed['observed_minimum_seconds']) in (int,float) and math.isfinite(elapsed['observed_minimum_seconds']) and elapsed['observed_minimum_seconds']>=dwell,'Invalid dwell receipt')
        phase_layers={}; verified=0
        for phase in PHASES:
            row=obj('probe-'+phase+'.json')
            need(set(row)==set(COMMANDS),'Incomplete phase receipt')
            for command in COMMANDS:
                raw=read('probe-'+phase+'-'+command+'.txt'); item=row[command]
                need(item['status']=='OK' and sha(raw)==item['sha256'] and bool(raw.strip()),'Diagnostic missing or changed: '+phase+'/'+command)
                verified+=1
                if command=='layers':phase_layers[phase]=layers(raw.decode('utf-8'))
        saved={k:sha(read(k+'.json')) for k in SAVES}
        need(saved==SAVES,'Save state differs from certified reference')
        need(receipt['saves']=={'first':FIRST,'manual':FIRST,'second':SECOND,'third':THIRD},'Save receipt mismatch')
        need(receipt['checkpoints']=={k:v for k,v in SAVES.items() if k not in ('first-auto','first-manual','second-auto','third-auto')},'Checkpoint receipt mismatch')
        frames={}
        for stage in ('battle-saved','battle-resumed'):
            rows=obj(stage+'-trace.json')
            need(2<=len(rows)<=25 and all(r['pid']==pid and r['file']==f'{stage}-attempt-{i:02d}.png' for i,r in enumerate(rows,1)),'Trace PID or sequence mismatch')
            need(all(r['status']=='READY' for r in rows[-2:]),'Missing two accepted frames')
            for r in rows[-2:]:
                frame=png(read(r['file']))
                need(not frame['black'] and frame['sha256']==r['evidence']['sha256'] and (r['evidence']['width'],r['evidence']['height'])==(2280,1080),'Accepted frame mismatch')
            final=png(read(stage+'.png'))
            need(final==frame,'Final frame differs from trace')
            frames[stage]=final['sha256']
        return dict(status='PASS',archive_sha256=archive_pin,apk_sha256=apk_pin,original_pid=pid,cold_pid=cold,
                    diagnostic_hashes=verified,save_hashes=len(saved),dwell=elapsed,blast_layers=phase_layers,
                    observed_layer_recreation=layer_transition(phase_layers),frame_sha256=frames,
                    exact_restored_frame=frames['battle-saved']==frames['battle-resumed'],
                    scope='Archived experimental PASS only; no causal or hardware certification')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path);p.add_argument('--archive-sha256',required=True);p.add_argument('--apk-sha256',required=True);p.add_argument('--dwell',required=True,type=int)
    a=p.parse_args();print(json.dumps(audit(a.archive,a.archive_sha256,a.apk_sha256,a.dwell),indent=2))


if __name__=='__main__':main()
