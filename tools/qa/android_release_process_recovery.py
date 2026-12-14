"""Explicit emulator-only process loss and read-only memory observation.
A deliberate background am kill is not a reproduction of system LOW_MEMORY.
No force-stop, clear-data, app permissions, LMK configuration or save writes.
"""
import hashlib
import json
import os
import re
import time

from android_x86_page_device import DeviceContract, RELEASE, require

MODES=('headroom','process-loss')


def validate_mode(mode,contract,env=None):
    if mode is None:return
    env=os.environ if env is None else env
    require(mode in MODES and isinstance(contract,DeviceContract) and contract.package==RELEASE and contract.sdk==36 and contract.page_size==16384 and contract.serial=='emulator-5554','Recovery requires explicit 16KiB release trial')
    require(env.get('GITHUB_ACTIONS')=='true' and env.get('RUNNER_ENVIRONMENT')=='github-hosted' and env.get('ANDROID_SERIAL')==contract.serial,'Recovery requires disposable hosted emulator')


def package_processes(raw):
    lines=raw.splitlines()
    require(bool(lines) and lines[0].split()==['PID','NAME'],'Missing process inventory')
    result=[]
    for line in lines[1:]:
        fields=line.split(maxsplit=1)
        require(len(fields)==2 and re.fullmatch(r'[1-9]\d*',fields[0]),'Malformed process inventory')
        if fields[1]==RELEASE or fields[1].startswith(RELEASE+':'):
            result.append(fields[0])
    require(len(result)==len(set(result)),'Duplicate package PID')
    return result


def background(activities):
    resumed=[line for line in activities.splitlines() if re.search(r'mResumedActivity|topResumedActivity|ResumedActivity:',line)]
    return bool(resumed) and all(RELEASE+'/' not in line for line in resumed) and 'type=home' in activities


def memory(out,stage,query,pid=None):
    require(stage in ('before_home','before_resume','after_resume','after_frame','after_loss') and (pid is None or re.fullmatch(r'[1-9]\d*',pid)),'Invalid memory observation')
    commands={'meminfo':('shell','cat','/proc/meminfo'),
              'pressure':('shell','cat','/proc/pressure/memory')}
    if pid is not None:
        commands.update(process_status=('shell','cat','/proc/'+pid+'/status'),oom_score_adj=('shell','cat','/proc/'+pid+'/oom_score_adj'))
    result={}
    for name,args in commands.items():
        begin=time.monotonic()
        try:
            raw=query(*args)
            require(bool(raw.strip()),'Empty memory observation')
            file=out/('release-memory-'+stage+'-'+name+'.txt');file.write_text(raw)
            result[name]=dict(status='OK',sha256=hashlib.sha256(file.read_bytes()).hexdigest())
        except Exception as exc:
            result[name]=dict(status='ERROR',error=str(exc))
        result[name]['elapsed_seconds']=round(time.monotonic()-begin,3)
    (out/('release-memory-'+stage+'.json')).write_text(json.dumps(result,indent=2)+'\n')
    return result


def requested_exit(raw,pid):
    # Android 16 ActivityManagerService.killBackgroundProcesses uses
    # REASON_USER_REQUESTED(10)/SUBREASON_KILL_BACKGROUND(24).
    # Distinguish an unrelated LMK race from our deliberate request.
    require(re.fullmatch(r'[1-9]\d*',pid),'Invalid original PID')
    rows=re.findall(r'(?m)^\s*timestamp=[^\n]*\bpid='+pid+r'\s[^\n]+\n\s*process='+re.escape(RELEASE)+r' reason=(\d+) \(([^)]*)\) subreason=(\d+) \(([^)]*)\)[^\n]*    validate_mode('process-loss',contract,environment)
    contract.inspect(query)
    require(query('shell','id','-u')=='0','Expected disposable observer')
    require(background(query('shell','dumpsys','activity','activities')),'Refusing foreground process kill')
    initial=query('shell','ps','-A','-o','PID,NAME')
    (out/'process-loss-before-ps.txt').write_text(initial)
    require(package_processes(initial)==[pid],'Original process not uniquely alive before request')
    receipt=dict(status='FAIL',package=RELEASE,original_pid=pid,method='am kill --user 0',samples=[])
    path=out/'process-loss-request.json'
    def save():path.write_text(json.dumps(receipt,indent=2)+'\n')
    save()
    try:
        # The only mutation here is Android's normal background-process kill
        # request for this exact disposable package. It preserves application data.
        receipt['command_output']=kill('shell','am','kill','--user','0',RELEASE)
        save()
        for i in range(20):
            raw=query('shell','ps','-A','-o','PID,NAME')
            file=out/f'process-loss-ps-{i+1:02d}.txt';file.write_text(raw)
            processes=package_processes(raw)
            receipt['samples'].append(dict(file=file.name,sha256=hashlib.sha256(file.read_bytes()).hexdigest(),pids=processes))
            save()
            if not processes:
                require(background(query('shell','dumpsys','activity','activities')),'Game unexpectedly resumed during loss')
                receipt['status']='PASS';save();return receipt
            require(processes==[pid],'Unexpected replacement process before relaunch')
            sleep(1)
        raise ValueError('Background process did not exit after am kill')
    except Exception as exc:
        receipt['error']=str(exc);save();raise
,raw)
    require(rows==[('10','USER REQUESTED','24','KILL BACKGROUND')],'Missing exact requested background exit reason')
    return dict(pid=pid,reason=10,subreason=24)


def kill_background(out,contract,query,kill,pid,sleep=time.sleep,*,environment=None):
    validate_mode('process-loss',contract,environment)
    contract.inspect(query)
    require(query('shell','id','-u')=='0','Expected disposable observer')
    require(background(query('shell','dumpsys','activity','activities')),'Refusing foreground process kill')
    initial=query('shell','ps','-A','-o','PID,NAME')
    (out/'process-loss-before-ps.txt').write_text(initial)
    require(package_processes(initial)==[pid],'Original process not uniquely alive before request')
    receipt=dict(status='FAIL',package=RELEASE,original_pid=pid,method='am kill --user 0',samples=[])
    path=out/'process-loss-request.json'
    def save():path.write_text(json.dumps(receipt,indent=2)+'\n')
    save()
    try:
        # The only mutation here is Android's normal background-process kill
        # request for this exact disposable package. It preserves application data.
        receipt['command_output']=kill('shell','am','kill','--user','0',RELEASE)
        save()
        for i in range(20):
            raw=query('shell','ps','-A','-o','PID,NAME')
            file=out/f'process-loss-ps-{i+1:02d}.txt';file.write_text(raw)
            processes=package_processes(raw)
            receipt['samples'].append(dict(file=file.name,sha256=hashlib.sha256(file.read_bytes()).hexdigest(),pids=processes))
            save()
            if not processes:
                require(background(query('shell','dumpsys','activity','activities')),'Game unexpectedly resumed during loss')
                receipt['status']='PASS';save();return receipt
            require(processes==[pid],'Unexpected replacement process before relaunch')
            sleep(1)
        raise ValueError('Background process did not exit after am kill')
    except Exception as exc:
        receipt['error']=str(exc);save();raise
