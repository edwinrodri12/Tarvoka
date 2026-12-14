#!/usr/bin/env python3
"""Independent consistency replay of the archived Android sound touch trial.

Checks original captured files, not only a PASS receipt. This is evidence
consistency, not cryptographic device attestation or physical audio output.
"""
import argparse
import json
from pathlib import Path
import re
from PIL import Image
from android_sound_touch_trial import (PHYSICAL, PROTECTED, STEPS, crop_delta,
                                        load_reference, parse_config, point, require, sha)
from android_battle_focus import validate as validate_focus
from android_battle_startup import validate_startup
from check_android_menu_identity import check, scores, MIN_DICE

PACKAGE = 'com.edwinrodri12.tarvoka.playableqa'
NAVIGATION = ('initial', 'persisted-before-cold', 'persisted-after-cold')


def read(path):
    return json.loads(path.read_text())


def audit(apk, reference, root):
    rects = load_reference(reference)
    raw = read(root/'receipt.json')
    original = (root/'initial-pid.txt').read_text().strip()
    cold = (root/'cold-pid.txt').read_text().strip()
    require(all(re.fullmatch(r'[1-9][0-9]*', p) for p in (original,cold)) and original != cold,
            'Invalid cold process identity')
    require(raw['status'] == 'PASS' and raw['physical_device'] is False and raw['audio_output_tested'] is False,
            'Invalid scope or receipt status')
    require(raw['apk_sha256'] == sha(apk.read_bytes()) and raw['reference_sha256'] == sha(reference.read_bytes()),
            'Immutable APK/reference mismatch')
    require(raw['original_pid'] == original and raw['cold_pid'] == cold, 'Receipt PID mismatch')
    dev = read(root/'device.json')
    require('1' in dev['qemu'] and 'x86_64' in dev['abis'].split(',') and dev['sdk']=='33'
            and 'package:'+PACKAGE not in dev['initial_packages'].splitlines(), 'Unexpected emulator/profile')
    require('Success' in (root/'install.txt').read_text().splitlines()
            and (root/'launcher.txt').read_text().strip().startswith(PACKAGE+'/'), 'Install identity mismatch')
    validate_startup(read(root/'startup-preflight.json'), PACKAGE)
    for stage in ('initial','cold'):
        require('Status: ok' in (root/(stage+'-launch.txt')).read_text().splitlines(), 'Launch status mismatch')

    def pid_for(name):
        return cold if name.startswith(('cold-home','persisted-after-cold')) else original

    focus_count = 0
    def focus(directory,name,pid):
        nonlocal focus_count
        validate_focus(read(directory/name),pid,PACKAGE)
        focus_count += 1

    # The exact final two accepted Home screenshots must agree with the
    # trace, actual PNG hashes, independent identity masks and sampled PID.
    for directory,stage,pid in ((root,'launch',original),(root,'cold-home',cold),
                                (root/'reopen-home','launch',original)):
        trace = read(directory/(stage+'-trace.json'))
        require(type(trace) is list and 2 <= len(trace) <= 25, 'Invalid home trace')
        for i,row in enumerate(trace,1):
            name = f'{stage}-attempt-{i:02d}.png'
            require(row['file']==name and row['pid']==pid,'Home trace identity mismatch')
            focus(directory,f'focus-{stage}-attempt-{i:02d}.json',pid)
            require((directory/name).is_file(),'Missing sampled frame')
        for row in trace[-2:]:
            file = directory/row['file']
            require(row['status']=='READY' and row['evidence']['sha256']==sha(file.read_bytes()),
                    'Home trace rejected or changed')
            check(file,'home')
        require((directory/(stage+'.png')).read_bytes()==(directory/trace[-1]['file']).read_bytes(),
                'Final home frame differs from trace')
        focus(directory,f'focus-{stage}-accepted.json',pid)

    taps = {control:control for control,_ in STEPS}
    taps['back-before-cold']='back'
    for stage in NAVIGATION:
        for control in ('settings','sound'):
            taps[stage+'-'+control]=control
    require({p.stem.removesuffix('-tap') for p in root.glob('*-tap.json')}==set(taps),
            'Touch inventory mismatch')
    for stage,control in taps.items():
        pid=pid_for(stage)
        row=read(root/(stage+'-tap.json'))
        require(row==dict(control=control,physical=list(point(rects,control)),pid=pid),
                'Touch coordinate/PID mismatch: '+stage)
        for boundary in ('pre','post'):
            name=stage+'-'+boundary
            with Image.open(root/(name+'.png')) as im:
                require(im.format=='PNG' and im.size==PHYSICAL,'Unexpected touch screenshot')
            for side in ('before','after'):
                focus(root,f'focus-{name}-{side}.json',pid)

    def panel(stage, screen=None):
        paths=sorted(root.glob(stage+'-[0-9][0-9].png'))
        require(2<=len(paths)<=10 and [p.name for p in paths]==[f'{stage}-{i:02d}.png' for i in range(1,len(paths)+1)],
                'Panel screenshot inventory mismatch: '+stage)
        for p in paths:
            for side in ('before','after'):
                focus(root,f'focus-{p.stem}-{side}.json',pid_for(stage))
        for p in paths[-2:]:
            if screen is None:
                check(p,'settings')
            else:
                require(scores(p,'settings')['title']>=MIN_DICE and
                        all(crop_delta(screen,p,rects[key+'_label'])>.003 for key in ('effects','ambience')),
                        'Sound panel missing: '+stage)
        return paths[-1]

    panels={}
    for stage in NAVIGATION:
        screen=panel(stage+'-screen')
        panels[stage]=panel(stage+'-sound-panel',screen)
    baseline=read(root/'baseline-protected.json')
    require(set(baseline)==set(PROTECTED) and all(v is None or
            (type(v) is str and re.fullmatch(r'[0-9a-f]{64}',v)) for v in baseline.values()),
            'Invalid protected state baseline')
    protected={'baseline','open','cold',*(control for control,_ in STEPS)}
    require({p.stem.removesuffix('-protected') for p in root.glob('*-protected.json')}==protected,
            'Protected-state inventory mismatch')
    require(raw['protected']==baseline and all(read(root/(s+'-protected.json'))==baseline for s in protected),
            'Protected non-audio state changed')

    expected={**dict(STEPS),'persisted-before-cold':STEPS[-1][1],'persisted-after-cold':STEPS[-1][1]}
    require({p.stem for p in root.glob('*.cfg')}==set(expected),'Config evidence inventory mismatch')
    hashes={}
    for stage,levels in expected.items():
        data=(root/(stage+'.cfg')).read_bytes()
        require(parse_config(data)==levels,'Wrong persisted values: '+stage)
        hashes[stage]=sha(data)
        focus(root,f'focus-{stage}-config.json',pid_for(stage))
    require(raw['config_sha256']=={s:hashes[s] for s,_ in STEPS},'Config hash receipt mismatch')
    require(hashes['ambience_low']==hashes['persisted-before-cold']==hashes['persisted-after-cold'],
            'Cold restart changed serialized preferences')
    require(raw['persisted_levels']==list(STEPS[-1][1]),'Final level receipt mismatch')
    require(all(crop_delta(panels['initial'],panels['persisted-before-cold'],rects[key+'_label'])>.003
                for key in ('effects','ambience')),'Labels never visually changed')
    deltas={key:crop_delta(panels['persisted-before-cold'],panels['persisted-after-cold'],box)
            for key,box in rects.items() if key.endswith(('_slider','_label'))}
    require(deltas==raw['cold_visual_delta'] and max(deltas.values())<=.04,'Cold controls do not match receipt')
    require(not any(PACKAGE in row and re.search(r'am_crash|am_anr',row)
                    for row in (root/'events.txt').read_text().splitlines()),'Recorded app crash or ANR')
    for pid in (original,cold):
        require(not re.search(r'FATAL EXCEPTION|SCRIPT ERROR:|Parse Error:|Assertion failed|Failed to load script',
                              (root/f'logcat-{pid}.txt').read_text(),re.I),'Recorded runtime error')
    # No unreviewed focus records may be appended to a passing trial.
    require(focus_count==len(list(root.rglob('focus-*.json'))),'Unexpected focus record inventory')
    return dict(status='PASS',apk_sha256=raw['apk_sha256'],reference_sha256=raw['reference_sha256'],
                taps=len(taps),config_files=len(hashes),focus_samples=focus_count,
                protected_files=len(baseline),original_pid=original,cold_pid=cold,
                cold_visual_delta=deltas,persisted_levels=list(STEPS[-1][1]),
                scope='Archived consistency; not device attestation or physical audio output')


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('apk','reference','root'):
        p.add_argument(name,type=Path)
    args=p.parse_args()
    try:
        print(json.dumps(audit(args.apk,args.reference,args.root),indent=2))
    except (ValueError,OSError,KeyError,TypeError,IndexError) as e:
        p.exit(1,'Android sound touch replay failed: '+str(e)+'\n')


if __name__=='__main__':
    main()
