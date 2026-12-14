#!/usr/bin/env python3
"""Independently verify 16KiB headroom and requested process-loss archives.
No claims about physical ARM64 or spontaneous LMK immunity.
"""
import argparse
import json
import io
import re
import zipfile
from pathlib import Path
from audit_android_page_probe_archive import need,sha,png,SAVES,PHASES,COMMANDS
from check_android_menu_transition import difference_fraction
from audit_release_runtime_archive import PACKAGE,APK,PREFIX,PASS_STAGES
from android_release_process_recovery import MODES,package_processes,requested_exit


def audit(path,pin,mode):
    need(mode in MODES and re.fullmatch(r'[0-9a-f]{64}',pin),'Invalid pin or mode')
    need(path.stat().st_size<=256*1024**2 and sha(path.read_bytes())==pin,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and len(names)<=1024 and sum(i.file_size for i in z.infolist())<=512*1024**2,'Invalid archive inventory')
        need(all(not n.startswith('/') and '\\' not in n and all(p not in ('','.','..') for p in n.rstrip('/').split('/')) for n in names),'Unsafe archive path')
        need(z.testzip() is None,'Archive CRC failure')
        def raw(name):return z.read(PREFIX+name)
        def obj(name):return json.loads(raw(name))
        row=obj('active-battle-receipt.json')
        need(row['status']=='PASS' and row.get('release_mode')==mode and row['apk_sha256']==APK and row['physical_phone'] is False,'Missing exact mode PASS')
        original,cold=row['original_pid'],row['cold_pid']
        need(all(re.fullmatch(r'[1-9]\d*',p) for p in (original,cold)) and original!=cold,'Invalid PID transition')
        device=obj('page-device-before.json');installed=obj('page-installed-before.json')
        need(device['sdk']=='36' and device['page_size']=='16384' and device['machine']=='x86_64' and '1' in device['qemu'] and device['linker_compat']=='false' and device['package_compat_disabled']=='true','Wrong native 16KiB device')
        need(installed['package']==PACKAGE and installed['installed_apk_sha256']==APK and installed['primary_abi']=='x86_64','Wrong release APK')
        need(row['page_size_trial']==dict(before=device,after=device,installed=installed) and obj('page-device-after.json')==device and obj('page-installed-after.json')==installed,'Device/APK drift')
        observer=obj('release-observer-before.json')
        need(observer==row['release_observer']==obj('release-observer-after.json') and observer['status']=='PASS' and observer['package']==PACKAGE and observer['root_uid']==0 and observer['run_as']['returncode']!=0 and observer['run_as']['message']=='run-as: package not debuggable: '+PACKAGE,'Missing genuine nondebuggable proof')
        need(z.read('scenario/requested-memory-mib.txt').decode().strip()=='6144','Wrong guest memory request')
        guest=z.read('scenario/guest-memory-before.txt').decode()
        total=re.findall(r'(?m)^MemTotal:\s+(\d+)\s+kB\s*$',guest)
        need(len(total)==1 and int(total[0])>=5767168,'Insufficient measured guest memory')
        dwell=obj('probe-dwell.json')
        need(dwell==row['background_probe'] and dwell['original_pid']==original and dwell['requested_seconds']==3 and 3<=dwell['observed_minimum_seconds']<120,'Invalid dwell')
        loss=None;expected=dict(SAVES);active=original
        stages=list(PASS_STAGES)
        if mode=='process-loss':
            request=obj('process-loss-request.json');loss=row['process_loss_trial']
            need(request['status']=='PASS' and request['package']==PACKAGE and request['original_pid']==original and request['method']=='am kill --user 0','Wrong controlled request')
            need(package_processes(raw('process-loss-before-ps.txt').decode())==[original],'Original process was not alive')
            samples=request['samples'];need(1<=len(samples)<=20 and samples[-1]['pids']==[],'Missing process absence')
            for i,sample in enumerate(samples,1):
                need(sample['file']==f'process-loss-ps-{i:02d}.txt','Wrong process sample path')
                data=raw(sample['file'])
                need(sha(data)==sample['sha256'] and package_processes(data.decode())==sample['pids'],'Process sample differs')
                need(sample['pids']==([original] if i<len(samples) else []),'Unexpected process transition')
            active=loss['restarted_pid']
            need(re.fullmatch(r'[1-9]\d*',active) and active not in (original,cold),'Invalid relaunched PID')
            need({k:v for k,v in loss.items() if k not in ('restarted_pid','restored_frame_sha256')}==request,'Process-loss receipt differs')
            exit_reason=requested_exit(raw('page-final-exit-info.txt').decode(),original)
            for n in ('loss-dead-auto','loss-dead-manual','loss-home-auto','loss-home-manual'):expected[n]=SAVES['first-auto']
            stages.remove('battle-resumed');stages[5:5]=['loss-home','battle-restored-after-process-loss']
        else:
            need('process_loss_trial' not in row and obj('release-resume-pids.json')==dict(original=original,resumed=original),'Headroom did not retain PID')
        actual={n:sha(raw(n+'.json')) for n in expected}
        need(actual==expected,'Save bytes differ')
        need(row['saves']=={k:SAVES[v] for k,v in [('first','first-auto'),('manual','first-manual'),('second','second-auto'),('third','third-auto')]} and row['checkpoints']=={k:v for k,v in expected.items() if k not in ('first-auto','first-manual','second-auto','third-auto')},'Save receipt differs')
        memory_stages=['before_home','before_resume','after_resume','after_frame']+(['after_loss'] if mode=='process-loss' else [])
        memory_hashes=0
        for stage in memory_stages:
            receipt=obj('release-memory-'+stage+'.json')
            commands={'meminfo','pressure'} if stage=='after_loss' else {'meminfo','pressure','process_status','oom_score_adj'}
            need(set(receipt)==commands and receipt['meminfo']['status']=='OK','Missing memory observation')
            for command,value in receipt.items():
                if value['status']=='OK':
                    need(sha(raw('release-memory-'+stage+'-'+command+'.txt'))==value['sha256'],'Memory hash mismatch')
                    memory_hashes+=1
                else:need(value['status']=='ERROR' and 'error' in value,'Invalid memory receipt')
        phases=PHASES if mode=='headroom' else ('before_home','before_resume','after_frame')
        diagnostic_hashes=0
        for phase in phases:
            receipt=obj('probe-'+phase+'.json')
            need(set(receipt)==set(COMMANDS),'Incomplete phase diagnostic inventory')
            for command,item in receipt.items():
                need(item['status']=='OK' and sha(raw('probe-'+phase+'-'+command+'.txt'))==item['sha256'],'Phase diagnostic hash differs')
                diagnostic_hashes+=1
        frames={};count=0
        for stage in stages:
            pid=cold if stage in ('cold-home','battle-cold','battle-third') else active if stage in ('loss-home','battle-restored-after-process-loss','battle-second') else original
            trace=obj(stage+'-trace.json')
            need(2<=len(trace)<=25 and all(r['pid']==pid and r['file']==f'{stage}-attempt-{i:02d}.png' for i,r in enumerate(trace,1)),'Wrong frame trace')
            need(all(r['status']=='READY' for r in trace[-2:]),'Missing consecutive READY')
            for r in trace:
                frame=png(raw(r['file']));count+=1
                if r['status']=='READY':need(not frame['black'] and frame['sha256']==r['evidence']['sha256'],'Invalid frame')
            need(png(raw(stage+'.png'))==frame,'Final frame differs')
            frames[stage]=frame['sha256']
        restored='battle-restored-after-process-loss' if mode=='process-loss' else 'battle-resumed'
        if loss is not None:need(loss['restored_frame_sha256']==frames[restored],'Restored frame receipt mismatch')
        delta=difference_fraction(io.BytesIO(raw('battle-saved.png')),io.BytesIO(raw(restored+'.png')))
        need(delta<=.15,'Restored battle image differs')
        result=dict(status='PASS',mode=mode,restored_delta=delta,diagnostic_hashes=diagnostic_hashes,archive_sha256=pin,original_pid=original,resumed_pid=active,cold_pid=cold,save_hashes=len(expected),memory_hashes=memory_hashes,frame_attempts=count,guest_memtotal_kib=int(total[0]),frames=frames,exact_restored_frame=frames[restored]==frames['battle-saved'],scope='Independent 6GiB x86_64 release emulator evidence; not physical ARM64 or ordinary 4GiB LMK proof')
        if loss is not None:result['requested_exit']=exit_reason
        return result


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('archive',type=Path);p.add_argument('--archive-sha256',required=True);p.add_argument('--mode',choices=MODES,required=True)
    a=p.parse_args();print(json.dumps(audit(a.archive,a.archive_sha256,a.mode),indent=2))
