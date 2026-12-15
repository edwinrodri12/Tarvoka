#!/usr/bin/env python3
"""Offline replay of immutable Android sound touch evidence; no emulator writes."""
import argparse
import copy
import hashlib
import json
import math
import re
from pathlib import Path
from PIL import Image, ImageChops
from android_api36_audio_touch import load_reference, parse_config, point, PROTECTED, STEPS, PHYSICAL, FIELDS
from android_battle_focus import validate as validate_focus
from android_battle_startup import validate_startup
import android_nav_visible_guard as nav
from android_api36_audio_safety import verify_window, verify_action

PKG = 'com.edwinrodri12.tarvoka.playableqa'
SOURCE = '679469dcbda69d2283c9caacd43c99ef975d5963'
APK_NAME = 'TARVOKA-playable-emulator-qa.apk'
EXPECTED_TAPS = [
    ('initial-settings','settings'), ('initial-sound','sound'),
    *[(stage,control) for name,_ in STEPS for stage,control in [(name+'-draft',name),(name+'-apply','apply')]], ('back-before-cold','back'),
    ('persisted-before-cold-settings','settings'), ('persisted-before-cold-sound','sound'),
    ('persisted-after-cold-settings','settings'), ('persisted-after-cold-sound','sound')]


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(root, name):
    return json.loads((root/name).read_text())


def png(path):
    with Image.open(path) as im:
        require(im.format=='PNG' and im.size==PHYSICAL,'invalid screen: '+path.name)
        im.verify()


def delta(a,b,box):
    region=tuple(round(n*PHYSICAL[i%2]) for i,n in enumerate(box))
    with Image.open(a) as im1, Image.open(b) as im2:
        x=im1.convert('RGB').crop(region)
        y=im2.convert('RGB').crop(region)
        diff=ImageChops.difference(x,y)
        return sum(max(rgb)>=24 for rgb in diff.getdata())/(diff.width*diff.height)


def replay(apk_root, reference, trial, receipt=None, *, source=SOURCE, apk_name=APK_NAME):
    require(source==SOURCE,'invalid source identity')
    require(apk_name==APK_NAME,'invalid APK name')
    receipt=read(trial,'receipt.json') if receipt is None else receipt
    ref=reference/'reference.json'
    apk=apk_root/apk_name
    require((apk_root/'source-commit.txt').read_text().strip()==source and
            (reference/'source-commit.txt').read_text().strip()==source,'wrong source')
    require(receipt['status']=='PASS' and receipt['physical_device'] is False and
            receipt['audio_output_tested'] is False and receipt['safe_navigation'] is True and receipt['scroll_certified'] is False,'incorrect scope')
    require(receipt['apk_sha256']==sha(apk) and receipt['reference_sha256']==sha(ref),'wrong immutable input')
    require((apk_root/'apk.sha256').read_text().split()==[sha(apk),apk_name],'APK receipt mismatch')
    require((reference/'reference.sha256').read_text().split()==[sha(ref),'reference.json'],'reference receipt mismatch')
    rects=load_reference(ref)
    original,cold=receipt['original_pid'],receipt['cold_pid']
    require(all(isinstance(x,str) and re.fullmatch(r'[1-9][0-9]*',x) for x in (original,cold)) and original!=cold,'wrong restart identity')
    device=read(trial,'device.json')
    require('1' in device['qemu'] and 'x86_64' in device['abis'].split(',') and
            device['sdk']=='36' and device['navigation_mode']=='2' and device['page_size']=='4096' and 'package:'+PKG not in device['initial_packages'].splitlines(),'wrong emulator boundary')
    require('Success' in (trial/'install.txt').read_text().splitlines() and
            (trial/'launcher.txt').read_text().strip().startswith(PKG+'/'),'wrong install evidence')
    startup=trial/'startup-preflight.json'
    require(receipt['startup_sha256']==sha(startup),'wrong startup digest')
    validate_startup(read(trial,'startup-preflight.json'),PKG)
    waits=read(trial,'sound-startup-wait.json')
    require(len(waits)==1 and waits[0]['requested_seconds']==60 and waits[0]['actual_seconds']==120 and
            waits[0]['status']=='returned' and waits[0]['stdout'].splitlines()[-1]=='All broadcast queues are idle!',
            'startup wait receipt mismatch')
    for stage,pid in [('initial',original),('cold',cold)]:
        require((trial/(stage+'-pid.txt')).read_text().strip()==pid and
                'Status: ok' in (trial/(stage+'-launch.txt')).read_text().splitlines(),'launch PID mismatch')
    require(set(p.name for p in trial.glob('*-tap.json'))=={stage+'-tap.json' for stage,_ in EXPECTED_TAPS},'tap inventory mismatch')
    focus_count=0
    for stage,control in EXPECTED_TAPS:
        pid=cold if stage.startswith('persisted-after-cold') else original
        raw=read(trial,stage+'-tap.json')
        require(raw=={'control':control,'physical':list(point(rects,control)),'pid':pid},'tap identity mismatch: '+stage)
        dispatch=read(trial,'focus-'+stage+'-dispatch.json')
        validate_focus(dispatch,pid,PKG)
        verify_action(dispatch,raw,rects,nav.check)
        focus_count+=1
        for phase in ['pre','post']:
            png(trial/(stage+'-'+phase+'.png'))
            for edge in ['before','after']:
                sample=read(trial,'focus-'+stage+'-'+phase+'-'+edge+'.json')
                validate_focus(sample,pid,PKG)
                verify_window(sample,nav.bars)
                focus_count+=1
    config_hashes={}
    draft_hashes={}
    previous=None
    for control,values in STEPS:
        marker=read(trial,control+'-draft-profile.json')
        draft=trial/(control+'-draft.cfg')
        require(marker=={'present':previous is not None,'sha256':None if previous is None else sha(previous)},'draft receipt mismatch '+control)
        require(draft.exists()==(previous is not None),'draft presence mismatch '+control)
        if previous is not None:
            require(draft.read_bytes()==previous.read_bytes(),'draft changed previous committed bytes')
        draft_hashes[control]=marker['sha256']
        validate_focus(read(trial,'focus-'+control+'-draft-config.json'),original,PKG)
        focus_count+=1
        key=control.rsplit('_',1)[0]
        first=trial/(control+'-draft-pre.png')
        second=trial/(control+'-draft-post.png')
        require(delta(first,second,rects[key+'_label'])>.003,'draft label never changed')
        require(all(delta(first,second,rects[k+'_label'])<=.04 for k in FIELDS if k!=key),'draft changed unrelated visible label')
        p=trial/(control+'.cfg')
        require(parse_config(p.read_bytes())==values,'persisted slider mismatch')
        config_hashes[control]=sha(p)
        previous=p
        validate_focus(read(trial,'focus-'+control+'-config.json'),original,PKG)
        focus_count+=1
    require(receipt['config_sha256']==config_hashes and receipt['draft_previous_sha256']==draft_hashes and receipt['persisted_levels']==list(STEPS[-1][1]),'configuration summary mismatch')
    for stage,pid in [('persisted-before-cold',original),('persisted-after-cold',cold)]:
        require(parse_config((trial/(stage+'.cfg')).read_bytes())==STEPS[-1][1],'restart preference mismatch')
        validate_focus(read(trial,'focus-'+stage+'-config.json'),pid,PKG)
        focus_count+=1
    require((trial/'persisted-before-cold.cfg').read_bytes()==(trial/'persisted-after-cold.cfg').read_bytes()==
            (trial/(STEPS[-1][0]+'.cfg')).read_bytes(),'cold restart altered profile bytes')
    baseline=read(trial,'baseline-protected.json')
    require(set(baseline)==set(PROTECTED) and all(v is None or isinstance(v,str) and re.fullmatch('[0-9a-f]{64}',v) for v in baseline.values()),'invalid protected inventory')
    require(receipt['protected']==baseline,'protected state summary mismatch')
    protected_stages=['baseline','open',*[stage for x,_ in STEPS for stage in [x+'-draft',x]],'cold']
    require(set(p.name for p in trial.glob('*-protected.json'))=={x+'-protected.json' for x in protected_stages},'protected inventory mismatch')
    require(all(read(trial,x+'-protected.json')==baseline for x in protected_stages),'protected state changed')
    def panel(stage,pid):
        prefix=stage+'-sound-panel-'
        files=sorted(trial.glob(prefix+'*.png'))
        require(2<=len(files)<=10 and [p.name for p in files]==[prefix+f'{i:02d}.png' for i in range(1,len(files)+1)],'panel frame inventory')
        for p in files[-2:]:
            png(p)
            for edge in ['before','after']:
                sample=read(trial,'focus-'+p.stem+'-'+edge+'.json')
                validate_focus(sample,pid,PKG)
                verify_window(sample,nav.bars)
        return files[-1]
    initial=panel('initial',original)
    before=panel('persisted-before-cold',original)
    after=panel('persisted-after-cold',cold)
    require(all(delta(initial,before,rects[k+'_label'])>.003 for k in FIELDS),'labels never changed')
    observed={k:delta(before,after,rects[k]) for k in rects if k.endswith(('_slider','_label'))}
    require(set(observed)==set(receipt['cold_visual_delta']) and max(observed.values())<=.04 and
            all(math.isclose(v,receipt['cold_visual_delta'][k],rel_tol=0,abs_tol=1e-12) for k,v in observed.items()),'cold visual delta mismatch')
    events=(trial/'events.txt').read_text()
    require(not any(PKG in line and re.search(r'am_crash|am_anr',line) for line in events.splitlines()),'runtime event failure')
    for pid in [original,cold]:
        require(not re.search(r'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script',(trial/f'logcat-{pid}.txt').read_text(),re.I),'runtime log failure')
    return {'status':'PASS_IMMUTABLE_API36_SAFE_AUDIO_TOUCH_ONLY','source_commit':source,'apk_sha256':sha(apk),'reference_sha256':sha(ref),
            'taps':len(EXPECTED_TAPS),'validated_focus_samples':focus_count+12,'persisted_steps':len(STEPS),'draft_proofs':len(draft_hashes),
            'protected_paths':len(PROTECTED),'cold_visual_delta':observed,'startup_samples':len(read(trial,'startup-preflight.json')['samples']),
            'physical_device':False,'audio_output_tested':False,'safe_navigation':True,'scroll_certified':False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk',type=Path);p.add_argument('reference',type=Path);p.add_argument('trial',type=Path)
    p.add_argument('--source-commit',default=SOURCE)
    p.add_argument('--apk-name',default=APK_NAME,choices=[APK_NAME])
    a=p.parse_args()
    identity=dict(source=a.source_commit,apk_name=a.apk_name)
    result=replay(a.apk,a.reference,a.trial,**identity)
    original=read(a.trial,'receipt.json')
    mutations={'apk_sha256':'0'*64,'reference_sha256':'0'*64,'startup_sha256':'0'*64,
               'physical_device':True,'audio_output_tested':True,'cold_pid':original['original_pid'],
               'safe_navigation':False,'scroll_certified':True,'persisted_levels':[0,100],'config_sha256':{},'draft_previous_sha256':{},'cold_visual_delta':{},'protected':{}}
    rejected=0
    for key,value in mutations.items():
        changed=copy.deepcopy(original)
        changed[key]=value
        try:
            replay(a.apk,a.reference,a.trial,changed,**identity)
        except (ValueError,KeyError):
            rejected+=1
        else:
            raise AssertionError('mutation accepted: '+key)
    result['rejected_mutations']=rejected
    print(json.dumps(result,indent=2,sort_keys=True))


if __name__=='__main__':
    main()
