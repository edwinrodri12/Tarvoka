#!/usr/bin/env python3
"""Independent archive replay of actual nondebuggable release lifecycle outcomes.
An evidence audit PASS does not convert a runtime failure into a runtime PASS.
"""
import argparse
import json
import re
import zipfile
from pathlib import Path
from audit_android_page_probe_archive import need,sha,png,SAVES,PHASES,COMMANDS

PACKAGE='com.edwinrodri12.tarvoka.releaseqa'
APK='b26abe42bc7877a20ccdcb3bbe9c35bec3db4e5e8c2d688d7f37c88c93836a03'
PREFIX='scenario/battle/'
PASS_STAGES=('launch','battle-initial','battle-first','command','battle-saved','battle-resumed','battle-second','cold-home','battle-cold','battle-third')
PINS={'4k':('e535e4e308af3e1a2c07bdde6b224f5316e8703068a4b32d2d989a503e0651ed','4096'),
      '16k':('215682baa1d410673b1eb7515fd8a4290f5eb572cda75bb1a309c7c47234cca4','16384')}


def process_loss(log,exit_info,pid):
    need(re.fullmatch(r'[1-9]\d*',pid),'Invalid PID')
    escaped=re.escape(PACKAGE)
    lines=log.splitlines()
    def hits(pattern):return [i for i,line in enumerate(lines,1) if re.search(pattern,line)]
    pause=hits(r'V/Godot\s+\(\s*'+pid+r'\): OnPause:')
    killed=hits(r'I/lowmemorykiller\(\s*\d+\): Kill \x27'+escaped+r'\x27 \('+pid+r'\), uid \d+, oom_score_adj \d+ to free \d+kB rss, \d+kB swap; reason: ')
    died=hits(r'I/ActivityManager\(\s*\d+\): Process '+escaped+r' \(pid '+pid+r'\) has died:')
    restarts=[(i,m[1]) for i,line in enumerate(lines,1) if (m:=re.search(r'I/ActivityManager\(\s*\d+\): Start proc (\d+):'+escaped+r'/u\d+a\d+ ',line)) and m[1]!=pid]
    need(len(pause)==len(killed)==len(died)==len(restarts)==1 and pause[0]<killed[0]<died[0]<restarts[0][0],'Missing exact ordered LMK death and relaunch')
    row=re.search(r'(?m)^\s*timestamp=.*\bpid='+pid+r'\s[^\n]+\n\s*process='+escaped+r' reason=3 \(LOW_MEMORY\)[^\n]+\n\s*importance=(\d+) pss=[^\n]+rss=([^\s]+)',exit_info)
    need(row is not None,'Missing matching ApplicationExitInfo LOW_MEMORY')
    rss=re.search(r'to free (\d+)kB rss',lines[killed[0]-1])
    return dict(original_pid=pid,restarted_pid=restarts[0][1],pause_line=pause[0],lmk_line=killed[0],death_line=died[0],relaunch_line=restarts[0][0],rss_kib=int(rss[1]),exit_importance=int(row[1]),exit_rss=row[2])


def audit(path,scenario,archive_pin=None):
    pinned,page=PINS[scenario];pin=pinned if archive_pin is None else archive_pin
    need(path.stat().st_size<=256*1024**2 and sha(path.read_bytes())==pin,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and len(names)<=1024 and sum(i.file_size for i in z.infolist())<=512*1024**2,'Invalid inventory')
        need(all(not n.startswith('/') and '\\' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names),'Unsafe archive path')
        need(z.testzip() is None,'CRC failure')
        def read(name):return z.read(PREFIX+name)
        def obj(name):return json.loads(read(name))
        device=obj('page-device-before.json');installed=obj('page-installed-before.json')
        need(device['sdk']=='36' and device['page_size']==page and device['machine']=='x86_64' and device['boot']=='1' and '1' in device['qemu'] and device['abis64'].split(',')[0]=='x86_64','Wrong actual device')
        if scenario=='16k':need(device['linker_compat']=='false' and device['package_compat_disabled']=='true','Compatibility fallback enabled')
        need(installed['package']==PACKAGE and installed['primary_abi']=='x86_64' and installed['installed_apk_sha256']==APK,'Wrong installed release')
        observer=obj('release-observer-before.json')
        need(observer['status']=='PASS' and observer['package']==PACKAGE and observer['serial']==device['serial']=='emulator-5554' and observer['root_uid']==0 and observer['run_as']['returncode']!=0 and observer['run_as']['message']=='run-as: package not debuggable: '+PACKAGE,'Missing release observation')
        dwell=obj('probe-dwell.json');pid=dwell['original_pid']
        need(re.fullmatch(r'[1-9]\d*',pid) and dwell['requested_seconds']==3 and 3<=dwell['observed_minimum_seconds']<120,'Invalid background dwell')
        phases=PHASES if scenario=='4k' else PHASES[:2]
        hashes=0
        for phase in phases:
            receipt=obj('probe-'+phase+'.json')
            need(set(receipt)==set(COMMANDS),'Missing diagnostic inventory')
            for command in COMMANDS:
                raw=read('probe-'+phase+'-'+command+'.txt')
                need(receipt[command]['status']=='OK' and sha(raw)==receipt[command]['sha256'] and bool(raw.strip()),'Diagnostic hash mismatch')
                hashes+=1
        expected=SAVES if scenario=='4k' else {k:SAVES[k] for k in ('first-auto','first-manual')}
        need({k:sha(read(k+'.json')) for k in expected}==expected,'Actual save bytes differ')
        stages=PASS_STAGES if scenario=='4k' else PASS_STAGES[:5]
        frames={};count=0
        if scenario=='4k':
            result=obj('active-battle-receipt.json');cold=result['cold_pid']
            need(result['status']=='PASS' and result['apk_sha256']==APK and result['original_pid']==pid and cold!=pid and result['physical_phone'] is False,'Missing exact runtime PASS')
            need(result['release_observer']==observer==obj('release-observer-after.json'),'Observer changed')
            need(result['page_size_trial']==dict(before=device,after=device,installed=installed) and obj('page-device-after.json')==device and obj('page-installed-after.json')==installed,'Device or APK changed')
            need(result['background_probe']==dwell and result['saves']=={k:SAVES[v] for k,v in [('first','first-auto'),('manual','first-manual'),('second','second-auto'),('third','third-auto')]} and result['checkpoints']=={k:v for k,v in SAVES.items() if k not in ('first-auto','first-manual','second-auto','third-auto')},'Save receipt differs')
        else:
            need(PREFIX+'active-battle-receipt.json' not in names,'Unexpected PASS for failed runtime')
            cold=None
        for stage in stages:
            rows=obj(stage+'-trace.json')
            expected_pid=cold if stage in ('cold-home','battle-cold','battle-third') else pid
            need(2<=len(rows)<=25 and all(row['pid']==expected_pid and row['file']==f'{stage}-attempt-{i:02d}.png' for i,row in enumerate(rows,1)),'Invalid frame trace')
            need(all(row['status']=='READY' for row in rows[-2:]),'Missing two READY frames')
            for row in rows:
                frame=png(read(row['file']));count+=1
                if row['status']=='READY':need(not frame['black'] and frame['sha256']==row['evidence']['sha256'],'Accepted frame differs')
            need(png(read(stage+'.png'))==frame,'Final frame differs')
            frames[stage]=frame['sha256']
        result=dict(evidence_status='PASS',runtime_status='PASS' if scenario=='4k' else 'FAIL',archive_sha256=pin,apk_sha256=APK,page_size=int(page),original_pid=pid,save_hashes=len(expected),diagnostic_hashes=hashes,frame_attempts=count,frames=frames,dwell=dwell)
        if scenario=='4k':
            need(frames['battle-saved']==frames['battle-resumed'],'Restored frame differs')
            result.update(cold_pid=cold,exact_restored_frame=True)
        else:
            result['process_loss']=process_loss(read('final-logcat.txt').decode(),read('page-final-exit-info.txt').decode(),pid)
            result['scope']='Observed LOW_MEMORY process death; post-death save restoration not captured'
        return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive',type=Path);p.add_argument('scenario',choices=PINS)
    a=p.parse_args();print(json.dumps(audit(a.archive,a.scenario),indent=2))
