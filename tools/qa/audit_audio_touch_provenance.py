#!/usr/bin/env python3
"""Cross-check three immutable audio QA artifacts; not a new device test."""
import argparse
import configparser
import hashlib
import io
import json
from pathlib import Path
import zipfile
from PIL import Image, ImageChops

SOURCE='b30e03c0fb6d9a85ef1bc30c33ca6fc166f22743'
APK='f339195e00c12d7c6d928b5f4b0a235f4062e14f224049013cd3fd0dbdf791d9'
REF='6222f7ae1cf42cb4295ff75a481bce1c4d3d70e030c9a77685036cb7886ee103'
PINS=('eb2d3de4e8181e1490dc8ccd71e48678cf3653d8703d04aedba1520b32c8b8c8',
      'f4f6c470b40fcfe47f8dd29867df9d0cc866c70d3651b0006d15f9a7c8104fde',
      '95c7a7188c235a98e8b95f0e3a885f3d0b10cfa7c6bd04d8b0bff711280cdffc')
FIELDS=('master','music','effects','ambience')
STEPS=('master_low','music_high','effects_low','ambience_high','master_high','music_low','effects_high','ambience_low')
PROTECTED={f'tarvoka_{stem}{ext}{suffix}':None for stem,ext in (
    ('audio_v1','.cfg'),('sfx_v1','.cfg'),('display_preferences_v1','.cfg'),
    ('autosave_v1','.json'),('battle_v1','.json')) for suffix in ('','.bak','.tmp')}


def require(ok,msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def archive(path,digest):
    raw=Path(path).read_bytes()
    require(sha(raw)==digest,'Archive digest')
    z=zipfile.ZipFile(io.BytesIO(raw))
    require(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None,'Archive integrity')
    return z


def config(raw):
    c=configparser.ConfigParser(interpolation=None,strict=True)
    c.read_string(raw.decode())
    require(c.sections()==['audio'] and set(c['audio'])==set(FIELDS)|{'version'} and c['audio']['version']=='2','Profile schema')
    values={k:int(c['audio'][k]) for k in FIELDS}
    require(all(0<=v<=100 for v in values.values()),'Profile range')
    return values


def verify(a,b,t):
    require(a.read('source-commit.txt').decode().strip()==b.read('source-commit.txt').decode().strip()==SOURCE,'Source identity')
    raw=a.read('TARVOKA-unified-audio-emulator.apk')
    require(sha(raw)==APK,'APK digest')
    with zipfile.ZipFile(io.BytesIO(raw)) as apk:
        require(len(apk.namelist())==len(set(apk.namelist())) and apk.testzip() is None,'APK integrity')
    require(sha(b.read('reference.json'))==REF,'Reference digest')
    ref=json.loads(b.read('reference.json'))
    launch=json.loads(t.read('launch.json'))
    require(launch['source_commit']==SOURCE and launch['apk']['zip_sha256']==PINS[0] and launch['reference']['zip_sha256']==PINS[1],'Launch link')
    get=lambda name: json.loads(t.read('trial/'+name+'.json'))
    r=get('receipt'); replay=json.loads(t.read('replay.json'))
    require(r['status']=='PASS' and replay['status']=='PASS_IMMUTABLE_ANDROID_TOUCH_ONLY','Receipt status')
    require(r['apk_sha256']==replay['apk_sha256']==APK and r['reference_sha256']==replay['reference_sha256']==REF,'Receipt identity')
    require(get('device')['sdk']=='33' and get('device')['abis']=='x86_64','Device scope')
    require(r['original_pid']!=r['cold_pid'] and r['physical_device'] is False and r['audio_output_tested'] is False,'Runtime scope')
    require(r['protected']==PROTECTED,'Protected baseline')
    protected_files=[n for n in t.namelist() if n.endswith('-protected.json')]
    require(len(protected_files)>=19 and all(json.loads(t.read(n))==PROTECTED for n in protected_files),'Protected paths changed')
    before={'master':75,'music':45,'effects':80,'ambience':65}
    previous=None; rows=[]
    for step in STEPS:
        p='trial/'+step
        cfg=t.read(p+'.cfg'); current=config(cfg)
        key,level=step.rsplit('_',1)
        expected=dict(before); expected[key]=0 if level=='low' else 100
        require(current==expected and sha(cfg)==r['config_sha256'][step],'Unexpected commit: '+step)
        draft=get(step+'-draft-profile')
        expected_hash=sha(previous) if previous is not None else None
        require(draft=={'present':previous is not None,'sha256':expected_hash} and r['draft_previous_sha256'][step]==expected_hash,'Draft changed committed data: '+step)
        if previous is not None:
            require(t.read(p+'-draft.cfg')==previous,'Draft file changed: '+step)
        rows.append({'step':step,'levels':current,'sha256':sha(cfg)})
        before,previous=current,cfg
    require(t.read('trial/persisted-before-cold.cfg')==t.read('trial/persisted-after-cold.cfg')==previous,'Cold profile changed')
    taps=[n for n in t.namelist() if n.endswith('-tap.json')]
    require(len(taps)==23,'Tap count')
    rects=ref['rects']; require(ref['physical']==[2280,1080] and ref['canvas']==[1520,720],'Reference canvas')
    for n in taps:
        tap=json.loads(t.read(n)); key=tap['control']
        if key not in rects:
            key=key.rsplit('_',1)[0]+'_slider'
        x,y=tap['physical']; l,top,right,bottom=rects[key]
        require(l*2280<=x<=right*2280 and top*1080<=y<=bottom*1080,'Tap outside native rectangle')
        require(tap['pid']==(r['cold_pid'] if 'persisted-after-cold' in n else r['original_pid']),'Tap PID')
    pngs=[n for n in t.namelist() if n.endswith('.png')]
    require(len(pngs)==70,'PNG inventory')
    for n in pngs:
        with Image.open(io.BytesIO(t.read(n))) as im:
            require(im.size==(2280,1080) and im.format=='PNG','PNG geometry')
            im.load()
    def image(phase):
        return Image.open(io.BytesIO(t.read('trial/persisted-'+phase+'-cold-sound-panel-02.png'))).convert('RGB')
    first,second=image('before'),image('after'); crops={}
    for key,rect in rects.items():
        if not key.endswith(('_label','_slider')):
            continue
        box=tuple(round(v*[2280,1080][i%2]) for i,v in enumerate(rect))
        diff=ImageChops.difference(first.crop(box),second.crop(box))
        maximum=max(hi for lo,hi in diff.getextrema())
        changed=sum(max(p)>0 for p in diff.getdata())
        require(maximum<=1,'Cold crop differs by more than one RGB level: '+key)
        crops[key]={'changed_pixels':changed,'max_channel_delta':maximum}
    require(len(crops)==8,'Crop count')
    return {'status':'PASS','apk':APK,'source':SOURCE,'sdk':33,'commit_steps':rows,'taps':len(taps),
            'protected_snapshots':len(protected_files),'protected_paths':len(PROTECTED),'pngs':len(pngs),'cold_crops':crops,
            'new_device_test':False,'audio_output_tested':False,'production_approved':False}


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archives',nargs=3);args=p.parse_args()
    with archive(args.archives[0],PINS[0]) as a, archive(args.archives[1],PINS[1]) as b, archive(args.archives[2],PINS[2]) as t:
        print(json.dumps(verify(a,b,t),indent=2))


if __name__=='__main__':
    main()
