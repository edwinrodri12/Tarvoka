#!/usr/bin/env python3
"""Independent channel-wise validation of the archived V32 Master captures."""
from array import array
import hashlib
import json
import math
import sys
import tarfile
import zipfile

PREFIX='joint-audio-evidence/'
SCENARIOS={'idle':(0,100,True),'single_tank':(1,100,False),'eight_explosion_default':(8,80,False),'eight_explosion_max':(8,100,False),'eight_tank_max':(8,100,False),'eight_cannon_max_request':(8,100,False),'two_pools_tank':(16,100,False),'staggered_explosion':(8,100,False),'mixed_with_rain':(8,100,False),'muted':(0,0,True),'restored_idle':(0,100,True)}


def require(ok,message):
    if not ok:raise ValueError(message)


def metrics(raw, native, independent):
    name=native['name']; voices,effects,quiet=SCENARIOS[name]
    rate,count=native['rate'],native['frames']
    require(type(rate) is int and type(count) is int and 22050<=rate<=192000 and int(rate*(.45 if quiet else 1.8)*.65)<=count<=4*rate and len(raw)==8*count,'invalid frame/rate: '+name)
    require((native['requested_voices'],native['effects_percent'],native['quiet'])==(voices,effects,quiet),'wrong scenario: '+name)
    require(all(independent[k]==v for k,v in native.items()),'native/independent receipt differs: '+name)
    require(hashlib.sha256(raw).hexdigest()==independent['sha256'],'capture digest differs: '+name)
    data=array('f');data.frombytes(raw)
    if sys.byteorder!='little':data.byteswap()
    out={}
    for label,offset in [('left',0),('right',1)]:
        samples=data[offset::2]
        require(len(samples)==count and all(math.isfinite(x) for x in samples),'nonfinite channel: '+name)
        peak=max(map(abs,samples));rms=math.sqrt(math.fsum(x*x for x in samples)/count)
        near=sum(abs(x)>=.999 for x in samples);over=sum(abs(x)>1 for x in samples)
        require(not near and not over and peak<=.90,'headroom: '+name+' '+label)
        require(peak<=.0001 if quiet else peak>=.01 and rms>=.0003,'channel silence/signal: '+name+' '+label)
        out[label]={'peak':peak,'rms':rms,'near_fullscale_samples':near,'overrange_samples':over}
    require(math.isclose(max(v['peak'] for v in out.values()),native['peak'],abs_tol=1e-7) and math.isclose(math.sqrt(sum(v['rms']**2 for v in out.values())/2),native['rms'],abs_tol=1e-7),'channel statistics differ: '+name)
    require(native['near_fullscale_frames']==native['overrange_frames']==0,'clipping receipt: '+name)
    return {'name':name,'rate':rate,'frames':count,'channels':out,'max_lr_difference':max(abs(l-r) for l,r in zip(data[::2],data[1::2]))}


def replay(archive):
    wanted={f'receipts/headroom_{name}.f32le' for name in SCENARIOS}|{'receipts/headroom.json','receipts/headroom-independent.json'}
    found={}
    with zipfile.ZipFile(archive) as z,z.open(PREFIX+'extended-raw-evidence.tar') as stream,tarfile.open(fileobj=stream,mode='r|') as tar:
        for entry in tar:
            if entry.name not in wanted:continue
            require(entry.isfile() and entry.name not in found and 0<entry.size<=8*192000*4,'invalid capture member')
            found[entry.name]=tar.extractfile(entry).read()
    require(set(found)==wanted,'incomplete stereo capture inventory')
    native=json.loads(found.pop('receipts/headroom.json'));independent=json.loads(found.pop('receipts/headroom-independent.json'))
    require(native['schema']==1 and native['failures']==0 and independent['status']=='PASS_CAPTURE_INTEGRITY','failed capture report')
    require([r['name'] for r in native['windows']]==[r['name'] for r in independent['windows']]==list(SCENARIOS),'wrong capture order')
    windows=[metrics(found[f"receipts/headroom_{row['name']}.f32le"],row,proof) for row,proof in zip(native['windows'],independent['windows'])]
    require(len({r['rate'] for r in windows})==1,'sample rate changed')
    return {'status':'PASS_BOTH_CHANNELS_DIGITAL_ONLY','windows':windows,'frames':sum(r['frames'] for r in windows),'peak':max(v['peak'] for r in windows for v in r['channels'].values()),'max_lr_difference':max(r['max_lr_difference'] for r in windows),'release_approved':False}
