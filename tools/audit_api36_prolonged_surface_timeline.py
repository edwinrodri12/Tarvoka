"""Replay sampled Android Surface recreation; log timestamps are not causal proof."""
import hashlib,json,re,sys,zipfile
from datetime import datetime
from pathlib import Path

PIN='7265fa099149479d59bb4ca58ec70a3a858dc7f47395c93a52dfc8cf6e4b7bfd'
P='android/'
COMP='com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'

def need(ok,msg):
    if not ok: raise ValueError(msg)

def sha(b):return hashlib.sha256(b).hexdigest()

def parse(log,pid):
    rows=[];errors=[];not_ready=[]
    pattern=re.compile(r'^(\d\d-\d\d \d\d:\d\d:\d\d\.\d{3})\s+(\d+)\s+(\d+)\s+[VDIWEAF]\s+([^:]+):\s*(.*)$')
    for i,line in enumerate(log.splitlines(),1):
        m=pattern.fullmatch(line)
        if not m or m[2]!=pid:continue
        t=datetime.strptime('2026-'+m[1],'%Y-%m-%d %H:%M:%S.%f');tid,tag,msg=m[3],m[4].strip(),m[5]
        row=dict(line=i,time=m[1],tid=tid)
        event=re.fullmatch(r'On(Start|Resume|Pause|Stop): (GodotFragment\{[^}]+\} \(.+\))',msg) if tag=='Godot' else None
        if event:
            need(tid==pid,'Lifecycle callback thread differs')
            rows.append((event[1],event[2],t,row))
        elif tag=='BufferQueueProducer' and COMP in msg and 'BufferQueue has been abandoned' in msg:errors.append(('queue',t,row))
        elif tag=='EGL_emulation' and 'EGL_BAD_SURFACE' in msg:errors.append(('egl',t,row))
        elif tag=='GLThread' and 'eglSwapBuffers failed: EGL_BAD_SURFACE' in msg:errors.append(('glthread',t,row))
        elif tag=='GLSurfaceView' and '!readyToDraw()' in msg:not_ready.append(row)
    return rows,errors,not_ready

def layers(raw,pid):
    blast=set(re.findall(r'^\s*Layer \[(\d+)\] [^\n]*SurfaceView\['+re.escape(COMP)+r'\]\(BLAST\)#\1\s*$',raw,re.M))
    app=set(re.findall(r'^\s*Layer \[(\d+)\] '+re.escape(COMP)+r'#\1\s*$',raw,re.M))
    need(len(blast)==len(app)==1,'Missing or ambiguous Surface layer')
    b,a=next(iter(blast)),next(iter(app))
    need(re.search(re.escape(COMP)+r'#'+a+r' requestedFrameRate:[^\n]+\bpid='+pid+r'\b',raw),'App layer PID mismatch')
    need(re.search(r'Output Layer [^\n]*SurfaceView\['+re.escape(COMP)+r'\]\(BLAST\)#'+b+r'\)',raw),'BLAST not in output layers')
    return {'blast':int(b),'app':int(a)}

def launch(raw,kind):
    lines=raw.splitlines();need('Status: ok' in lines and 'LaunchState: '+kind in lines and 'Activity: '+COMP in lines,'Launch state mismatch')
    times={}
    for key in ('TotalTime','WaitTime'):
        values=re.findall(r'^'+key+r': (\d+)$',raw,re.M);need(len(values)==1,'Launch duration missing');times[key]=int(values[0])
    return times

def timeline(z,r,log):
    pid,cold=r['original_pid'],r['cold_pid'];need(pid!=cold,'Cold PID reused')
    rows,errors,warnings=parse(log,pid);coldrows,_,_=parse(log,cold)
    need([x[0] for x in rows]==['Start','Resume']+['Pause','Stop','Start','Resume']*3,'Unexpected hot lifecycle')
    need([x[0] for x in coldrows]==['Start','Resume'],'Unexpected cold lifecycle')
    need(len({x[1] for x in rows})==1 and len({x[1] for x in coldrows})==1 and rows[0][1]!=coldrows[0][1],'Fragment identity mismatch')
    need(all(a[2]<=b[2] for a,b in zip(rows,rows[1:])) and rows[-1][2]<coldrows[0][2],'Lifecycle timestamp order')
    need([x[0] for x in errors]==['queue','egl','glthread']*3,'Unexpected Surface errors')
    need(not warnings,'Unexpected not-ready warning')
    need([c['background_seconds'] for c in r['cycles']]==[3,15,45],'Wrong configured durations')
    cycles=[];prev=None
    baseline=z.read(P+'battle-saved.png')
    for i,c in enumerate(r['cycles'],1):
        pause,stop,start,resume=rows[2+4*(i-1):6+4*(i-1)];group=errors[3*(i-1):3*i]
        need(all(stop[2]<=e[1]<start[2] and stop[3]['line']<e[2]['line']<start[3]['line'] for e in group),'Surface error outside sampled stopped interval')
        need(len({e[2]['tid'] for e in group})==1 and group[0][2]['tid']!=pid,'Error thread identity mismatch')
        pair={}
        for side in ('before','after'):
            raw=z.read(P+f'cycle-{i}-{side}-surface.txt');need(sha(raw)==c[side+'_surface_sha256'],'Surface dump digest mismatch');pair[side]=layers(raw.decode(),pid)
        need(pair['before']!=pair['after'] and all(pair['before'][k]!=pair['after'][k] for k in ('app','blast')),'Surface layer not recreated')
        need(prev is None or prev==pair['before'],'Surface chain discontinuity');prev=pair['after']
        raw=z.read(P+f'battle-resumed-{i}.png');need(c['status']=='PASS' and c['pid']==pid and raw==baseline and sha(raw)==c['frame_sha256'],'Recovered raster mismatch')
        cycles.append(dict(configured_seconds=c['background_seconds'],pause_to_resume_seconds=round((resume[2]-pause[2]).total_seconds(),3),stop_to_start_seconds=round((start[2]-stop[2]).total_seconds(),3),layers=pair,errors=[e[2] for e in group],hot_launch=launch(z.read(P+f'cycle-{i}-resume-launch.txt').decode(),'HOT'),raster_identical=True))
    return dict(original_pid=pid,cold_pid=cold,cycles=cycles,cold_launch=launch(z.read(P+'cold-launch.txt').decode(),'COLD'),initial_launch=launch(z.read(P+'initial-launch.txt').decode(),'COLD'),scope='archived log timestamps and sampled layer identities; not continuous timing or cross-thread causal proof',production_approved=False,hardware_certified=False)

def audit(path):
    raw=Path(path).read_bytes();need(sha(raw)==PIN,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        need(len(z.namelist())==len(set(z.namelist()))==234 and z.testzip() is None,'Archive inventory/CRC mismatch')
        r=json.loads(z.read(P+'unified-lifecycle-receipt.json'));need(r['status']=='PASS' and r['apk_sha256']=='dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76','Wrong runtime receipt')
        return timeline(z,r,z.read(P+'final-threadtime.txt').decode())

if __name__=='__main__':print(json.dumps(audit(sys.argv[1]),indent=2))
