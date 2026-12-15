#!/usr/bin/env python3
"""Replay captured 3D emulator calibration; no visual or release certification."""
import argparse
import json
from pathlib import Path
import re
import zipfile
from PIL import Image
import admit_3d_api36_runtime as admission
import collect_android_3d_calibration as c
import android_3d_metrics as metrics
import android_3d_menu_tour as menu_tour
import android_3d_measured_protocol as measured_protocol

need=admission.need
CHECKPOINTS={
    'baseline':('baseline-stable','select_a','preview_a','cancel_a','restage_a','resumed-a'),
    'after_a':('committed-a','select_b','preview_b','stopped-pending-b','cold-home-stable','unselected_b_dest','select_b_cold','restage_b'),
    'after_b':('committed-b',),
}
FOCUS_SUFFIXES=('stable-layout','before-before-capture','before-after-capture','dispatch',
                'after-layout','after-before-capture','after-after-capture')


def read_json(path):
    return admission.unique_json(Path(path).read_bytes())


def verify_states(root,ref,recorded):
    root=Path(root)
    need(set(recorded)==set(CHECKPOINTS),'Wrong state receipt roster')
    expected_names={'save-'+name+'.json' for names in CHECKPOINTS.values() for name in names}
    expected_slots={'slots-'+name+'.txt' for names in CHECKPOINTS.values() for name in names}
    need({p.name for p in root.glob('save-*.json')}==expected_names and {p.name for p in root.glob('slots-*.txt')}==expected_slots,'Wrong checkpoint file roster')
    states={}
    for state,names in CHECKPOINTS.items():
        raw=(root/(state+'.json')).read_bytes()
        need(admission.unique_json(raw)==ref[state] and admission.sha(raw)==recorded[state],'Committed state differs from pinned reference: '+state)
        states[state]=raw
        for name in names:
            need((root/('save-'+name+'.json')).read_bytes()==raw,'Checkpoint changed: '+name)
            listing=(root/('slots-'+name+'.txt')).read_text().splitlines()
            need(c.AUTO in listing and not set(listing)&{c.MANUAL,c.MANUAL+'.bak',c.MANUAL+'.tmp'},'Unexpected slot inventory: '+name)
    need(len(set(states.values()))==3,'Repeated committed save bytes')
    return {state:admission.sha(raw) for state,raw in states.items()}


def capture(path,expected):
    need(admission.file_sha(path)==expected,'Capture digest mismatch: '+path.name)
    with Image.open(path) as im:
        need(im.format=='PNG' and im.size==(2280,1080),'Wrong physical capture: '+path.name)
        im.load()
        need(any(lo!=hi for lo,hi in im.convert('RGB').getextrema()),'Uniform physical capture: '+path.name)


def replay(root,admitted,ref,legacy,*,require_metrics=False,require_menu_tour=False,measured=False):
    root=Path(root)
    measured_protocol.require_mode(admitted,measured)
    if measured:legacy=measured_protocol.bind_legacy(legacy)
    qa,menu,phase,back,nav,startup,focus_proof=legacy
    need(read_json(root/'admission.json')==admitted,'Admission receipt differs from build archive')
    r=read_json(root/'calibration-receipt.json')
    measured_protocol.require_mode(admitted,measured,r)
    need(r['status']=='CALIBRATION_COLLECTED_NOT_CERTIFIED' and all(r[k] is False for k in ('runtime_approved','visual_approved','physical_device_approved','production_approved')),'Unsupported calibration approval')
    need(r['apk_sha256']==admitted['apk_sha256'] and r['reference_sha256']==admitted['payload_sha256']['pending-reference.json'],'Wrong calibration build identity')
    original,cold=r['original_pid'],r['cold_pid']
    need(all(isinstance(pid,str) and re.fullmatch(r'[1-9][0-9]*',pid) for pid in (original,cold)) and original!=cold,'Invalid PID boundary')
    device=read_json(root/'device.json')
    need('1' in device['qemu'] and 'x86_64' in device['abis'].split(',') and device['sdk']=='36' and device['page_size']=='4096' and device['navigation_mode']=='2' and 'package:'+c.PKG not in device['initial_packages'].splitlines(),'Wrong emulator preflight')
    need('Success' in (root/'install.txt').read_text().splitlines(),'Missing successful install')
    startup.validate_startup(read_json(root/'startup-preflight.json'),c.PKG,'36')
    startup.validate_launches(root,original,cold)
    component=(root/'launcher.txt').read_text().strip()
    need(component.startswith(c.PKG+'/'),'Wrong launcher')
    need((root/'background-pid.txt').read_text().strip()==original,'Wrong background PID')
    back.background_component((root/'background-activities.txt').read_text())
    qa.validate_stopped(root)
    states=verify_states(root,ref,r['states'])
    terminal=r['terminal']
    need(terminal['actions']==list(c.ACTIONS) and terminal['terminal_files']==back.terminal_receipt(root),'Wrong terminal evidence')
    focus_expected={'focus-final.json':cold}
    for i,name in enumerate(c.ACTIONS):
        pid=original if i<9 else cold
        focus_expected.update({'focus-'+name+'-'+suffix+'.json':pid for suffix in FOCUS_SUFFIXES})
    focus_proof.audit(root,terminal['focus'],focus_expected,c.PKG)
    back.require_foreground(read_json(root/'focus-final.json'),component)
    need({p.name for p in root.glob('*-tap.json')}=={n+'-tap.json' for n in c.ACTIONS},'Wrong action file inventory')
    need({p.name for p in root.glob('*.png')}=={n+'-'+p+'.png' for n in c.ACTIONS for p in ('before','after')},'Wrong calibration capture inventory')
    records={}
    history=measured_protocol.History((root/'final-logcat.txt').read_text(),menu,(original,cold)) if measured else None
    for i,name in enumerate(c.ACTIONS):
        pid=original if i<9 else cold
        a=read_json(root/(name+'-tap.json'))
        expected=back.action_record(name,ref['points'][name],pid,True,edge=True)
        need({k:v for k,v in a.items() if k not in ('captures','edge_dispatch')}==expected,'Action differs from pinned 3D reference: '+name)
        need(('edge_dispatch' in a)==(name=='cancel_a'),'Wrong edge action inventory')
        need(set(a['captures'])=={'before','after'},'Wrong capture receipt')
        for boundary,digest in a['captures'].items():capture(root/(name+'-'+boundary+'.png'),digest)
        observed=[]
        for suffix in FOCUS_SUFFIXES:
            f=read_json(root/('focus-'+name+'-'+suffix+'.json'))
            back.require_foreground(f,component)
            observed.append(nav.check(f['windows'],expected))
        need(all(x==observed[0] for x in observed),'Navigation changed at captured action boundary')
        before=(root/(name+'-dispatch-layout.log')).read_text()
        dispatch=(root/(name+'-final-dispatch-layout.log')).read_text()
        after=(root/(name+'-after-layout.log')).read_text()
        need(not any(c.FAIL.search(log) for log in (before,dispatch,after)),'Runtime error in action logs')
        # Native and Godot logs must remain monotonic within each captured action.
        def relevant(log):
            return [line for line in log.splitlines() if phase.NATIVE.fullmatch(line) or phase.GODOT.fullmatch(line) or menu.MENU.fullmatch(line)]
        if history is not None:
            for raw in (before,dispatch,after):history.check(raw,pid)
        b,d,f=map(relevant,(before,dispatch,after))
        need(d[:len(b)]==b and f[:len(d)]==d,'Nonmonotonic geometry evidence: '+name)
        windows=read_json(root/('focus-'+name+'-dispatch.json'))['windows']
        if name in ('home','home_cold'):
            row=menu.latest(dispatch,pid)
            need(row==menu.latest(before,pid) and row['screen']=='home','Home geometry changed or missing')
            target=menu.geometry(row,windows)['continue']
            need(not target['disabled'] and c.point_in(expected['physical'],target['hit']),'Entry misses measured Continue button')
        else:
            row=phase.latest(dispatch,pid)
            need(row==phase.latest(before,pid),'HUD geometry changed before input')
            c.checked_geometry(row,observed[0],c.PENDING[name][0],expected['physical'],'end_turn_button' if name=='end_initial' else None)
        post=phase.latest(after,pid)
        c.checked_geometry(post,observed[0],c.PENDING.get(name,(False,False))[1])
        if name=='cancel_a':
            need(a['edge_dispatch']==back.replay_edge_dispatch(root,pid,windows),'Wrong committed edge callback evidence')
        records[name]={'pid':pid,'captures':a['captures'],'layout_sha256':{k:admission.sha(v.encode()) for k,v in [('before',before),('dispatch',dispatch),('after',after)]}}
    events=(root/'events.txt').read_text();log=(root/'final-logcat.txt').read_text()
    need(not any(c.PKG in line and re.search(r'am_crash|am_anr',line) for line in events.splitlines()) and not c.FAIL.search(log),'Runtime failure in terminal evidence')
    if measured:measured_protocol.verify_terminal_back(log,original,1)
    metric_report=metrics.replay_receipt(root,r,[(n,original if i<9 else cold) for i,n in enumerate(c.ACTIONS)],required=require_metrics)
    tour=menu_tour.replay(root,r,legacy,required=require_menu_tour)
    result={'menu_tour':tour,'metrics':metric_report,'status':'CALIBRATION_REPLAYED_NOT_CERTIFIED','apk_sha256':admitted['apk_sha256'],'reference_sha256':r['reference_sha256'],'states':states,'actions':records,'runtime_approved':False,'visual_approved':False,'physical_device_approved':False,'production_approved':False}
    if measured:result['surface_protocol']=measured_protocol.MODE
    return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path);p.add_argument('--archive-sha256',required=True);p.add_argument('--archive-size',type=int,required=True);p.add_argument('--build-harness',required=True)
    p.add_argument('--legacy-root',type=Path,required=True);p.add_argument('--root',type=Path,required=True)
    p.add_argument('--measured-surfaces',action='store_true')
    args=p.parse_args()
    admitted=admission.admit(args.archive,archive_sha256=args.archive_sha256,archive_size=args.archive_size,build_harness=args.build_harness)
    with zipfile.ZipFile(args.archive) as z:
        raw=z.read('pending-reference.json')
        need(admission.sha(raw)==admitted['payload_sha256']['pending-reference.json'],'Reference changed after admission')
        ref=admission.unique_json(raw)
    print(json.dumps(replay(args.root,admitted,ref,c.load_legacy(args.legacy_root),require_metrics=True,require_menu_tour=True,measured=args.measured_surfaces),sort_keys=True,indent=2))
